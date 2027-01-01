# frozen_string_literal: true

# Door for the first-win start flow. Public traffic stays on the landing page
# until the ops switch, a signed secret-link cookie, or a guest session opens it.
class NewStart
  COOKIE = :lp_new_start
  COOKIE_TTL = 30.days
  SETTING_KEY = "feature.new_start"
  WORDS_MAX = 50
  SIGN_LONG_AFTER = 20
  CLEAR_CUT_AFTER = 12
  LEFT_HINT_AT = 10

  def self.open?(cookies:, user:)
    return true if in_start?(user)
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

  def self.in_start?(user)
    return false if user.blank?
    return true if user.guest?

    user.needs_onboarding? && draft_for(user)["saved"].present?
  end

  def self.animal_picked?(user)
    in_start?(user) && user.avatar_key.present? && user.companion_pick_done?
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

  def self.later?(user)
    draft_for(user)["later"] == true
  end

  def self.saved?(user)
    draft_for(user)["saved"].present?
  end

  def self.save_later?(user)
    draft_for(user)["save_later"] == true
  end

  def self.date_choice(user)
    draft_for(user)["date_choice"].to_s.presence
  end

  def self.start_journey(user)
    return if user.blank?

    user.life_journeys.active.order(id: :desc).find do |item|
      item.setup_flag(Onboarding::Bootstrap::BOOTSTRAP_FLAG) == "true"
    end
  end

  def self.start_goal(user)
    journey = start_journey(user)
    return if journey.blank?

    user.strategy_goals.where(life_journey_id: journey.id).for_kind("goal").first
  end

  def self.day_name(date)
    return "" if date.blank?

    far = (date - Date.current).abs > 300
    far ? I18n.l(date, format: "%-d %B %Y") : I18n.l(date, format: "%-d %B")
  end

  def self.days_to_go(due_on)
    return if due_on.blank?

    days = (due_on - Date.current).to_i
    return if days < 1

    days == 1 ? I18n.t("start.date_days_one") : I18n.t("start.date_days_other", count: days)
  end

  def self.in_user_zone(user)
    zone = user&.notification_preference&.time_zone
    found = Time.find_zone(zone) if zone.present?
    if found
      Time.use_zone(found) { yield }
    else
      yield
    end
  end

  def self.first_battle(user)
    return if user.blank?

    journey = start_journey(user)
    return if journey.blank?

    camp_id = journey.setup_flag(Onboarding::Bootstrap::FIRST_CAMP_ID_FLAG).to_i
    return if camp_id.zero?

    camp = user.strategy_goals
      .where(life_journey_id: journey.id)
      .for_kind("project")
      .not_holding
      .find_by(id: camp_id)
    return if camp.blank?

    user.strategy_goals
      .where(life_journey_id: journey.id, parent_id: camp.id)
      .for_kind("day")
      .not_holding
      .order(:id)
      .first
  end

  def self.first_battle_won?(user)
    first_battle(user)&.completed?
  end

  # A changed goal closes the first battle until the win is saved again.
  # Without this the climber wins on a mountain that still has the old goal.
  def self.first_battle_open?(user)
    battle = first_battle(user)
    battle.present? && !battle.completed? && goal_ready?(user) && win_ready?(user)
  end

  def self.resume_path(user)
    helpers = Rails.application.routes.url_helpers
    words = goal_words(user)

    if !animal_picked?(user)
      helpers.start_path
    elsif words.blank?
      helpers.start_goal_path
    elsif first_battle_won?(user)
      if date_choice(user).blank?
        helpers.start_won_path
      elsif saved?(user) || save_later?(user)
        helpers.start_reminders_path
      else
        helpers.start_save_path
      end
    elsif first_battle_open?(user)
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
