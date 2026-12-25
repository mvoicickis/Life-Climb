# frozen_string_literal: true

require "test_helper"

# "Aim for a date": the climber's own day for a camp.
class StrategyGoalAimDateTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.find_zone!("Europe/Berlin").local(2026, 12, 25, 12, 0, 0)
    @user = users(:one)
    sign_in_as @user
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
      life_area_id: @area.id, life_journey_id: @journey.id, horizon: "goal", title: "Trail summit"
    }
    @goal = @user.strategy_goals.for_kind("goal").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: @goal.id, horizon: "plan", title: "Main path"
    }
    @plan = @user.strategy_goals.for_kind("plan").last
  end

  test "a new camp keeps the date the climber picked" do
    assert_equal Date.new(2027, 1, 8), plant(aim_on: "2027-01-08").aim_on
  end

  test "a new camp without a date has none, even though the goal has one" do
    camp = plant

    assert_equal @goal.due_on, camp.due_on
    assert_nil camp.aim_on
    assert_nil camp.days_to_aim
  end

  test "a camp may aim for a day after the goal's own date" do
    assert_equal Date.new(2029, 1, 1), plant(aim_on: "2029-01-01").aim_on
  end

  test "edit camp changes the date and takes it away" do
    camp = plant(aim_on: "2027-01-08")

    edit(camp, aim_on: "2027-01-25")
    assert_equal Date.new(2027, 1, 25), camp.reload.aim_on

    edit(camp, aim_on: "")
    assert_nil camp.reload.aim_on
  end

  test "saving a camp without touching the date keeps it" do
    camp = plant(aim_on: "2027-01-08")
    edit(camp, title: "New name")

    assert_equal "New name", camp.reload.title
    assert_equal Date.new(2027, 1, 8), camp.aim_on
  end

  test "a date that can't be read keeps the old one" do
    camp = plant(aim_on: "2027-01-08")
    edit(camp, aim_on: "soon")

    assert_response :success
    assert_equal Date.new(2027, 1, 8), camp.reload.aim_on
  end

  test "a battle can still be added after the day has passed" do
    camp = plant(aim_on: "2026-12-20")

    assert_difference -> { camp.children.for_kind("day").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id, life_journey_id: @journey.id, parent_id: camp.id,
        horizon: "day", title: "Run for 5 minutes"
      }, as: :turbo_stream
    end
  end

  private

  def plant(**extra)
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: @plan.id,
      horizon: "project", title: "Run my first 5K", **extra
    }, as: :turbo_stream
    @plan.children.for_kind("project").find_by!(title: "Run my first 5K")
  end

  def edit(camp, **changes)
    patch strategy_goal_path(camp), params: { camp_edit: "1", **changes }, as: :turbo_stream
  end
end
