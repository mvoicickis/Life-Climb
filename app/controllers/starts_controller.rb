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

  def show
    if NewStart.animal_picked?(current_user)
      redirect_to start_goal_path
      return
    end

    render :show
  end

  def animal
    if NewStart.animal_picked?(current_user)
      redirect_to start_goal_path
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
    unless NewStart.animal_picked?(current_user)
      redirect_to start_path
      return
    end

    @animal_key = current_user.avatar_key
    render :goal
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
end
