# frozen_string_literal: true

class StartsController < ApplicationController
  allow_unauthenticated_access
  skip_onboarding_check
  layout "start"

  ANIMAL_CHARACTERS = V2OnboardingsController::ANIMAL_CHARACTERS

  RATE_LIMIT_CACHE = Object.new.tap do |store|
    store.define_singleton_method(:increment) do |key, amount, expires_in:|
      Rails.cache.increment(key, amount, expires_in: expires_in)
    end
  end

  rate_limit to: 30, within: 15.minutes, only: :pick_animal, with: -> { rate_limited_animal }, store: RATE_LIMIT_CACHE
  rate_limit to: 10, within: 15.minutes, only: :create_save_email, name: "start-save-email",
             with: -> { rate_limited_save_email }, store: RATE_LIMIT_CACHE

  before_action :accept_secret_key, only: :show
  before_action :redirect_known_accounts
  before_action :require_open_door
  before_action :require_guest_with_animal, only: %i[ goal save_goal clear save_clear win save_win now save_now later save_later won day date save_date save save_email create_save_email save_climb_later reminders ]
  before_action :redirect_after_first_win, only: %i[ show animal pick_animal goal save_goal clear save_clear win save_win now save_now later save_later ]

  def show
    if NewStart.animal_picked?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    render :show
  end

  def animal
    load_animal_screen
    track_animal_view unless crawler? || NewStart.animal_picked?(current_user)
    render :animal
  end

  def pick_animal
    if honeypot_filled?
      load_animal_screen
      render :animal
      return
    end

    key = params[:avatar_key].to_s
    unless User::AVATAR_KEYS.include?(key)
      load_animal_screen
      render :animal, status: :unprocessable_entity
      return
    end

    already_picked = NewStart.animal_picked?(current_user)
    previous_key = current_user&.avatar_key.to_s
    guest = persist_guest_animal!(key)
    start_new_session_for guest unless NewStart.in_start?(current_user)
    track_animal_pick(guest, key, already_picked: already_picked, previous_key: previous_key)
    redirect_to start_goal_path
  end

  def goal
    load_goal_screen
    render :goal
  end

  def save_goal
    words = NewStart.clip_words(params[:goal])
    if words.blank?
      load_goal_screen
      @goal_words = params[:goal].to_s
      @goal_error = t("start.goal_need")
      render :goal, status: :unprocessable_entity
      return
    end

    save_time_zone_if_missing!(current_user)

    if NewStart.goal_ready?(current_user) && NewStart.goal_words(current_user) == words
      redirect_to NewStart.resume_path(current_user)
      return
    end

    ready = !NewStart::GoalClear.needed?(words)
    current_user.update!(start_draft: NewStart.draft_with_goal(current_user, words: words, ready: ready))
    redirect_to(ready ? start_win_path : start_clear_path)
  end

  def clear
    unless clear_step_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_clear_screen
    render :clear
  end

  def save_clear
    unless clear_step_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    save_time_zone_if_missing!(current_user)

    if params[:keep].present?
      mark_goal_ready!(NewStart.goal_words(current_user))
      redirect_to start_win_path
      return
    end

    words = NewStart.clip_words(params[:goal])
    if words.blank?
      load_clear_screen
      @clear_words = params[:goal].to_s
      @goal_error = t("start.goal_need")
      render :clear, status: :unprocessable_entity
      return
    end

    words = NewStart::GoalGroup.whole_goal(NewStart.goal_words(current_user), words)
    mark_goal_ready!(words)
    redirect_to start_win_path
  end

  def win
    unless NewStart.goal_ready?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_win_screen
    render :win
  end

  def save_win
    unless NewStart.goal_ready?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    words = NewStart.clip_words(params[:win])
    if words.blank?
      load_win_screen
      @win_words = params[:win].to_s
      @win_error = t("start.win_need")
      render :win, status: :unprocessable_entity
      return
    end

    save_time_zone_if_missing!(current_user)
    current_user.reload

    begin
      plant_first_win!(words)
    rescue StandardError => e
      # No message in the log: a database error can hold the climber's own words.
      Rails.logger.error("[NewStart] first win save failed: #{e.class} at #{e.backtrace&.first}")
      load_win_screen
      @win_words = words
      @win_error = t("start.not_saved")
      render :win, status: :unprocessable_entity
      return
    end

    redirect_to start_now_path
  end

  def now
    unless first_battle_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_now_screen
    render :now
  end

  def save_now
    unless first_battle_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    save_time_zone_if_missing!(current_user)
    current_user.reload

    begin
      win_first_battle!
    rescue StandardError => e
      # No message in the log: a database error can hold the climber's own words.
      Rails.logger.error("[NewStart] first battle win failed: #{e.class} at #{e.backtrace&.first}")
      load_now_screen
      @win_error = t("start.not_saved")
      render :now, status: :unprocessable_entity
      return
    end

    redirect_to start_won_path
  end

  def later
    unless first_battle_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_now_screen
    render :later
  end

  def save_later
    unless first_battle_open?
      redirect_to NewStart.resume_path(current_user)
      return
    end

    current_user.update!(start_draft: NewStart.draft_for(current_user).merge("later" => true))
    redirect_to start_later_path
  end

  def won
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_now_screen
    render :won
  end

  def day
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    @animal_key = current_user.avatar_key
    render :day
  end

  def date
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_date_screen
    render :date
  end

  def save_date
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    save_time_zone_if_missing!(current_user)
    current_user.reload

    begin
      NewStart.in_user_zone(current_user) do
        NewStart::SetGoalDate.call(user: current_user, choice: params[:choice], day: params[:day])
      end
    rescue NewStart::SetGoalDate::Invalid
      load_date_screen
      @date_error = t("start.date_need")
      render :date, status: :unprocessable_entity
      return
    rescue StandardError => e
      # No message in the log: a database error can hold the climber's own words.
      Rails.logger.error("[NewStart] goal date save failed: #{e.class} at #{e.backtrace&.first}")
      load_date_screen
      keep_sent_date
      @date_error = t("start.not_saved")
      render :date, status: :unprocessable_entity
      return
    end

    redirect_to start_save_path
  end

  def save
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    if NewStart.date_choice(current_user).blank?
      redirect_to start_date_path
      return
    end

    if NewStart.saved?(current_user)
      redirect_to start_reminders_path
      return
    end

    load_save_screen
    track_save_view unless crawler?
    render :save
  end

  def save_email
    unless save_screen_open?
      return
    end

    if NewStart.saved?(current_user)
      redirect_to start_reminders_path
      return
    end

    load_save_email_screen
    render :save_email
  end

  def create_save_email
    unless save_screen_open?
      return
    end

    if NewStart.saved?(current_user)
      redirect_to start_reminders_path
      return
    end

    begin
      result = NewStart::SaveClimb.call(
        user: current_user,
        method: "email",
        email: params[:email],
        password: params[:password],
        cookies: cookies
      )
    rescue StandardError => e
      # No message in the log: a database error can hold the climber's email.
      Rails.logger.error("[NewStart] email save failed: #{e.class}")
      load_save_email_screen
      @save_error = t("start.not_saved")
      render :save_email, status: :unprocessable_entity
      return
    end

    if result.ok?
      Analytics::Track.call(name: "start_saved", user: result.user, properties: { method: "email" })
      complete_sign_in!(result.user, new_account: false, replace_sessions: true)
      return
    end

    load_save_email_screen
    @save_error = save_email_error(result)
    render :save_email, status: :unprocessable_entity
  end

  def save_climb_later
    unless save_screen_open?
      return
    end

    current_user.update!(start_draft: NewStart.draft_for(current_user).merge("save_later" => true))
    Analytics::Track.call(name: "start_save_later", user: current_user)
    redirect_to start_reminders_path
  end

  def reminders
    unless NewStart.first_battle_won?(current_user) && NewStart.date_choice(current_user).present? &&
           (NewStart.saved?(current_user) || NewStart.save_later?(current_user))
      redirect_to NewStart.resume_path(current_user)
      return
    end

    load_now_screen
    @climb_saved = NewStart.saved?(current_user)
    render :reminders
  end

  private

  def accept_secret_key
    return unless NewStart.key_matches?(params[:key])

    NewStart.remember!(cookies)
    redirect_to start_path
  end

  def redirect_known_accounts
    return unless authenticated?
    return if NewStart.in_start?(current_user)

    if current_user.needs_onboarding?
      redirect_to v2_onboarding_path
    else
      redirect_to dashboard_path
    end
  end

  def require_open_door
    return if performed?
    return if NewStart.open?(cookies: cookies, user: current_user)

    redirect_to root_path
  end

  def require_guest_with_animal
    return if performed?
    return if NewStart.animal_picked?(current_user)

    redirect_to start_path
  end

  def persist_guest_animal!(key)
    guest = nil

    User.transaction do
      if NewStart.in_start?(current_user)
        guest = current_user
        guest.update!(avatar_key: key, character: ANIMAL_CHARACTERS.fetch(key))
        guest.mark_companion_pick_done!
      else
        guest = User.create_guest!(avatar_key: key, character: ANIMAL_CHARACTERS.fetch(key))
        guest.mark_companion_pick_done!
        capture_time_zone!(guest)
        Referrals.attach_from_cookie!(user: guest, cookies: cookies)
      end
    end

    guest
  end

  def capture_time_zone!(user)
    zone = params[:time_zone].to_s.strip
    return if zone.blank?
    return unless valid_iana_time_zone?(zone)

    user.create_notification_preference!(time_zone: zone)
  rescue ActiveRecord::RecordInvalid
    # Animal pick must not fail if preference creation fails.
  end

  def save_time_zone_if_missing!(user)
    zone = params[:time_zone].to_s.strip
    return if zone.blank?
    return unless valid_iana_time_zone?(zone)

    preference = user.notification_preference
    if preference
      preference.update!(time_zone: zone) if preference.time_zone.blank?
    else
      user.create_notification_preference!(time_zone: zone)
    end
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    # Goal save must not fail if the time zone cannot be stored.
  end

  def valid_iana_time_zone?(zone)
    TZInfo::Timezone.get(zone)
    true
  rescue TZInfo::InvalidTimezoneIdentifier
    false
  end

  def honeypot_filled?
    params[:company].present?
  end

  def crawler?
    request.user_agent.to_s.match?(/bot|crawl|spider|facebookexternalhit/i)
  end

  def track_animal_view
    Analytics::Track.call(name: "start_animal_viewed")
  end

  def track_animal_pick(guest, key, already_picked:, previous_key:)
    if already_picked
      if previous_key != key
        Analytics::Track.call(name: "start_animal_changed", user: guest, properties: { animal: key })
      end
    else
      Analytics::Track.call(name: "start_animal_picked", user: guest, properties: { animal: key })
    end
  end

  def load_animal_screen
    @animal_key = current_user&.avatar_key
  end

  def rate_limited_animal
    @rate_limited = true
    flash.now[:alert] = t("start.rate_limited")
    load_animal_screen
    render :animal, status: :too_many_requests
  end

  def load_goal_screen
    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    @arrive = @goal_words.blank?
    @goal_error = nil
  end

  def load_clear_screen
    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    @clear_question = NewStart::GoalGroup.question_for(@goal_words)
    @clear_ideas = NewStart::GoalGroup.ideas_for(@goal_words)
    @clear_words = ""
    @goal_error = nil
  end

  def clear_step_open?
    words = NewStart.goal_words(current_user)
    words.present? && !NewStart.goal_ready?(current_user) && NewStart::GoalClear.needed?(words)
  end

  def mark_goal_ready!(words)
    current_user.update!(start_draft: NewStart.draft_with_goal(current_user, words: words, ready: true))
  end

  def load_win_screen
    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    @win_words = NewStart.win_words(current_user)
    @win_ideas = NewStart::WinIdeas.for(@goal_words)
    @win_error = nil
  end

  def plant_first_win!(words)
    goal_words = NewStart.goal_words(current_user)
    NewStart.in_user_zone(current_user) do
      NewStart::PlantFirstWin.call(user: current_user, goal_words: goal_words, win_words: words)
    end
  end

  def win_first_battle!
    NewStart.in_user_zone(current_user) do
      NewStart::WinFirstBattle.call(user: current_user)
    end
  end

  def first_battle_open?
    NewStart.first_battle_open?(current_user)
  end

  def load_now_screen
    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    @win_words = NewStart.first_battle(current_user)&.title.presence || NewStart.win_words(current_user)
    @win_error = nil
  end

  def save_screen_open?
    unless NewStart.first_battle_won?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return false
    end

    if NewStart.date_choice(current_user).blank?
      redirect_to start_date_path
      return false
    end

    true
  end

  def load_save_screen
    load_now_screen
    @date_choice = NewStart.date_choice(current_user)
    @goal_due_on = NewStart.start_goal(current_user)&.due_on
  end

  def load_save_email_screen
    @email_value = request.post? ? params[:email].to_s : ""
    @save_error = nil
  end

  def save_email_error(result)
    if result.taken?
      t("start.save_email_taken")
    elsif result.reason == :email
      t("start.save_email_bad")
    elsif result.reason == :password
      t("start.save_password_bad")
    else
      t("start.not_saved")
    end
  end

  def rate_limited_save_email
    load_save_email_screen
    @save_error = t("start.rate_limited")
    render :save_email, status: :too_many_requests
  end

  def track_save_view
    Analytics::Track.call(name: "start_save_viewed", user: current_user)
  end

  def load_date_screen
    @goal_words = NewStart.goal_words(current_user)
    @date_choice = NewStart.date_choice(current_user)
    @goal_due_on = NewStart.start_goal(current_user)&.due_on
    @picked_day = @date_choice == "day" ? @goal_due_on : nil
    @date_error = nil
    @today = Date.current
    @min_day = @today + 1
    @max_day = @today.advance(years: 10)
    @three_months_on = @today.advance(months: 3)
    @year_on = @today.advance(years: 1)
    @days_to_go = @date_choice.present? && @date_choice != "none" ? NewStart.days_to_go(@goal_due_on) : nil
  end

  # The save failed, but the pick was fine: "Tap to try again" needs it on the page.
  def keep_sent_date
    @date_choice = params[:choice].to_s
    @picked_day = @date_choice == "day" ? Date.iso8601(params[:day].to_s) : nil
    @days_to_go = nil
  end

  def redirect_after_first_win
    return if performed?
    return unless NewStart.first_battle_won?(current_user)

    redirect_to NewStart.resume_path(current_user)
  end
end
