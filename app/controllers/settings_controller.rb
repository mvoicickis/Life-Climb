class SettingsController < ApplicationController
  include FirstTips::Assign

  def show
    @account_delete_open = params[:delete_account].present?
    @account_delete_sheet_error = session.delete(:account_delete_sheet_error)
    @home_habits = current_user.home_board_habits
    @all_habits = current_user.habits.active.ordered
    @commitment_journey = current_user.primary_focused_journey
    @strategy_goal =
      if @commitment_journey
        Goals::Current.goal_for(user: current_user, journey: @commitment_journey)
      end
    @climb_partner = ClimbTogether::PartnerFor.call(user: current_user)
    @climb_invite = ClimbTogether::Invite.call(user: current_user) unless @climb_partner
    load_you_profile_stats!
    assign_first_tip_for_you!
  end

  def edit_name
  end

  def edit_today_count
  end

  def update
    if current_user.update(settings_params)
      current_user.mark_companion_pick_done! if updating?(:character) && current_user.character_chosen?
      if updating?(:sound_enabled) && request.format.json?
        render json: { ok: true, sound_enabled: current_user.sound_enabled? }
      elsif updating?(:vibration_enabled) && request.format.json?
        render json: { ok: true, vibration_enabled: current_user.vibration_enabled? }
      else
        redirect_to settings_path(highlight: highlight_key), notice: update_notice
      end
    else
      render update_error_template, status: :unprocessable_entity
    end
  end

  def update_commitment
    journey = current_user.primary_focused_journey
    unless journey
      redirect_to settings_path, alert: t("settings.commitment.need_journey") and return
    end

    preset = params[:commitment_key].to_s
    begin
      if Today::Commitment::PRESETS.key?(preset)
        Today::Commitment.apply_preset!(journey, preset)
      else
        Today::Commitment.apply_custom!(
          journey,
          name: params[:commitment_name],
          habit_count: params[:commitment_habit_count],
          battle_count: params[:commitment_battle_count]
        )
      end
    rescue Today::Commitment::IneligibleError => e
      redirect_to settings_path(highlight: "commitment"),
                  alert: Today::Commitment.gap_alert(e.eligibility) and return
    end

    redirect_to commitment_redirect_path, notice: t("settings.commitment.updated")
  end

  def reorder
    ids = Array(params[:habit_ids]).map(&:to_i)
    habits = current_user.habits.where(id: ids).index_by(&:id)

    ActiveRecord::Base.transaction do
      ids.each_with_index do |id, index|
        habit = habits[id]
        next unless habit

        habit.update!(position: index + 1)
      end
    end

    head :ok
  end

  def update_habit
    habit = current_user.habits.find(params[:id])
    habit.update!(show_on_home: ActiveModel::Type::Boolean.new.cast(params[:show_on_home]))
    redirect_to settings_path, notice: "Today list updated."
  end

  private

  def settings_params
    params.require(:user).permit(:home_stat_count, :character, :name, :sound_enabled, :vibration_enabled)
  end

  def update_notice
    if updating?(:name)
      t("settings.name_updated")
    elsif updating?(:character)
      t("settings.character_updated")
    elsif updating?(:home_stat_count)
      t("settings.today_count_updated")
    elsif updating?(:sound_enabled)
      t("settings.sound_updated")
    else
      "Today board updated."
    end
  end

  def highlight_key
    if updating?(:name)
      "name"
    elsif updating?(:character)
      "character"
    elsif updating?(:home_stat_count)
      "today_count"
    elsif updating?(:sound_enabled)
      "sound"
    end
  end

  def update_error_template
    if updating?(:name)
      :edit_name
    elsif updating?(:home_stat_count)
      :edit_today_count
    else
      @home_habits = current_user.home_board_habits
      @all_habits = current_user.habits.active.ordered
      @commitment_journey = current_user.primary_focused_journey
      @climb_partner = ClimbTogether::PartnerFor.call(user: current_user)
      @climb_invite = ClimbTogether::Invite.call(user: current_user) unless @climb_partner
      load_you_profile_stats!
      :show
    end
  end

  def updating?(attribute)
    params.fetch(:user, {}).key?(attribute)
  end

  def commitment_redirect_path
    case params[:return_to].to_s
    when "today" then dashboard_path
    else settings_path(highlight: "commitment")
    end
  end

  def load_you_profile_stats!
    wins = Stats::BattleWins.call(user: current_user)
    @you_battles_won = wins.all_time_total
    @you_days_won = wins.days_won_total
    @you_camps_finished = Stats::FinishedPathCamps.total_count(user: current_user)

    zone = Battles::WinsOnLocalDate.time_zone_for(current_user)
    @climbing_since_on = current_user.created_at.in_time_zone(zone).to_date
  end
end
