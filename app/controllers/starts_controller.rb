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

  before_action :accept_secret_key, only: :show
  before_action :redirect_known_accounts
  before_action :require_open_door
  before_action :require_guest_with_animal, only: %i[ goal save_goal clear save_clear win save_win now ]

  def show
    if NewStart.animal_picked?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    render :show
  end

  def animal
    if NewStart.animal_picked?(current_user)
      redirect_to NewStart.resume_path(current_user)
      return
    end

    track_animal_view unless crawler?
    render :animal
  end

  def pick_animal
    if honeypot_filled?
      render :animal
      return
    end

    key = params[:avatar_key].to_s
    unless User::AVATAR_KEYS.include?(key)
      render :animal, status: :unprocessable_entity
      return
    end

    guest = persist_guest_animal!(key)
    start_new_session_for guest unless current_user&.guest?
    Analytics::Track.call(name: "start_animal_picked", user: guest, properties: { animal: key })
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
    unless NewStart.resume_path(current_user) == start_now_path
      redirect_to NewStart.resume_path(current_user)
      return
    end

    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    @win_words = first_battle_words.presence || NewStart.win_words(current_user)
    render :now
  end

  private

  def accept_secret_key
    return unless NewStart.key_matches?(params[:key])

    NewStart.remember!(cookies)
    redirect_to start_path
  end

  def redirect_known_accounts
    return unless authenticated?
    return if current_user.guest?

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
      if current_user&.guest?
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

  def rate_limited_animal
    @rate_limited = true
    flash.now[:alert] = t("start.rate_limited")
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
    zone = current_user.notification_preference&.time_zone
    found = Time.find_zone(zone) if zone.present?
    goal_words = NewStart.goal_words(current_user)

    if found
      Time.use_zone(found) do
        NewStart::PlantFirstWin.call(user: current_user, goal_words: goal_words, win_words: words)
      end
    else
      NewStart::PlantFirstWin.call(user: current_user, goal_words: goal_words, win_words: words)
    end
  end

  def first_battle_words
    journey = current_user.life_journeys.active.order(id: :desc).find do |item|
      item.setup_flag(Onboarding::Bootstrap::BOOTSTRAP_FLAG) == "true"
    end
    return if journey.blank?

    camp_id = journey.setup_flag(Onboarding::Bootstrap::FIRST_CAMP_ID_FLAG).to_i
    return if camp_id.zero?

    camp = current_user.strategy_goals
      .where(life_journey_id: journey.id)
      .for_kind("project")
      .not_holding
      .find_by(id: camp_id)
    return if camp.blank?

    current_user.strategy_goals
      .where(life_journey_id: journey.id, parent_id: camp.id)
      .for_kind("day")
      .not_holding
      .order(:id)
      .first
      &.title
  end
end
