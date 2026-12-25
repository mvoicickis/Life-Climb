# frozen_string_literal: true

require "test_helper"

class StrategyGoalAimDateDaysTest < ActiveSupport::TestCase
  include ClimbTestHelper

  setup do
    @user = users(:one)
    allow_extra_climbs!(@user)
    area = life_areas(:one_self)
    goal = @user.strategy_goals.create!(life_area: area, horizon: "goal", title: "G", position: 0)
    plan = @user.strategy_goals.create!(life_area: area, parent: goal, horizon: "plan", title: "P", position: 0)
    @camp = @user.strategy_goals.create!(
      life_area: area, parent: plan, horizon: "project", title: "Camp", position: 0, aim_on: Date.new(2027, 1, 8)
    )
  end

  test "the days are counted on the climber's own clock" do
    travel_to Time.utc(2026, 12, 26, 2, 0, 0) do
      assert_equal 14, days_in("America/Guatemala"), "still 25 December there"
      assert_equal 13, days_in("Europe/Berlin"), "already 26 December there"
    end
  end

  test "zero on the day itself, below zero after it" do
    travel_to(Time.utc(2027, 1, 8, 12, 0, 0)) { assert_equal 0, days_in("Europe/Berlin") }
    travel_to(Time.utc(2027, 1, 10, 12, 0, 0)) { assert_equal(-2, days_in("Europe/Berlin")) }
  end

  test "a finished camp has no days to go" do
    @camp.update_columns(completed_at: Time.current)

    assert_nil @camp.reload.days_to_aim
  end

  private

  def days_in(zone)
    preference = @user.notification_preference || @user.build_notification_preference
    preference.update!(time_zone: zone)
    StrategyGoal.find(@camp.id).days_to_aim
  end
end
