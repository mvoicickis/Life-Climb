# frozen_string_literal: true

class DailyTodosController < ApplicationController
  include Dashboard::TodaySurface
  include PushOfferEndpoint
  include FirstTips::Assign

  # Freeform battles are planned on Strategy and synced to Today.
  # Today completes / undoes / removes / sets times on already-fed battles.
  def create
    journey = current_user.primary_focused_journey
    redirect_to(
      (journey ? life_journey_path(journey) : dashboard_path),
      alert: t("dash.battle_plan_on_strategy")
    )
  end

  def update
    todo = current_user.daily_todos.find(params[:id])
    if todo.update(todo_time_params)
      redirect_to dashboard_path, notice: t("dash.timeline.time_saved"), status: :see_other
    else
      redirect_to dashboard_path,
                  alert: todo.errors.full_messages.to_sentence.presence || t("dash.timeline.time_save_failed"),
                  status: :see_other
    end
  end

  def complete
    todo = current_user.daily_todos.find(params[:id])
    @todo = todo
    @uncompleted = false

    if todo.completed?
      assign_idempotent_today_win!
    else
      day = todo.strategy_goal
      if day&.practice_tasks&.incomplete&.exists?
        redirect_to dashboard_path, alert: t("dash.checklist_finish_objectives"), status: :see_other
        return
      end

      checklist = day&.practice_tasks&.any?
      project = checklist ? nil : day&.quantified_path_project
      if project && !valid_quantity_amount?(params[:amount])
        redirect_to dashboard_path,
                    alert: t("strategy.quantity.amount_required", unit: project.unit),
                    status: :see_other
        return
      end

      todo.reload
      if todo.completed?
        assign_idempotent_today_win!
      else
        begin
          @win_number = current_user.daily_todos.where.not(completed_at: nil).count + 1
          result = Battles::CompleteTodo.call(
            todo: todo,
            user: current_user,
            session: session,
            amount: params[:amount]
          )
        rescue ArgumentError
          respond_today_win_failure!(t("dash.checklist_finish_objectives"))
          return
        rescue ActiveRecord::RecordInvalid => e
          Rails.logger.error(
            "[DailyTodosController#complete] #{e.class}: #{e.message} " \
            "(record=#{e.record.class.name}##{e.record&.id})"
          )
          alert = e.record.errors.full_messages.to_sentence.presence || t("dash.timeline.time_save_failed")
          respond_today_win_failure!(alert)
          return
        end

        @result = result
        flash[:ap_gained] = result.awarded
        flash[:battle_celebrate] = true
        @win_number ||= current_user.daily_todos.where.not(completed_at: nil).count
        flash[:win_number] = @win_number
        flash[:push_offer_eligible] = push_offer_eligible_for_win(win_number: @win_number)
        maybe_milestone_climb_reward!(
          awarded: result.awarded,
          streak: result.streak,
          personal_best: result.personal_best_new
        )
      end
    end
    Journeys::SyncClimbFromToday.call(user: current_user)

    respond_to_today_complete!
  end

  def uncomplete
    todo = current_user.daily_todos.find(params[:id])
    @todo = todo
    @uncompleted = true

    Battles::UncompleteTodo.call(todo: todo, user: current_user) if todo.completed?
    Journeys::SyncClimbFromToday.call(user: current_user)

    respond_to_today_complete!
  end

  def destroy
    todo = current_user.daily_todos.find(params[:id])
    todo.destroy!
    Journeys::SyncClimbFromToday.call(user: current_user)
    redirect_to dashboard_path
  end

  # Today entry for checklist steps when the battle has no strategy_goal yet.
  def create_step
    todo = current_user.daily_todos.find(params[:id])
    title = params.require(:title).to_s.strip
    if title.blank?
      redirect_to dashboard_path, alert: t("dash.add_step.need_title"), status: :see_other
      return
    end

    day = nil
    ActiveRecord::Base.transaction do
      day = Strategy::EnsureDayForTodo.call(todo: todo)
      position = (day.practice_tasks.maximum(:position) || -1) + 1
      day.practice_tasks.create!(
        user: current_user,
        title: title,
        position: position
      )
    end

    Strategy::CascadeToDaily.call(user: current_user, life_area: day.life_area)
    redirect_to dashboard_path, status: :see_other
  rescue Strategy::EnsureDayForTodo::Error => e
    redirect_to dashboard_path, alert: e.message, status: :see_other
  rescue ActiveRecord::RecordInvalid => e
    redirect_to dashboard_path,
                alert: e.record.errors.full_messages.to_sentence.presence || t("strategy.rpg.objective_add_failed"),
                status: :see_other
  end

  private

  def assign_idempotent_today_win!
    @result = Battles::CompleteTodo::Result.new(
      streak: Climb::Streak.status(user: current_user),
      personal_best_new: false,
      awarded: 0
    )
    @win_number = current_user.daily_todos.where.not(completed_at: nil).count
    flash[:ap_gained] = 0
    flash[:battle_celebrate] = false
    flash[:win_number] = @win_number
    flash[:push_offer_eligible] = false
  end

  def respond_today_win_failure!(alert)
    respond_to do |format|
      format.turbo_stream { head :unprocessable_entity }
      format.html { redirect_to dashboard_path, alert: alert, status: :see_other }
    end
  end

  def respond_to_today_complete!
    respond_to do |format|
      format.turbo_stream do
        assign_today_complete_stream!
        discard_complete_flashes!
        render :complete, status: :ok
      end
      format.html do
        redirect_to dashboard_path, status: :see_other
      end
    end
  end

  def assign_today_complete_stream!
    @journey = current_user.primary_focused_journey
    assign_today_battle_surface!(reconcile: false)
    @battlefield_health = Today::BattlefieldHealth.call(
      open_count: @battle_open_count,
      total_count: @battle_total_count,
      habits: @habits,
      habits_on: habits_local_day
    )
    assign_battlefield_prompt!
    assign_end_of_day!
    @battlefield_day_ended = Today::BattlefieldDay.ended?(session)
    @climb_streak = Climb::Streak.status(user: current_user)
    @recap_share = helpers.end_of_day_share_text(@battlefield_health)

    if @uncompleted
      @stream_ap_gained = 0
      @stream_celebrate = false
      @stream_boss = false
      @stream_climb_reward = nil
      @stream_win_number = 0
      @stream_push_offer_eligible = false
      @stream_streak_moment = nil
      @stream_finale = nil
    else
      @stream_ap_gained = @result.awarded.to_i
      @stream_celebrate = true
      @stream_boss = flash[:climb_boss].present?
      @stream_climb_reward = flash[:climb_reward]
      @stream_win_number = @win_number.to_i
      @stream_push_offer_eligible = push_offer_eligible_for_win(win_number: @stream_win_number)
      goal_title = helpers.active_goal_title(strategy_goal: @strategy_goal, journey: @journey)
      @stream_streak_moment = Today::StreakMoment.present_for!(user: current_user)
      @stream_finale = Today::FinaleMoment.present_for!(
        user: current_user,
        health: @battlefield_health,
        goal_title: goal_title,
        camp: @goal_card_camp
      )
      @camp_done_card = camp_done_card_for(@todo)
      if @camp_done_card
        @first_tip = nil
      else
        assign_first_tip!(
          page: :today,
          open_battle_count: @battle_open_count.to_i,
          streak_moment: false,
          climb_reward: false,
          plan_route: @show_plan_route == true,
          all_clear: @battlefield_health.all_clear?
        )
      end
    end
  end

  def discard_complete_flashes!
    flash.discard(:ap_gained)
    flash.discard(:battle_celebrate)
    flash.discard(:climb_boss)
    flash.discard(:climb_reward)
    flash.discard(:win_number)
    flash.discard(:push_offer_eligible)
  end

  def todo_time_params
    params.require(:daily_todo).permit(:start_time, :end_time)
  end

  def camp_done_card_for(todo)
    camp = todo.visible_path_project
    return if camp.blank?

    camp = current_user.strategy_goals.find_by(id: camp.id)
    return if camp.blank? || camp.pages_mode? || camp.quantified?
    return unless helpers.mountain_trail_finish_camp_card?(camp, user: current_user)

    camp
  end

  def valid_quantity_amount?(raw)
    return false if raw.blank?

    BigDecimal(raw.to_s).positive?
  rescue ArgumentError
    false
  end

  def maybe_milestone_climb_reward!(awarded:, streak:, personal_best:)
    milestone = personal_best || streak.earned_freeze
    return unless milestone

    flash[:climb_boss] = true
    journey = current_user.primary_focused_journey
    goal = journey && Goals::Current.goal_for(user: current_user, journey: journey)
    flash[:climb_reward] = Climb::Reward.for_battle(
      user: current_user,
      awarded: awarded,
      goal: goal,
      streak_days: streak.days,
      personal_best: personal_best,
      earned_freeze: streak.earned_freeze,
      boss: true
    )
  end
end
