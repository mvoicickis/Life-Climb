# frozen_string_literal: true

# Door for the first-win start flow. Public traffic stays on the landing page
# until the ops switch, a signed secret-link cookie, or a guest session opens it.
class NewStart
  COOKIE = :lp_new_start
  COOKIE_TTL = 30.days
  SETTING_KEY = "feature.new_start"
  WORDS_MAX = 50
  SIGN_LONG_AFTER = 20
  CLEAR_CUT_AFTER = 18
  LEFT_HINT_AT = 10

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

  def self.draft_for(user)
    raw = user&.start_draft
    raw.is_a?(Hash) ? raw.stringify_keys : {}
  end

  def self.goal_words(user)
    draft_for(user)["goal"].to_s
  end

  def self.language_names
    Array(I18n.t("start.language_names"))
  end

  def self.goal_ready?(user)
    draft_for(user)["goal_ready"] == true
  end

  def self.win_words(user)
    draft_for(user)["win"].to_s
  end

  def self.win_ready?(user)
    draft_for(user)["win_ready"] == true
  end

  def self.clip_words(value)
    value.to_s.strip[0, WORDS_MAX].to_s
  end

  def self.sign_long?(words)
    words.to_s.strip.length > SIGN_LONG_AFTER
  end

  def self.clear_goal_long?(words)
    words.to_s.strip.length > CLEAR_CUT_AFTER
  end

  def self.letters_left(value)
    WORDS_MAX - value.to_s.length
  end

  # A new goal keeps words the person wrote. Our own win idea is emptied.
  # The win is not ready until they save it again.
  def self.draft_with_goal(user, words:, ready:)
    draft = draft_for(user)
    changed = draft["goal"].to_s != words.to_s
    attrs = {
      "goal" => words,
      "goal_ready" => ready,
      "win_ready" => changed ? false : draft["win_ready"] == true
    }
    attrs["win"] = "" if changed && WinIdeas.our_idea?(draft["win"])
    draft.merge(attrs)
  end

  # Long goals stay whole in the field. The bubble and Keep get a short cut.
  def self.short_goal(words, limit:)
    text = words.to_s.strip
    return text if text.length <= limit

    "#{text[0, limit - 1]}…"
  end

  def self.resume_path(user)
    helpers = Rails.application.routes.url_helpers
    words = goal_words(user)

    if !animal_picked?(user)
      helpers.start_path
    elsif words.blank?
      helpers.start_goal_path
    elsif win_ready?(user) && goal_ready?(user)
      helpers.start_now_path
    elsif goal_ready?(user)
      helpers.start_win_path
    elsif GoalClear.needed?(words)
      helpers.start_clear_path
    else
      helpers.start_win_path
    end
  end
end
