# frozen_string_literal: true

require "test_helper"

class NewStart::SetGoalDateTest < ActiveSupport::TestCase
  test "writes due_on only on the start goal" do
    guest = planted_guest
    goal = guest.strategy_goals.for_kind("goal").first
    camp = guest.strategy_goals.for_kind("project").first
    battle = guest.strategy_goals.for_kind("day").first
    camp_due = camp.due_on
    battle_due = battle.due_on

    travel_to Date.new(2027, 1, 15) do
      NewStart::SetGoalDate.call(user: guest, choice: "three_months")
    end

    assert_equal Date.new(2027, 4, 15), goal.reload.due_on
    assert_equal camp_due.to_s, camp.reload.due_on.to_s
    assert_equal battle_due.to_s, battle.reload.due_on.to_s
    assert_equal "three_months", guest.reload.start_draft["date_choice"]
    assert_equal "Run a 10K", guest.start_draft["goal"]
  end

  test "none after three months restores one year" do
    guest = planted_guest
    goal = guest.strategy_goals.for_kind("goal").first

    travel_to Date.new(2027, 1, 15) do
      NewStart::SetGoalDate.call(user: guest, choice: "three_months")
      NewStart::SetGoalDate.call(user: guest, choice: "none")
    end

    assert_equal Date.new(2028, 1, 15), goal.reload.due_on
    assert_equal "none", guest.reload.start_draft["date_choice"]
  end

  test "a bad day raises and saves nothing" do
    guest = planted_guest
    goal = guest.strategy_goals.for_kind("goal").first
    before = goal.due_on

    travel_to Date.new(2027, 1, 15) do
      assert_raises(NewStart::SetGoalDate::Invalid) do
        NewStart::SetGoalDate.call(user: guest, choice: "day", day: "2027-01-15")
      end
    end

    assert_equal before, goal.reload.due_on
    assert_nil guest.reload.start_draft["date_choice"]
  end

  test "another user goal is not written" do
    guest = planted_guest
    other = planted_guest(goal: "Learn piano", win: "Pick one song to learn")
    other_goal = other.strategy_goals.for_kind("goal").first
    other_due = other_goal.due_on

    NewStart::SetGoalDate.call(user: guest, choice: "year")

    assert_equal other_due, other_goal.reload.due_on
    assert_nil other.reload.start_draft["date_choice"]
  end

  private

  def planted_guest(goal: "Run a 10K", win: "Put your shoes by the door")
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    guest.update!(start_draft: { "goal" => goal, "goal_ready" => true })
    NewStart::PlantFirstWin.call(user: guest, goal_words: goal, win_words: win)
    guest
  end
end
