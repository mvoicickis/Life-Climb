# frozen_string_literal: true

# Mountain sticky mark-complete / reopen for Plans and Projects.
class StrategyGoalCompletionsController < ApplicationController
  include MountainSheetRefresh
  include TrailMountainSummitSwap
  include Dashboard::TodaySurface

  before_action :require_planning_v2
  before_action :set_goal
  before_action :reject_holding

  def create
    unless @goal.plan? || @goal.project? || @goal.goal?
      return respond_invalid
    end

    plan = summit_swap_plan_for(@goal)
    capture_trail_summit_was_summit!(plan)
    @goal.manually_complete!
    Strategy::SyncCompletion.resync!(node: @goal)
    assign_completion_stream_context!
    assign_today_camp_finish_stream!
    assign_today_camp_finished_moment!
    prepare_trail_mountain_summit_swap!(plan: @plan, journey: @journey, goal: @goal) if @plan.present?
    respond_completion(:create)
  rescue ActiveRecord::RecordInvalid
    respond_failure
  end

  def destroy
    unless @goal.plan? || @goal.project?
      return respond_invalid
    end

    plan = summit_swap_plan_for(@goal)
    capture_trail_summit_was_summit!(plan)
    @goal.manually_reopen!
    Strategy::SyncCompletion.resync!(node: @goal)
    assign_completion_stream_context!
    assign_today_camp_finish_stream!
    prepare_trail_mountain_summit_swap!(plan: @plan, journey: @journey, goal: @goal) if @plan.present?
    respond_completion(:destroy)
  rescue ActiveRecord::RecordInvalid
    respond_failure
  end

  private

  def set_goal
    @goal = current_user.strategy_goals.find(params[:strategy_goal_id])
    @completion_target = @goal
  end

  def reject_holding
    return unless @goal.holding?

    redirect_to fallback_path, alert: t("strategy.rpg.manual_complete_invalid"), status: :see_other
    throw :abort
  end

  def summit_swap_plan_for(goal)
    return goal if goal.plan?
    return goal.parent if goal.project? && goal.parent&.plan?

    nil
  end

  def assign_completion_stream_context!
    assign_mountain_sheet_for!(@goal.reload)
    @project = @goal if @goal.project?
    return if @plan.blank?

    open_camps = helpers.mountain_trail_open_camps(@plan)
    open_camps = open_camps.reject { |camp| camp.id == @project&.id }
    @next_camp = helpers.mountain_trail_next_camp(open_camps)
    @mount_next_camp_sheet = next_camp_needs_sheet_mount?
  end

  def next_camp_needs_sheet_mount?
    return false if @next_camp.blank? || @plan.blank?

    trail = Strategy::Trail.for(plan: @plan, ensure_visible_id: @next_camp.id)
    !helpers.mountain_trail_sheet_camp_ids(trail).include?(@next_camp.id)
  end

  def respond_invalid
    respond_to do |format|
      format.html { redirect_to fallback_path, alert: t("strategy.rpg.manual_complete_invalid"), status: :see_other }
      format.turbo_stream { head :unprocessable_entity }
    end
  end

  def respond_failure
    respond_to do |format|
      format.html { redirect_to fallback_path, alert: t("strategy.rpg.manual_complete_invalid"), status: :see_other }
      format.turbo_stream { head :unprocessable_entity }
    end
  end

  def today_finish?
    params[:from].to_s == "today"
  end

  def assign_today_camp_finish_stream!
    return unless today_finish?
    return if @project.blank?

    @journey ||= current_user.primary_focused_journey
    return if @journey.blank?

    assign_today_battle_surface!(reconcile: false)
    assign_today_camp_done_prompt!
    @battlefield_health = Today::BattlefieldHealth.call(
      open_count: @battle_open_count,
      total_count: @battle_total_count,
      habits: @habits,
      habits_on: habits_local_day
    )
  end

  def assign_today_camp_finished_moment!
    return unless today_finish?
    return if @project.blank?

    nodes = Array(@trail&.nodes)
    @camp_finished_moment = {
      camp_name: @project.title,
      battles_won: helpers.mountain_trail_camp_days(@project).count { |day| day.completed_at.present? },
      days_climbed: @today_days_climbed.to_i,
      camps_done: nodes.count { |node| node.state == :done },
      camps_total: [ nodes.size, 1 ].max,
      summit: nodes.present? && nodes.all? { |node| node.state == :done }
    }
  end

  def respond_completion(action)
    respond_to do |format|
      format.turbo_stream { render(today_finish? ? :"today_#{action}" : action, status: :ok) }
      format.html { redirect_to(today_finish? ? dashboard_path : mountain_return_path, status: :see_other) }
    end
  end

  def mountain_return_path
    target = @completion_target || @goal
    journey = current_user.life_journeys.active.find_by(life_area_id: target.life_area_id) ||
              current_user.primary_focused_journey
    return fallback_path if journey.blank?

    case target.kind
    when "goal"
      life_journey_path(journey, goal_id: target.id)
    when "plan"
      life_journey_path(journey, goal_id: target.parent_id, plan_id: target.id)
    when "project"
      plan = target.parent&.plan? ? target.parent : target.ancestor_chain.reverse.find(&:plan?)
      life_journey_path(
        journey,
        goal_id: target.root_goal&.id,
        plan_id: plan&.id,
        focus_id: target.id
      )
    else
      life_journey_path(journey)
    end
  end

  def fallback_path
    journey = current_user.primary_focused_journey
    journey ? life_journey_path(journey) : dashboard_path
  end

  def require_planning_v2
    return if current_user.planning_v2?

    redirect_to life_area_selections_path
  end
end
