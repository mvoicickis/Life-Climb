# frozen_string_literal: true

require "test_helper"

class StrategyQuantityLogTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @area = life_areas(:one_self)
    @goal = @user.strategy_goals.create!(life_area: @area, horizon: "goal", title: "G", position: 0)
    @plan = @user.strategy_goals.create!(
      life_area: @area, parent: @goal, horizon: "plan", title: "P", position: 0
    )
    @camp = @user.strategy_goals.create!(
      life_area: @area, parent: @plan, horizon: "project", title: "Read a book",
      position: 0, quantity_kind: "up", target_amount: 300, unit: "pages"
    )
  end

  test "deleting a camp keeps its numbers and what they were about" do
    log = Strategy::Quantity::Log.call(project: @camp, amount: 20, user: @user)

    @camp.destroy!

    log.reload
    assert_nil log.strategy_goal_id
    assert_equal BigDecimal("20"), log.amount
    assert_equal "pages", log.unit
    assert_equal @camp.id, log.goal_snapshot["id"]
    assert_equal "Read a book", log.goal_snapshot["title"]
    assert_equal "up", log.goal_snapshot["quantity_kind"]
  end

  test "deleting the whole goal keeps the numbers too" do
    log = Strategy::Quantity::Log.call(project: @camp, amount: 20, user: @user)

    StrategyGoal.with_holding_destroy { @goal.destroy! }

    assert_equal "Read a book", log.reload.goal_snapshot["title"]
  end

  test "a camp that counts just a number, without a word, saves too" do
    @camp.update!(unit: nil)

    log = Strategy::Quantity::Log.call(project: @camp, amount: 5, user: @user)

    assert_equal "", log.unit
    assert_equal BigDecimal("5"), @camp.reload.current_amount
  end

  test "a new number always needs a camp or battle" do
    log = @user.strategy_quantity_logs.new(amount: 5, unit: "pages", logged_on: Date.current)

    assert_not log.valid?
    assert log.errors.key?(:strategy_goal)
  end
end
