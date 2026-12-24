# frozen_string_literal: true

# Win one Strategy battle from the Mountain world map, then return to the climb.
class BattleWinsController < ApplicationController
  include MountainSheetRefresh
  include PushOfferEndpoint
  include CampSheetWin

  def create
    battle = current_user.strategy_goals.battles.find(params[:id])
    journey = battle.life_journey || current_user.primary_focused_journey

    if battle.quantified_path_project.present?
      redirect_to mountain_return_path(journey, battle),
                  alert: t("strategy.rpg.trail.log_needed"),
                  status: :see_other and return
    end

    @first_win_celebration = !current_user.battle_won_once?

    begin
      result = Battles::WinFromMountain.call(battle: battle, user: current_user, session: session)
    rescue ActiveRecord::RecordInvalid => e
      Rails.logger.error(
        "[BattleWinsController#create] #{e.class}: #{e.message} " \
        "(record=#{e.record.class.name}##{e.record&.id})"
      )
      alert = e.record.errors.full_messages.to_sentence.presence || t("dash.timeline.time_save_failed")
      respond_to do |format|
        format.turbo_stream { head :unprocessable_entity }
        format.html do
          redirect_to mountain_return_path(journey, battle), alert: alert, status: :see_other
        end
      end
      return
    end

    result.flash.each { |key, value| flash[key] = value }
    FirstCampWinNudge.clear_after_battle_win!(user: current_user, battle: result.battle)

    quiet_win = params[:source] == "camp_sheet"
    if result.flash[:battle_celebrate]
      @win_number = current_user.daily_todos.where.not(completed_at: nil).count
      eligible = push_offer_eligible_for_win(win_number: @win_number)
      @stream_push_offer_eligible = eligible && !quiet_win
      flash[:win_number] = @win_number
      flash[:push_offer_eligible] = @stream_push_offer_eligible
    else
      @win_number = 0
      @stream_push_offer_eligible = false
    end

    respond_to_quick_win(journey, result.battle, awarded: result.awarded, quiet_win: quiet_win)
  rescue ActiveRecord::RecordNotFound
    redirect_to dashboard_path, alert: t("dash.battle_angles.invalid"), status: :see_other
  end

  private

  def respond_to_quick_win(journey, battle, awarded:, quiet_win: false)
    if quiet_win
      assign_camp_sheet_win!(
        battle,
        journey: journey, awarded: awarded, win_number: @win_number.to_i, first_win: @first_win_celebration
      )
    else
      assign_mountain_sheet_for!(battle)
      @journey = journey || @journey
      @awarded = awarded
      @battle = battle.reload
    end
    respond_to do |format|
      format.turbo_stream do
        discard_win_flash!
        render :create, status: :ok
      end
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
