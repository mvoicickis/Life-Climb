# frozen_string_literal: true

require "test_helper"

class StrategyGoalQuantityTest < ActiveSupport::TestCase
  include ClimbTestHelper

  setup do
    @user = users(:one)
    @area = life_areas(:one_self)
    allow_extra_climbs!(@user)
    @goal = @user.strategy_goals.create!(life_area: @area, horizon: "goal", title: "G", position: 0)
    @plan = @user.strategy_goals.create!(
      life_area: @area, parent: @goal, horizon: "plan", title: "P", position: 0
    )
    @checkpoint = @user.strategy_goals.create!(
      life_area: @area, parent: @plan, horizon: "project", title: "Camp", position: 0
    )
  end

  test "path-level project accepts target_amount and unit" do
    @checkpoint.update!(target_amount: 700, unit: "pages")

    assert @checkpoint.quantified?
    assert_equal BigDecimal("700"), @checkpoint.target_amount
    assert_equal "pages", @checkpoint.unit
    assert_equal BigDecimal("0"), @checkpoint.current_amount
  end

  test "target_amount must be positive when present" do
    @checkpoint.target_amount = 0
    @checkpoint.unit = "pages"
    assert_not @checkpoint.valid?
  end

  test "path-level camp can track a number without a target or unit" do
    @checkpoint.update!(quantity_kind: "up", unit: nil, target_amount: nil)

    assert @checkpoint.quantified?
    assert_equal "up", @checkpoint.quantity_kind
    assert @checkpoint.target_amount.blank?
  end

  test "days can log a number with an optional unit" do
    day = @user.strategy_goals.create!(
      life_area: @area, parent: @checkpoint, horizon: "day",
      title: "Read", scheduled_on: Date.current, position: 0,
      quantity_kind: "up", unit: "pages"
    )

    assert day.quantified?
    assert_equal "pages", day.unit
    assert_equal day, day.quantified_path_project
  end

  test "a battle keeps its goal in total or each day" do
    read = build_battle(quantity_kind: "up", unit: "pages", target_amount: 300, quantity_goal: "total")
    read.save!
    assert_equal "total", read.reload.quantity_goal

    sleep = build_battle(quantity_kind: "up", unit: "hours", target_amount: 8, quantity_goal: "day")
    sleep.save!
    assert_equal "day", sleep.reload.quantity_goal
  end

  test "a battle without a number to reach has no goal" do
    battle = build_battle(quantity_kind: "up", unit: "pages", quantity_goal: "total")
    battle.save!
    assert_nil battle.quantity_goal
  end

  test "an unknown goal is dropped and a camp never has one" do
    battle = build_battle(quantity_kind: "up", unit: "pages", target_amount: 10, quantity_goal: "banana")
    battle.save!
    assert_nil battle.quantity_goal

    @checkpoint.update!(quantity_kind: "up", unit: "pages", target_amount: 10, quantity_goal: "total")
    assert_nil @checkpoint.reload.quantity_goal
  end

  test "a battle between two numbers is always for each day" do
    battle = build_battle(quantity_kind: "range", unit: "hours", range_min: 7, range_max: 9, target_amount: 9)
    battle.save!

    assert battle.quantified?
    assert_equal "day", battle.quantity_goal
  end

  test "a battle between two numbers needs both, in the right order" do
    assert_not build_battle(quantity_kind: "range", unit: "hours", range_min: 7).valid?
    assert_not build_battle(quantity_kind: "range", unit: "hours", range_max: 9).valid?
    assert_not build_battle(quantity_kind: "range", unit: "hours", range_min: 9, range_max: 7).valid?
  end

  test "days still reject a zero target" do
    day = @user.strategy_goals.create!(
      life_area: @area, parent: @checkpoint, horizon: "day",
      title: "Battle", scheduled_on: Date.current, position: 0
    )
    day.quantity_kind = "up"
    day.target_amount = 0
    day.unit = "pages"

    assert_not day.valid?
    assert day.errors[:target_amount].any?
  end

  test "non-project horizons reject target_amount" do
    @plan.target_amount = 10
    @plan.unit = "€"
    assert_not @plan.valid?
  end

  test "nested project under a quantified path camp is rejected" do
    @user.strategy_goals.create!(
      life_area: @area, parent: @checkpoint, horizon: "day",
      title: "Battle", scheduled_on: Date.current, position: 0
    )

    too_late = @user.strategy_goals.build(
      life_area: @area, parent: @checkpoint, horizon: "project", title: "Too late", position: 1
    )
    assert_not too_late.valid?
    assert too_late.errors[:parent_id].any?

    @checkpoint.update!(target_amount: 50, unit: "emails")
    assert @checkpoint.reload.quantified?
    assert @checkpoint.leaf_checkpoint?
  end

  test "quantified_path_project walks from day to path-level target" do
    @checkpoint.update!(target_amount: 200, unit: "emails")
    leaf = practice_leaf_for!(@checkpoint)
    day = @user.strategy_goals.create!(
      life_area: @area, parent: leaf, horizon: "day", title: "Send",
      scheduled_on: Date.current, position: 0
    )

    assert_equal @checkpoint, day.quantified_path_project
    assert_equal @checkpoint, leaf.quantified_path_project
  end

  test "non-quantified project percent stays binary" do
    assert_equal 0, Strategy::Progress.percent(@checkpoint)
    @checkpoint.complete!
    assert_equal 100, Strategy::Progress.percent(@checkpoint.reload)
  end

  test "creating any StrategyGoal with nil quantity fields does not raise" do
    assert_nothing_raised do
      goal = @user.strategy_goals.create!(life_area: @area, horizon: "goal", title: "Plain goal", position: 1)
      plan = @user.strategy_goals.create!(
        life_area: @area, parent: goal, horizon: "plan", title: "Plain plan", position: 0
      )
      project = @user.strategy_goals.create!(
        life_area: @area, parent: plan, horizon: "project", title: "Plain project", position: 0
      )
      leaf = practice_leaf_for!(project)
      day = @user.strategy_goals.create!(
        life_area: @area, parent: leaf, horizon: "day", title: "Plain day",
        scheduled_on: Date.current, position: 0
      )

      assert_nil goal.target_amount
      assert_nil goal.unit
      assert_equal BigDecimal("0"), goal.current_amount
      assert_nil plan.unit
      assert_nil project.unit
      assert_nil day.unit
      assert_nil day.quantity_goal
    end
  end

  private

  def build_battle(**attrs)
    @user.strategy_goals.build(
      life_area: @area, parent: @checkpoint, horizon: "day",
      title: "Count me", scheduled_on: Date.current, position: 0, repeat: "daily", **attrs
    )
  end
end
