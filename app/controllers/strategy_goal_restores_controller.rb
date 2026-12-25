# frozen_string_literal: true

# Restore the last destroyed strategy goal from a short-lived session stash (Mountain undo toast).
# Limitation: restores one flat node snapshot only (no deep child tree).
# The bar shows for 10 seconds. A slow phone gets a little more.
class StrategyGoalRestoresController < ApplicationController
  include CampArrangementTrailRefresh
  include TrailMountainSummitSwap

  TTL_SECONDS = 20

  def create
    stash = session[:last_destroyed_goal]
    session.delete(:last_destroyed_goal)

    if stash.blank? || stash["user_id"].to_i != current_user.id
      return restore_fail(alert: t("strategy.rpg.trail.undo_expired"))
    end

    stamped = stash["stamped_at"].to_i
    if stamped <= 0 || (Time.current.to_i - stamped) > TTL_SECONDS
      return restore_fail(alert: t("strategy.rpg.trail.undo_expired"))
    end

    attrs = stash.fetch("attrs")
    reparented_battle_ids = Array(stash["reparented_battle_ids"]).map(&:to_i)
    restore_plan =
      if attrs["horizon"] == "project" && attrs["parent_id"].present?
        current_user.strategy_goals.for_kind("plan").find_by(id: attrs["parent_id"])
      end
    capture_trail_summit_was_summit!(restore_plan) if restore_plan.present?

    goal = current_user.strategy_goals.new(attrs)
    goal.stage_explicit = true if goal.project?
    goal.save!
    relink_quantity_logs!(goal, stash["old_id"])
    relink_kept_wins!(goal, stash["old_id"])

    if goal.project? && reparented_battle_ids.any?
      restore_battles_from_holding!(goal:, battle_ids: reparented_battle_ids)
    end

    Strategy::CascadeToDaily.call(user: current_user, life_area: goal.life_area) if goal.day?
    Strategy::SyncCompletion.resync!(node: goal.parent) if goal.parent

    @restored = goal.reload
    @arrange_overlay_requested = params[:arrange_open].present?
    plan = goal.parent if goal.project? && goal.parent&.plan?
    plan ||= goal.ancestor_chain.reverse.find(&:plan?) if goal.project?
    if plan.present?
      journey = goal.life_journey || current_user.primary_focused_journey
      assign_camp_arrangement_trail_refresh!(
        plan: plan,
        journey: journey,
        arrange_overlay_open: params[:arrange_open].present?
      )
      @goal = plan.root_goal
      prepare_trail_mountain_summit_swap!(plan: plan, journey: journey, goal: @goal)
    end

    respond_to do |format|
      format.turbo_stream { render :create }
      format.html do
        # What came back is there to see, so no message pushes the page down.
        redirect_to restore_return_path(goal), status: :see_other
      end
    end
  rescue ActiveRecord::RecordInvalid, KeyError, TypeError
    restore_fail(alert: t("strategy.rpg.trail.undo_expired"))
  end

  private

  def restore_battles_from_holding!(goal:, battle_ids:)
    journey = goal.life_journey || current_user.primary_focused_journey
    holding = Strategy::HoldingProject.ensure!(user: current_user, journey: journey)

    current_user.strategy_goals.where(
      id: battle_ids,
      horizon: "day",
      parent_id: holding.id
    ).find_each do |battle|
      battle.update!(parent: goal)
      Strategy::CascadeToDaily.sync_goal!(user: current_user, goal: battle)
    end
  end

  # Undo gives the battle a new id. Its kept numbers go back to it.
  def relink_quantity_logs!(goal, old_id)
    return if old_id.blank?

    ids = current_user.strategy_quantity_logs.where(strategy_goal_id: nil)
                      .select { |log| log.goal_snapshot&.dig("id") == old_id.to_i }.map(&:id)
    return if ids.empty?

    StrategyQuantityLog.where(id: ids).update_all(
      strategy_goal_id: goal.id, source_day_id: (goal.id if goal.day?), goal_snapshot: nil
    )
    logs = StrategyQuantityLog.where(id: ids)
    goal.update!(
      current_amount: goal.quantity_range? ? StrategyQuantityLog.latest_amount_for(goal) : logs.sum(:amount)
    )
  end

  # The battle is back, so its wins belong to it again and count once.
  def relink_kept_wins!(goal, old_id)
    return if old_id.blank? || !goal.day?

    current_user.daily_todos.where(kept_goal_id: old_id, strategy_goal_id: nil)
                .update_all(strategy_goal_id: goal.id, kept_goal_id: nil, kept_journey_id: nil)
  end

  def restore_fail(alert:)
    respond_to do |format|
      format.turbo_stream do
        host = params[:arrange_open].present? ? "trail-toast-host" : "trail-map-toast"
        render turbo_stream: turbo_stream.update(host, partial: "life_journeys/trail_toast", locals: { title: alert }),
               status: :unprocessable_entity
      end
      format.html { redirect_back_fallback(alert: alert) }
    end
  end

  def restore_return_path(goal)
    journey = goal.life_journey || current_user.primary_focused_journey
    case goal.kind
    when "project"
      plan = goal.parent&.plan? ? goal.parent : goal.ancestor_chain.reverse.find(&:plan?)
      life_journey_path(journey, goal_id: goal.root_goal&.id, plan_id: plan&.id, focus_id: goal.id)
    when "day"
      project = goal.parent
      plan = project&.parent
      # Back to the open camp, where the battle was deleted.
      life_journey_path(journey, goal_id: goal.root_goal&.id, plan_id: plan&.id, focus_id: project&.id, open_camp: project&.id)
    else
      life_journey_path(journey)
    end
  end

  def redirect_back_fallback(alert:)
    redirect_to(request.referer.presence || dashboard_path, alert: alert, status: :see_other)
  end
end
