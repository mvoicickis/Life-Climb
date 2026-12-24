# frozen_string_literal: true

require "test_helper"

class BattleReopensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
    allow_extra_climbs!(@user)
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20
    )
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      horizon: "goal", title: "Trail summit"
    }
    @goal = @user.strategy_goals.for_kind("goal").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      parent_id: @goal.id, horizon: "plan", title: "Main path"
    }
    @plan = @user.strategy_goals.for_kind("plan").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      parent_id: @plan.id, horizon: "project", title: "Base camp",
      color_key: "teal", trail_x: 0.48, trail_y: 0.72
    }
    @project = @user.strategy_goals.for_kind("project").last
    @battle = @user.strategy_goals.create!(
      title: "Win then reopen", horizon: "day", parent: @project,
      life_area: @area, life_journey: @journey, scheduled_on: Date.current, position: 0
    )
    @battle.complete!
  end

  test "reopens a completed battle" do
    post battle_reopen_path(@battle)
    assert_response :redirect
    assert_nil @battle.reload.completed_at
  end

  test "reopening a battle as turbo stream refreshes camp sheet without redirecting" do
    post battle_reopen_path(@battle), as: :turbo_stream

    assert_response :ok
    assert_includes @response.media_type, "turbo-stream"
    assert_match "trail-battles-#{@project.id}", response.body
    assert_match "trail-battle-#{@battle.id}", response.body
    assert_no_match "is-won", response.body
    assert_match "is-open", response.body
    assert_nil @battle.reload.completed_at
  end

  test "undo of a battle that comes every day is only for today, older wins stay won" do
    @battle.reopen!
    @battle.update!(repeat: "daily")
    days = [ Date.current - 2, Date.current - 1, Date.current ]
    old_win, yesterday, today = days.map do |day|
      @user.daily_todos.create!(
        title: @battle.title, aspect_key: "career", scheduled_on: day,
        strategy_goal: @battle, completed_at: day.in_time_zone.change(hour: 12)
      )
    end

    post battle_reopen_path(@battle), as: :turbo_stream

    assert_response :ok
    assert_nil today.reload.completed_at
    assert yesterday.reload.completed?
    assert old_win.reload.completed?
  end

  test "reopen is refused when the camp is already finished" do
    todo = ensure_battle_won_on_today!
    @project.manually_complete!

    post battle_reopen_path(@battle), as: :turbo_stream

    assert_response :ok
    assert @battle.reload.completed?
    assert todo.reload.completed?
    assert @project.reload.completed?
  end

  test "finished camp won row and toast hide the reopen control" do
    todo = ensure_battle_won_on_today!
    @project.manually_complete!

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id, open_camp: @project.id)
    assert_response :success
    assert_select "#trail-battle-#{@battle.id}.is-won"
    assert_select "#trail-battle-#{@battle.id} form.lp-trail-battles__reopen-form", count: 0
    assert_select "#trail-battle-#{@battle.id} .lp-trail-battles__won-row-btn"

    @battle.reopen!
    todo.update!(completed_at: nil)
    post battle_win_path(@battle), params: { source: "camp_sheet" }, as: :turbo_stream
    assert_response :ok
    assert_select "#trail-camp-win-toast-#{@battle.id}"
    assert_select "#trail-camp-win-toast-#{@battle.id} .lp-trail-battles__win-toast-undo", count: 0
    assert_select "#trail-camp-win-toast-#{@battle.id} form.lp-trail-battles__reopen-form", count: 0
  end

  private

  def ensure_battle_won_on_today!
    @battle.reopen! if @battle.completed?
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: @battle.id)
    Battles::CompleteTodo.call(todo: todo, user: @user, session: {}) unless todo.completed?
    todo
  end
end
