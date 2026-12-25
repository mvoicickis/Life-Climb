# frozen_string_literal: true

require "test_helper"

# A win is sacred: deleting never lowers "battles won".
class StrategyGoalKeepsWinsTest < ActiveSupport::TestCase
  include ClimbTestHelper

  setup do
    travel_to Time.utc(2026, 8, 6, 12, 0, 0)
    @user = users(:one)
    @user.daily_todos.delete_all
    @journey = seed_climb!(@user, today_mission: "Ship auth")
    @goal = @user.strategy_goals.for_kind("goal").roots.find_by!(life_journey_id: @journey.id)
    @plan = @goal.children.for_kind("plan").not_holding.ordered.first
    @camp = @plan.children.for_kind("project").not_holding.ordered.first
  end

  test "deleting a daily battle keeps the wins of every day" do
    battle = daily_battle_won_on(Date.new(2026, 8, 5), Date.new(2026, 8, 6))

    assert_no_difference([ -> { battles_won }, -> { wins_on_mountain } ]) { battle.destroy! }
    assert_equal 1, wins_on(Date.new(2026, 8, 5))
    assert_equal 1, Battles::WinsByJourneyAndDay.call(user: @user)[@journey.id][Date.new(2026, 8, 5)]
  end

  test "deleting a won battle keeps its win on the day it was won" do
    battle = add_battle("Buy shoes", scheduled_on: Date.new(2026, 8, 3))
    battle.update!(completed_at: Time.utc(2026, 8, 5, 9))

    assert_no_difference([ -> { battles_won }, -> { wins_on_mountain } ]) { battle.destroy! }
    assert_equal 1, wins_on(Date.new(2026, 8, 5))
  end

  test "a won battle with a todo counts once after it is deleted" do
    battle = add_battle("Call mum")
    battle.update!(completed_at: Time.current)
    add_won_todo(battle, Date.current)

    assert_no_difference(-> { battles_won }) { battle.destroy! }
  end

  test "deleting a goal keeps the wins of all its battles" do
    daily_battle_won_on(Date.new(2026, 8, 5))
    add_battle("Buy shoes").update!(completed_at: Time.current)

    assert_operator battles_won, :>=, 2
    assert_no_difference(-> { battles_won }) do
      StrategyGoal.with_holding_destroy { @goal.destroy! }
    end
  end

  test "an open battle leaves no win behind" do
    battle = add_battle("Not yet")

    assert_no_difference(-> { battles_won }) { battle.destroy! }
    assert_equal 0, @user.daily_todos.where.not(kept_goal_id: nil).count
  end

  private

  def battles_won
    Stats::BattleWins.call(user: @user.reload).counts_by_date(from: Date.new(2026, 1, 1), to: Date.new(2026, 8, 31)).values.sum
  end

  def wins_on(date)
    Battles::WinsOnLocalDate.count_for_date(user: @user, date: date, time_zone: "UTC")
  end

  def wins_on_mountain
    @user.update!(created_at: Time.utc(2026, 1, 1))
    Battles::WinsByJourney.call(user: @user)[@journey.id]
  end

  def add_battle(title, scheduled_on: Date.current, repeat: "none")
    @camp.children.create!(
      user: @user, life_area: @journey.life_area, life_journey: @journey,
      horizon: "day", title: title, scheduled_on: scheduled_on, position: 5, repeat: repeat
    )
  end

  def daily_battle_won_on(*dates)
    battle = add_battle("Read", repeat: "daily")
    dates.each { |date| add_won_todo(battle, date) }
    battle
  end

  def add_won_todo(battle, date)
    @user.daily_todos.create!(
      strategy_goal: battle, title: battle.title, aspect_key: battle.aspect_key,
      tag: "strategy", scheduled_on: date, completed_at: date.in_time_zone("UTC") + 10.hours
    )
  end
end
