# frozen_string_literal: true

# Mountain V4: log a quantity toward a quantified camp or day, optionally winning a battle.
class StrategyQuantityLogsController < ApplicationController
  include MountainSheetRefresh
  include PushOfferEndpoint
  include CampSheetWin
  include TrailMountainSummitSwap

  def create
    project = current_user.strategy_goals.find(params.require(:project_id))
    raise ActiveRecord::RecordNotFound unless project.quantified?

    amount = params.require(:amount)
    battle =
      if params[:battle_id].present?
        current_user.strategy_goals.battles.find(params[:battle_id])
      elsif project.day?
        project
      end

    unless battle_matches_project?(battle, project)
      redirect_to dashboard_path, alert: t("dash.battle_angles.invalid"), status: :see_other and return
    end

    journey = project.life_journey || battle&.life_journey ||
              current_user.life_journeys.active.find_by(id: params[:life_journey_id]) ||
              current_user.primary_focused_journey
    plan = project.parent if project.parent&.plan?
    capture_trail_summit_was_summit!(plan)

    first_win = battle.present? && !current_user.battle_won_once?
    todo = todo_for(battle)
    # A second tap on a slow phone: the battle is won already, so the number is not added twice.
    already_won = todo ? todo.completed? : battle&.completed?
    awarded = 0
    unless already_won
      Strategy::Quantity::Log.call(
        project: project,
        amount: amount,
        user: current_user,
        source_day: battle,
        daily_todo: todo
      )
      awarded = finish_logged_battle!(battle, journey, todo)
    end

    if battle
      assign_camp_sheet_win!(
        battle,
        journey: journey, awarded: awarded, first_win: first_win && awarded.positive?,
        win_number: current_user.daily_todos.where.not(completed_at: nil).count
      )
    else
      assign_mountain_sheet_for!(project)
    end
    prepare_trail_mountain_summit_swap!(plan: @plan, journey: @journey, goal: @goal) if @plan.present?

    camp = @project
    plan = @plan
    goal = @goal
    respond_to do |format|
      format.turbo_stream do
        discard_win_flash!
        render :create, status: :ok
      end
      format.html do
        redirect_to life_journey_path(
                      journey,
                      goal_id: goal&.id,
                      plan_id: plan&.id,
                      focus_id: camp&.id
                    ),
                    status: :see_other
      end
    end
  rescue ArgumentError => e
    redirect_back fallback_location: dashboard_path, alert: e.message, status: :see_other
  rescue ActiveRecord::RecordNotFound
    redirect_to dashboard_path, alert: t("dash.battle_angles.invalid"), status: :see_other
  end

  private

  def battle_matches_project?(battle, project)
    return true if battle.blank?
    return true if battle.id == project.id
    return true if battle.parent_id == project.id
    return true if battle.quantified_path_project&.id == project.id

    false
  end

  # Today's row of the battle. The number is tied to it, so Undo can take it back.
  def todo_for(battle)
    return if battle.blank?

    Strategy::CascadeToDaily.call(user: current_user, life_area: battle.life_area) if battle.life_area
    current_user.daily_todos.for_day.find_by(strategy_goal_id: battle.id)
  end

  def finish_logged_battle!(battle, journey, todo)
    return 0 if battle.blank?

    if todo && !todo.completed?
      result = Battles::CompleteTodo.call(
        todo: todo,
        user: current_user,
        session: session,
        already_logged: true
      )
      flash[:ap_gained] = result.awarded
      flash[:battle_celebrate] = true
      return result.awarded
    end

    if battle.repeat_recurring?
      battle.advance_recurring_schedule!(after: Date.current)
      Strategy::CascadeToDaily.call(user: current_user, life_area: battle.life_area) if battle.life_area
      return 0
    end

    already_paid = Battles::WinAlreadyPaid.for_battle?(battle, todo: todo)
    amount_lp = GameRules::BATTLE_TODO_LP
    awarded = already_paid ? 0 : amount_lp

    ActiveRecord::Base.transaction do
      battle.complete!
      if todo && !todo.completed?
        todo.update!(completed_at: Time.current)
      end
      unless already_paid
        LifePoints::Award.call(
          user: current_user,
          amount: amount_lp,
          reason: I18n.t("battle.lp_reason", title: battle.title),
          source: battle
        )
      end
      Gap::ApplyProgress.call(journey: journey, tier: :todo) if journey
    end

    Climb::Streak.touch!(user: current_user)
    Journeys::SyncClimbFromToday.call(user: current_user) if journey
    Today::OvershootBonus.sync!(user: current_user)
    flash[:ap_gained] = awarded
    flash[:battle_celebrate] = true
    awarded
  end
end
