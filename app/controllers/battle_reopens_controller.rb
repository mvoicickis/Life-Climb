# frozen_string_literal: true

# Undo a Mountain battle win (reopen day + daily todo).
class BattleReopensController < ApplicationController
  include MountainSheetRefresh
  include TrailMountainSummitSwap

  def create
    battle = current_user.strategy_goals.battles.find(params[:id])
    journey = battle.life_journey || current_user.primary_focused_journey
    project = battle.parent
    plan = project&.parent if project&.parent&.plan?
    capture_trail_summit_was_summit!(plan)

    unless battle.parent&.completed?
      ActiveRecord::Base.transaction do
        todo = won_todo_for(battle)
        battle.reopen!
        if todo
          Strategy::Quantity::Unlog.call(daily_todo: todo) unless battle.practice_tasks.any?
          todo.update!(completed_at: nil)
        end
        Strategy::SyncCompletion.resync!(node: battle.parent) if battle.parent
      end
    end

    respond_to_reopen(journey, battle)
  rescue ActiveRecord::RecordNotFound
    redirect_to dashboard_path, alert: t("dash.battle_angles.invalid"), status: :see_other
  end

  private

  # A battle that comes back has one row for each day. Undo is for today, the older wins stay won.
  def won_todo_for(battle)
    todos = current_user.daily_todos.where(strategy_goal_id: battle.id).where.not(completed_at: nil)
    todos = todos.for_day if battle.repeat_recurring?
    todos.order(scheduled_on: :desc, id: :desc).first
  end

  def respond_to_reopen(journey, battle)
    assign_mountain_sheet_for!(battle)
    @journey = journey || @journey
    @battle = battle.reload
    prepare_trail_mountain_summit_swap!(plan: @plan, journey: @journey, goal: @goal) if @plan.present?
    respond_to do |format|
      format.turbo_stream { render :create, status: :ok }
      format.html do
        redirect_to mountain_return_path(journey, battle), status: :see_other
      end
    end
  end

  def mountain_return_path(journey, battle)
    project = battle.parent
    plan = project&.parent
    goal = plan&.parent || project&.root_goal
    life_journey_path(
      journey,
      goal_id: goal&.id,
      plan_id: plan&.id,
      focus_id: project&.id
    )
  end
end
