# frozen_string_literal: true

class OmniauthCallbacksController < ApplicationController
  allow_unauthenticated_access only: %i[ google_oauth2 failure google_native_start google_native ]

  def google_oauth2
    resume_session
    auth = request.env["omniauth.auth"]
    return google_sign_in_failed! if auth.blank?

    if start_guest?
      return google_sign_in_failed! if impersonating?

      save_guest_from_google!(auth)
      return
    end

    result = Auth::GoogleSignIn.call(auth, referrer: Referrals.referrer_for(cookies))
    return google_sign_in_failed! unless result.ok?

    complete_sign_in!(result.user, new_account: result.new_account)
  end

  def failure
    resume_session
    google_sign_in_failed!
  end

  def google_native_start
    resume_session
    return google_sign_in_failed! if start_guest?

    redirect_to new_session_path
  end

  def google_native
    resume_session
    claims = Auth::GoogleIdToken.verify(params[:id_token])
    return google_sign_in_failed! if claims.blank?

    status = Auth::GoogleNativeNonce.consume(session, claims["nonce"])
    if status == :missing
      Rails.logger.warn("[Auth::GoogleNativeNonce] MissingClaim")
    elsif status != :ok
      return google_sign_in_failed!
    end

    if start_guest?
      return google_sign_in_failed! if impersonating?

      save_guest_from_google!({ "extra" => { "raw_info" => claims } })
      return
    end

    result = Auth::GoogleSignIn.call(
      { "extra" => { "raw_info" => claims } },
      referrer: Referrals.referrer_for(cookies)
    )
    return google_sign_in_failed! unless result.ok?

    complete_sign_in!(result.user, new_account: result.new_account)
  end

  private

  def start_guest?
    current_user&.guest?
  end

  def save_guest_from_google!(auth_hash)
    profile = google_profile(auth_hash)
    return google_sign_in_failed! unless profile[:email_verified]

    result = NewStart::SaveClimb.call(
      user: current_user,
      method: "google",
      email: profile[:email],
      google_uid: profile[:uid],
      google_name: profile[:name],
      cookies: cookies
    )

    if result.taken?
      redirect_to start_save_path, alert: t("start.save_taken")
      return
    end
    return google_sign_in_failed! unless result.ok?

    Analytics::Track.call(name: "start_saved", user: result.user, properties: { method: "google" })
    complete_sign_in!(result.user, new_account: false, replace_sessions: true)
  rescue StandardError => e
    Rails.logger.error("[NewStart] google save failed: #{e.class}")
    google_sign_in_failed!
  end

  def google_profile(auth_hash)
    hash = auth_hash.respond_to?(:to_hash) ? auth_hash.to_hash : auth_hash
    extra = hash["extra"] || hash[:extra] || {}
    raw = extra["raw_info"] || extra[:raw_info] || {}
    info = hash["info"] || hash[:info] || {}
    verified = raw["email_verified"]
    verified = raw[:email_verified] if verified.nil?
    verified = info["email_verified"] if verified.nil?
    verified = info[:email_verified] if verified.nil?

    {
      uid: raw["sub"].presence || raw[:sub].presence || hash["uid"].to_s.presence || hash[:uid].to_s.presence,
      email: raw["email"].presence || raw[:email].presence || info["email"].to_s.presence || info[:email].to_s,
      name: info["name"].presence || info[:name].presence || raw["name"].to_s.strip.presence || raw[:name].to_s.strip,
      email_verified: ActiveModel::Type::Boolean.new.cast(verified)
    }
  end

  def google_sign_in_failed!
    if start_guest?
      redirect_to start_save_path, alert: t("auth.google_sign_in_failed")
    else
      redirect_to new_session_path, alert: t("auth.google_sign_in_failed")
    end
  end
end
