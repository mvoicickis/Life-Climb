# frozen_string_literal: true

module RequireOnboarding
  extend ActiveSupport::Concern

  included do
    before_action :redirect_to_onboarding_if_needed
  end

  class_methods do
    def skip_onboarding_check(**options)
      skip_before_action :redirect_to_onboarding_if_needed, **options
    end
  end

  private

  def redirect_to_onboarding_if_needed
    return unless authenticated?
    return if onboarding_flow_controller?

    current_user.update!(planning_version: 2) if current_user && !current_user.planning_v2? && !impersonating?
    if current_user&.needs_onboarding?
      redirect_to(NewStart.in_start?(current_user) ? start_resume_path : v2_onboarding_path) and return
    end

    # How-guide is optional after forge — never block Today / Mountain / Journey.
    redirect_to_strategy_if_hierarchy_incomplete
  end

  def redirect_to_strategy_if_hierarchy_incomplete
    return if hierarchy_gate_exempt?
    return if Strategy::HierarchyReady.call(user: current_user)

    journey = current_user.primary_focused_journey || current_user.life_journeys.with_destination.order(:id).first
    if journey
      redirect_to life_journey_path(journey), status: :see_other
    else
      redirect_to new_life_journey_path
    end
  end

  def onboarding_flow_controller?
    %w[onboarding sessions registrations passwords omniauth_callbacks v2_onboardings base_camp_intros life_area_selections next_mountains two_factor_sessions].include?(controller_name)
  end

  def hierarchy_gate_exempt?
    return true if controller_path.start_with?("admin", "developer", "settings")

    # Today stays reachable: empty / plan-route / handoff states guide players to Mountain.
    # Completing Today actions must not bounce mid-fight when the spine is still growing.
    %w[
      dashboard
      quick_battles
      today_battles
      today_commitments
      today_end_days
      plan_tomorrow_battles
      eod_acknowledges
      cheer_seens
      today_missions
      streak_commitments
      day_shield_tips
      battle_completions
      completions
      daily_logs
      daily_todos
      mission_completions
      life_journeys
      strategy_goals
      strategy_goal_completions
      strategy_goal_camp_days
      first_climbs
      life_journey_plant_destinations
      companion_guides
      weekly_planners
      strategy_helps
      journey_completions
      journey_targets
      battle_wins
      battle_reopens
      strategy_quantity_logs
      strategy_goal_restores
      mountain_trail_tours
      first_camp_reveals
      first_camp_battles
      camp_arrangements
      settings
      push_subscriptions
      native_push_tokens
      push_configs
      notification_time_zones
      two_factors
      two_factor_sessions
      locales
      feedbacks
      supports
      abouts
      pricing
      life_points
      progress
      push_offers
      focus
      focuses
      worlds
      pages
      finished_products
      buildings
      today_actions
      areas
      habits
      habit_improvement_projects
      strategy_goal_habit_links
      first_tip_acks
    ].include?(controller_name)
  end
end
