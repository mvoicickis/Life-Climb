# frozen_string_literal: true

require "test_helper"

class StrategyQuantityLogsControllerTest < ActionDispatch::IntegrationTest
  include ClimbTestHelper

  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, area_key: "career", title: "Ship LifePoints", today_mission: "Write tests")
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    @goal = @user.strategy_goals.for_area(@area.id).for_kind("goal").roots.first
    @plan = @goal.children.find(&:plan?)
    @project = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Read pages", position: 0,
      target_amount: 100, unit: "pages", current_amount: 0
    )
    @battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Read 10 pages", position: 0,
      scheduled_on: Date.current
    )
  end

  test "logs quantity and wins the mountain battle" do
    assert_difference -> { StrategyQuantityLog.count }, 1 do
      post strategy_quantity_logs_path, params: {
        project_id: @project.id,
        battle_id: @battle.id,
        amount: "10",
        life_journey_id: @journey.id
      }
    end

    assert_redirected_to life_journey_path(
      @journey, goal_id: @goal.id, plan_id: @plan.id, focus_id: @project.id
    )
    @project.reload
    @battle.reload
    assert_equal BigDecimal("10"), @project.current_amount
    assert @battle.completed?
  end

  test "logs a number on a daily battle without finishing the template" do
    @battle.update!(repeat: "daily", quantity_kind: "up", unit: "pages")
    Strategy::CascadeToDaily.call(user: @user, life_area: @area, from: Date.current, to: Date.current + 1.day)

    post strategy_quantity_logs_path, params: {
      project_id: @battle.id,
      battle_id: @battle.id,
      amount: "12",
      life_journey_id: @journey.id
    }

    @battle.reload
    assert_equal BigDecimal("12"), @battle.current_amount
    assert @battle.repeat_daily?
    assert_nil @battle.completed_at
    assert_equal Date.current + 1.day, @battle.scheduled_on
    assert_equal 1, @battle.strategy_quantity_logs.count
  end

  test "logging a number as turbo stream stays on mountain" do
    post strategy_quantity_logs_path, params: {
      project_id: @project.id,
      battle_id: @battle.id,
      amount: "10",
      life_journey_id: @journey.id
    }, as: :turbo_stream

    assert_response :ok
    assert_includes @response.media_type, "turbo-stream"
    assert_match "trail-battles-#{@project.id}", response.body
    assert_match "trail-battles-won-strip-#{@project.id}", response.body
    assert @battle.reload.completed?
  end

  test "a counted win shows the won bar, undo and the party, like every other win" do
    count_every_day!
    other = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Buy a book", position: 1, scheduled_on: Date.current
    )

    log_number!(20)

    assert_response :ok
    assert_select "turbo-stream[action=remove][target=?]", "trail-battle-#{@battle.id}"
    assert_match "trail-battles-won-strip-#{@project.id}", response.body
    assert_match "trail-camp-win-toast-#{@battle.id}", response.body
    assert_match "battle-day-stream-bridge", response.body
    assert_no_match(/translation[_ ]missing/i, response.body)
    assert_nil other.reload.completed_at

    get life_journey_path(@journey)
    assert_nil flash[:battle_celebrate], "the next page must not celebrate the same win again"
  end

  test "sending the same win twice adds the number once" do
    count_every_day!
    2.times { log_number!(20) }

    assert_equal BigDecimal("20"), @battle.reload.current_amount
    assert_equal 1, @battle.strategy_quantity_logs.count
  end

  test "undo on the Mountain takes today's number back, and winning again counts it once" do
    count_every_day!
    log_number!(20)
    todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: @battle.id)
    assert todo.completed?

    post battle_reopen_path(@battle), as: :turbo_stream

    assert_response :ok
    assert_match %(target="trail-battles-done-slot-#{@project.id}"), response.body
    assert_no_match "trail-battles-won-strip-#{@project.id}", response.body
    assert_nil todo.reload.completed_at
    assert_equal BigDecimal("0"), @battle.reload.current_amount

    log_number!(15)
    assert_equal BigDecimal("15"), @battle.reload.current_amount
    assert_equal [ BigDecimal("15") ], @battle.strategy_quantity_logs.pluck(:amount)
  end

  test "undo also takes back a number from before numbers were tied to Today" do
    count_every_day!
    log_number!(20)
    @battle.strategy_quantity_logs.update_all(daily_todo_id: nil)

    post battle_reopen_path(@battle), as: :turbo_stream

    assert_equal BigDecimal("0"), @battle.reload.current_amount
    assert_equal 0, @battle.strategy_quantity_logs.count
  end

  private

  def count_every_day!
    @project.update!(target_amount: nil, unit: nil)
    @battle.update!(repeat: "daily", quantity_kind: "up", unit: "pages", target_amount: 300, quantity_goal: "total")
  end

  def log_number!(amount)
    post strategy_quantity_logs_path, params: {
      project_id: @battle.id, battle_id: @battle.id, amount: amount.to_s, life_journey_id: @journey.id
    }, as: :turbo_stream
  end

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password12345" }
  end
end
