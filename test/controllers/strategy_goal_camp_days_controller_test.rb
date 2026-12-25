# frozen_string_literal: true

require "test_helper"

# "Your day is here!": which camp is asked about, once per date, and "Give me more time".
class StrategyGoalCampDaysControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2027, 1, 8, 12, 0, 0)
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
    goal = @user.strategy_goals.for_kind("goal").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: goal.id, horizon: "plan", title: "Main path"
    }
    @plan = @user.strategy_goals.for_kind("plan").last
    @camp = camp!("Run my first 5K", Date.new(2027, 1, 8))
    clock!("Europe/Berlin")
  end

  test "asks on the day itself and after it, never before, and never without a date" do
    assert_equal @camp, asked_camp

    @camp.update!(aim_on: Date.new(2027, 1, 5))
    assert_equal @camp, asked_camp, "the app was closed on the day"

    @camp.update!(aim_on: Date.new(2027, 1, 9))
    assert_nil asked_camp

    @camp.update!(aim_on: nil)
    assert_nil asked_camp
  end

  test "the day starts on the climber's own clock" do
    travel_to Time.utc(2027, 1, 8, 2, 0, 0)
    assert_equal @camp, asked_camp

    clock!("America/Guatemala")
    assert_nil asked_camp, "still 7 January there"
  end

  test "a finished camp and an archived goal are never asked about" do
    @camp.update_columns(completed_at: Time.current)
    assert_nil asked_camp

    @camp.update_columns(completed_at: nil)
    @journey.update_columns(status: "archived")
    assert_nil asked_camp
  end

  test "two camps: the older day first, one at a time" do
    older = camp!("Read a book", Date.new(2027, 1, 6))
    assert_equal older, asked_camp

    post strategy_goal_camp_day_path(older)
    assert_equal @camp, asked_camp
  end

  test "asked once, and again only for a new date" do
    post strategy_goal_camp_day_path(@camp)
    assert_response :no_content
    assert_nil asked_camp

    @camp.reload.update!(aim_on: Date.new(2027, 1, 15))
    travel_to Time.utc(2027, 1, 15, 12, 0, 0)
    assert_equal @camp, asked_camp
  end

  test "more time sets a later day" do
    patch strategy_goal_camp_day_path(@camp), params: { aim_on: "2027-01-22" }

    assert_response :no_content
    assert_equal Date.new(2027, 1, 22), @camp.reload.aim_on
    assert_nil asked_camp
  end

  test "more time refuses today, an old day and a day that can't be read" do
    [ "2027-01-08", "2027-01-01", "soon", "" ].each do |day|
      patch strategy_goal_camp_day_path(@camp), params: { aim_on: day }

      assert_response :unprocessable_entity, day
      assert_equal Date.new(2027, 1, 8), @camp.reload.aim_on
    end
  end

  test "another climber's camp can't be touched" do
    @camp.update_columns(user_id: users(:two).id)
    patch strategy_goal_camp_day_path(@camp), params: { aim_on: "2027-01-22" }

    assert_response :not_found
    assert_equal Date.new(2027, 1, 8), @camp.reload.aim_on
  end

  private

  def asked_camp
    Strategy::CampDay.for(User.find(@user.id))
  end

  def camp!(title, day)
    @user.strategy_goals.create!(
      title: title, horizon: "project", parent: @plan, life_area: @area, life_journey: @journey,
      position: 50, aim_on: day
    )
  end

  def clock!(zone)
    preference = @user.notification_preference || @user.build_notification_preference
    preference.update!(time_zone: zone)
  end
end
