# frozen_string_literal: true

# Door for the first-win start flow. Public traffic stays on the landing page
# until the ops switch, a signed secret-link cookie, or a guest session opens it.
class NewStart
  COOKIE = :lp_new_start
  COOKIE_TTL = 30.days
  SETTING_KEY = "feature.new_start"

  def self.open?(cookies:, user:)
    return true if user&.guest?
    return true if AppSetting.truthy?(SETTING_KEY)

    cookies.signed[COOKIE].present?
  end

  def self.key_matches?(provided)
    expected = ENV["NEW_START_KEY"].to_s.strip
    given = provided.to_s.strip
    return false if expected.blank? || given.blank?

    ActiveSupport::SecurityUtils.secure_compare(
      Digest::SHA256.hexdigest(expected),
      Digest::SHA256.hexdigest(given)
    )
  end

  def self.remember!(cookies)
    cookies.signed[COOKIE] = {
      value: "1",
      expires: COOKIE_TTL.from_now,
      httponly: true,
      same_site: :lax,
      secure: Rails.env.production?
    }
  end

  def self.animal_picked?(user)
    user&.guest? && user.avatar_key.present? && user.companion_pick_done?
  end

  def self.resume_path(user)
    animal_picked?(user) ? Rails.application.routes.url_helpers.start_goal_path : Rails.application.routes.url_helpers.start_path
  end
end
