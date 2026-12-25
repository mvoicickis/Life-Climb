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

  test "the window comes up on all four tabs, with the camp's name, and only until it was seen" do
    tabs = [ dashboard_path, mountain_path, life_points_path, settings_path ]
    tabs.each do |tab|
      get tab
      assert_response :success, tab
      assert_select "#camp-day-window dialog .lp-camp-day__camp", text: "Run my first 5K", count: 1
      assert_no_match(/translation[_ ]missing/i, css_select("#camp-day-window").to_s)
    end

    post strategy_goal_camp_day_path(@camp)
    tabs.each do |tab|
      get tab
      assert_select "#camp-day-window", count: 0
    end
  end

  test "the question waits in the camp until there is a new day" do
    post strategy_goal_camp_day_path(@camp)
    get mountain_path
    assert_select "#trail-battles-#{@camp.id} .lp-camp-day-card", text: /Did you finish this camp\?/, count: 1

    patch strategy_goal_camp_day_path(@camp), params: { aim_on: "2027-01-22" }
    get mountain_path
    assert_select "#trail-battles-#{@camp.id}", count: 1
    assert_select ".lp-camp-day-card", count: 0
  end

  test "yes, I made it: the camp is finished and Today shows the party once" do
    camp!("Read a book", Date.new(2027, 2, 1)) # another open camp, so this is not the top yet
    post strategy_goal_manual_completion_path(@camp, camp_day: 1)
    assert_response :no_content
    assert @camp.reload.manually_completed?

    get dashboard_path(camp_finished: @camp.id)
    assert_response :success
    assert_select "#today-camp-finished-host #today-camp-finished-moment", text: /Run my first 5K/, count: 1
    assert_select "#camp-day-window", count: 0
    assert_equal "1", response.headers["X-LP-No-Page-Cache"]

    get dashboard_path
    assert_select "#today-camp-finished-moment", count: 0

    travel_to 11.minutes.from_now
    get dashboard_path(camp_finished: @camp.id)
    assert_select "#today-camp-finished-moment", count: 0
  end

  test "the party counts a daily battle once for every day it was won, like Stats" do
    battle = @camp.children.create!(
      user: @user, life_area: @area, life_journey: @journey, horizon: "day", title: "Run",
      repeat: "daily", scheduled_on: Date.new(2027, 1, 9), position: 0
    )
    [ 7, 8 ].each do |day|
      @user.daily_todos.create!(
        title: "Run", aspect_key: "career", tag: "strategy", strategy_goal: battle, position: 0,
        scheduled_on: Date.new(2027, 1, day), completed_at: Time.utc(2027, 1, day, 9, 0, 0)
      )
    end

    post strategy_goal_manual_completion_path(@camp, camp_day: 1)
    get dashboard_path(camp_finished: @camp.id)
    assert_select "#today-camp-finished-moment[data-today-camp-finished-moment-battles-won-value='2']", count: 1
  end

  test "a party link for an open camp or another climber's camp shows nothing" do
    get dashboard_path(camp_finished: @camp.id)
    assert_select "#today-camp-finished-moment", count: 0

    @camp.update_columns(user_id: users(:two).id, completed_at: Time.current)
    get dashboard_path(camp_finished: @camp.id)
    assert_response :success
    assert_select "#today-camp-finished-moment", count: 0
  end

  private

  def mountain_path
    life_journey_path(@journey, goal_id: @plan.parent_id, plan_id: @plan.id)
  end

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
