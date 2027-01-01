# frozen_string_literal: true

module Authentication
  extend ActiveSupport::Concern

  PENDING_2FA_TTL = 10.minutes

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_valid_session_by_cookie
    end

    def find_valid_session_by_cookie
      return unless cookies.signed[:session_id]

      record = Session.find_by(id: cookies.signed[:session_id])
      return unless record
      return expire_and_clear_session!(record) if record.expired?

      if record.updated_at < 1.hour.ago && !impersonating?
        record.touch
        write_session_cookie(record) if record.renew_cookie?
      end
      record
    end

    def expire_and_clear_session!(record)
      record.destroy
      cookies.delete(:session_id, same_site: :lax, secure: Rails.env.production?)
      nil
    end

    def request_authentication
      if request.get? && request.format.html?
        session[:return_to_after_authenticating] = safe_return_path
      end

      if request.format.json?
        render json: { ok: false }, status: :unauthorized
      else
        redirect_to new_session_path
      end
    end

    # Only allow relative in-app paths (prevent open redirects).
    def safe_return_path
      path = request.fullpath.to_s
      return nil if path.blank?
      return nil unless path.start_with?("/") && !path.start_with?("//")
      return nil if path.start_with?("/session", "/registration", "/passwords", "/two_factor_session", "/auth")

      path
    end

    def redirect_authenticated_from_auth_pages
      redirect_to after_authentication_url if authenticated?
    end

    def after_authentication_url
      stored = session.delete(:return_to_after_authenticating)
      if stored.present? && stored.start_with?("/") && !stored.start_with?("//")
        return stored
      end
      return admin_root_path if Current.user&.admin?
      return onboarding_entry_path if Current.user&.needs_onboarding?

      dashboard_path
    end

    def complete_sign_in!(user, new_account: false, replace_sessions: false)
      promote_configured_admin!(user)

      if user.privileged_for_2fa? && user.otp_enabled?
        stash_pending_2fa!(user)
        redirect_to new_two_factor_session_path
        return
      end

      clear_pending_2fa!
      start_new_session_for user
      user.sessions.where.not(id: Current.session.id).delete_all if replace_sessions
      redirect_to new_account ? v2_onboarding_path(step: "pick_animal") : after_authentication_url
    end

    def promote_configured_admin!(user)
      email = ENV["ADMIN_EMAIL"].to_s.strip.downcase.presence
      return if email.blank?
      return unless user.email_address == email
      return if user.admin?

      user.update_columns(admin: true)
    end

    def start_new_session_for(user, browser_session: false)
      # Session fixation: rotate Rails session id on login; preserve safe return path
      # and any pending Climb together invite token through signup / Google.
      return_to = session[:return_to_after_authenticating]
      climb_invite_token = session[ClimbTogether::INVITE_TOKEN_SESSION_KEY]
      reset_session
      session[:return_to_after_authenticating] = return_to if return_to.present?
      if climb_invite_token.present?
        session[ClimbTogether::INVITE_TOKEN_SESSION_KEY] = climb_invite_token
      end

      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |sess|
        Current.session = sess
        write_session_cookie(sess, browser_session: browser_session)
      end
    end

    def write_session_cookie(sess, browser_session: false)
      options = {
        value: sess.id,
        httponly: true,
        same_site: :lax,
        secure: Rails.env.production?
      }
      options[:expires] = sess.cookie_ttl.from_now unless browser_session
      cookies.signed[:session_id] = options
    end

    def stash_climb_invite_token!(token)
      value = token.to_s
      return if value.blank?

      session[ClimbTogether::INVITE_TOKEN_SESSION_KEY] = value
    end

    def clear_climb_invite_token!
      session.delete(ClimbTogether::INVITE_TOKEN_SESSION_KEY)
    end

    def climb_invite_resume_path
      token = session[ClimbTogether::INVITE_TOKEN_SESSION_KEY].to_s
      return if token.blank?

      climb_invite_path(token)
    end


    def terminate_session
      clear_client_session!
      reset_session
    end

    # Safe when the DB session row was already removed (e.g. user destroy cascades sessions).
    def clear_client_session!
      session_id = Current.session&.id || cookies.signed[:session_id]
      Session.where(id: session_id).delete_all if session_id.present?
      cookies.delete(:session_id, same_site: :lax, secure: Rails.env.production?)
      Current.reset
    end

    def stash_pending_2fa!(user)
      session[:pending_2fa_user_id] = user.id
      session[:pending_2fa_at] = Time.current.to_i
    end

    def clear_pending_2fa!
      session.delete(:pending_2fa_user_id)
      session.delete(:pending_2fa_at)
    end

    def pending_2fa_user
      user_id = session[:pending_2fa_user_id]
      started = session[:pending_2fa_at].to_i
      return if user_id.blank? || started.zero?

      if started < PENDING_2FA_TTL.ago.to_i
        clear_pending_2fa!
        return nil
      end

      User.find_by(id: user_id)
    end
end
