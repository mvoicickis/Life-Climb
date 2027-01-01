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
  before_action :require_guest_with_animal, only: %i[ goal save_goal clear save_clear win ]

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
      redirect_to start_win_path
      return
    end

    ready = !NewStart::GoalClear.needed?(words)
    current_user.update!(
      start_draft: NewStart.draft_for(current_user).merge(
        "goal" => words,
        "goal_ready" => ready
      )
    )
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

    mark_goal_ready!(words)
    redirect_to start_win_path
  end

  def win
    unless NewStart.resume_path(current_user) == start_win_path
      redirect_to NewStart.resume_path(current_user)
      return
    end

    @animal_key = current_user.avatar_key
    @goal_words = NewStart.goal_words(current_user)
    render :win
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
    @fit_goal = NewStart::GoalClear.fit_goal?(@goal_words)
    @clear_words = ""
    @goal_error = nil
  end

  def clear_step_open?
    words = NewStart.goal_words(current_user)
    words.present? && !NewStart.goal_ready?(current_user) && NewStart::GoalClear.needed?(words)
  end

  def mark_goal_ready!(words)
    current_user.update!(
      start_draft: NewStart.draft_for(current_user).merge(
        "goal" => words,
        "goal_ready" => true
      )
    )
  end
end
