# frozen_string_literal: true

class NewStart
  # Turns the guest row into a real account. Same id, same mountain, same win.
  class SaveClimb
    Result = Data.define(:status, :user, :reason) do
      def ok? = status == :ok
      def taken? = status == :taken
      def invalid? = status == :invalid
    end

    def self.call(user:, method:, email:, password: nil, google_uid: nil, google_name: nil, cookies: nil)
      new(
        user: user,
        method: method,
        email: email,
        password: password,
        google_uid: google_uid,
        google_name: google_name,
        cookies: cookies
      ).call
    rescue ActiveRecord::RecordNotUnique
      user.reload
      Result.new(status: :taken, user: user, reason: :taken)
    end

    def initialize(user:, method:, email:, password:, google_uid:, google_name:, cookies:)
      @user = user
      @method = method.to_s
      @email = User.normalize_value_for(:email_address, email.to_s)
      @password = password.to_s
      @google_uid = google_uid.to_s
      @google_name = google_name.to_s
      @cookies = cookies
    end

    def call
      return invalid(:email) unless email_ok?
      return invalid(:password) if email_method? && !password_ok?
      return invalid(:google) if google_method? && @google_uid.blank?

      result = nil
      @user.with_lock do
        @user.reload
        result = write!
      end
      result
    rescue ActiveRecord::RecordInvalid => e
      errors = e.record.errors
      taken = errors.of_kind?(:email_address, :taken)
      bad_password = errors.include?(:password)
      # The database kept the guest. The row in memory must say the same.
      @user.reload
      return Result.new(status: :taken, user: @user, reason: :taken) if taken

      invalid(bad_password ? :password : :other)
    rescue ActiveRecord::RecordNotUnique
      raise
    rescue StandardError => e
      @user.reload
      # No message: a database error can hold the climber's email or password.
      Rails.logger.error("[NewStart] save climb failed: #{e.class}")
      raise
    end

    private

    def write!
      # Already saved, in another tab or by a second tap. Never change that email or password here.
      return Result.new(status: :ok, user: @user, reason: nil) unless @user.guest?
      return Result.new(status: :taken, user: @user, reason: :taken) if email_taken?
      return Result.new(status: :taken, user: @user, reason: :taken) if google_uid_taken?

      attrs = {
        guest: false,
        email_address: @email,
        start_draft: NewStart.draft_for(@user).merge("saved" => @method)
      }
      attrs[:password] = @password if email_method?
      if google_method? && @user.name.blank?
        cut = @google_name.strip[0, User::NAME_MAX].to_s
        attrs[:name] = cut if cut.present?
      end

      @user.update!(attrs)
      if google_method?
        OauthIdentity.create!(
          user: @user,
          provider: OauthIdentity::GOOGLE,
          uid: @google_uid,
          email: @email
        )
      end
      @user.attach_beta_signup_referral!
      Referrals.attach_from_cookie!(user: @user, cookies: @cookies) if @cookies
      Result.new(status: :ok, user: @user, reason: nil)
    end

    def email_taken?
      other = User.find_by(email_address: @email)
      other.present? && other.id != @user.id
    end

    def google_uid_taken?
      return false unless google_method?

      identity = OauthIdentity.find_by(provider: OauthIdentity::GOOGLE, uid: @google_uid)
      identity.present? && identity.user_id != @user.id
    end

    def email_ok?
      @email.present? && @email.length <= User::EMAIL_MAX && @email.match?(URI::MailTo::EMAIL_REGEXP)
    end

    def password_ok?
      @password.length >= User::PASSWORD_MIN && @password.length <= User::PASSWORD_MAX
    end

    def email_method?
      @method == "email"
    end

    def google_method?
      @method == "google"
    end

    def invalid(reason)
      Result.new(status: :invalid, user: @user, reason: reason)
    end
  end
end
