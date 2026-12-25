class DashboardController < ApplicationController
  include Dashboard::TodaySurface
  include Dashboard::CampFinishedMoment
  include PushOfferEndpoint
  include FirstTips::Assign

  def show
    promote_legacy_tree_users!
    show_v2
  end

  private

  # Signed-out Today is the Play app start URL. Send them to landing first,
  # and keep ?distribution=play so the Play cookie path stays the same as /.
  def request_authentication
    if request.get? && request.format.html?
      redirect_to(params[:distribution] == "play" ? root_path(distribution: "play") : root_path)
      return
    end

    super
  end

  # Old accounts still on planning_version 1 get the Life Tree Home.
  # Product is one-mountain v2 everywhere — graduate them on visit.
  def promote_legacy_tree_users!
    return if read_only_impersonation?
    return if current_user.planning_v2?

    current_user.update!(planning_version: 2)
  end

  def show_v2
    @journey = current_user.primary_focused_journey
    unless @journey
      if current_user.life_journeys.where(status: "completed").exists?
        redirect_to next_mountain_path and return
      end
      if current_user.life_journeys.active.any?
        redirect_to life_journey_path(current_user.life_journeys.active.order(:id).first) and return
      end
      redirect_to(current_user.onboarding_completed? ? new_life_journey_path : v2_onboarding_path) and return
    end

    assign_today_battle_surface!(reconcile: true)

    @battle_celebrate = flash[:battle_celebrate].present?
    @life_points = current_user.reload.life_points
    @climb_streak = Climb::Streak.status(user: current_user)
    @day_shield = Today::DayShield.status(user: current_user)
    habits_on = current_user.local_today
    @commitment =
      if read_only_impersonation?
        Today::Commitment.progress(user: current_user, journey: @journey, habits_on: habits_on)
      else
        Today::Commitment.touch_met_streak!(user: current_user, journey: @journey, habits_on: habits_on)
      end
    @commitment_level_up = Today::Commitment.suggest_level_up?(journey: @journey, habits_on: habits_on)
    @next_action = Strategy::NextAction.for(
      user: current_user,
      session: session,
      journey: @journey
    )
    @battlefield_day_ended = Today::BattlefieldDay.ended?(session)
    @battlefield_health = Today::BattlefieldHealth.call(
      open_count: @battle_open_count,
      total_count: @battle_total_count,
      habits: @habits,
      habits_on: habits_on
    )
    assign_battlefield_prompt!
    assign_end_of_day!
    # Read-only overshoot display — never sync! / award on GET.
    day_pct = Today::DayPercent.call(
      user: current_user,
      habits: @habits,
      todos: @daily_todos,
      habits_on: habits_on
    )
    @day_percent = day_pct.percent
    @overshoot_bonus = current_user.day_overshoot_bonuses.find_by(on_date: Date.current)
    @push_offer_show_on_visit = push_offer_show_on_today_visit?
    assign_streak_moment!
    assign_today_camp_done_prompt!
    assign_camp_finished_moment_from_link!
    if @camp_done_card.present? || helpers.camp_finished_next_preview?
      @first_tip = nil
    else
      assign_first_tip_for_today!
    end
    render "dashboard/show_v2"
  end

  def assign_streak_moment!
    return if read_only_impersonation?

    @streak_moment = Today::StreakMoment.present_for!(user: current_user)
  end
end
