# frozen_string_literal: true

require "test_helper"

class NewStart::WinFirstBattleTest < ActiveSupport::TestCase
  test "wins the first battle once" do
    guest = planted_guest
    points = guest.total_points

    NewStart::WinFirstBattle.call(user: guest)

    guest.reload
    assert guest.strategy_goals.for_kind("day").first.completed?
    assert guest.daily_todos.first.completed?
    assert_equal points + GameRules::BATTLE_TODO_LP, guest.total_points

    NewStart::WinFirstBattle.call(user: guest)

    guest.reload
    assert_equal points + GameRules::BATTLE_TODO_LP, guest.total_points
    assert_equal 1, guest.daily_todos.where.not(completed_at: nil).count
  end

  test "a battle planted yesterday is won on today" do
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    guest.create_notification_preference!(time_zone: "Pacific/Auckland")

    travel_to Time.utc(2027, 1, 1, 10, 0, 0) do
      NewStart.in_user_zone(guest) do
        NewStart::PlantFirstWin.call(user: guest, goal_words: "Learn piano", win_words: "Pick one song to learn")
      end
    end
    assert_equal Date.new(2027, 1, 1), guest.daily_todos.first.scheduled_on

    travel_to Time.utc(2027, 1, 2, 10, 0, 0) do
      NewStart.in_user_zone(guest) do
        NewStart::WinFirstBattle.call(user: guest)
      end
    end

    todo = guest.daily_todos.where.not(completed_at: nil).first
    assert_equal Date.new(2027, 1, 2), todo.scheduled_on
    assert guest.strategy_goals.for_kind("day").first.reload.completed?
  end

  test "a missing battle raises and saves nothing" do
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!

    assert_raises(NewStart::WinFirstBattle::Error) do
      NewStart::WinFirstBattle.call(user: guest)
    end
    assert_equal 0, guest.daily_todos.count
  end

  private

  def planted_guest
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    guest.update!(start_draft: { "goal" => "Run a 10K", "goal_ready" => true })
    NewStart::PlantFirstWin.call(user: guest, goal_words: "Run a 10K", win_words: "Put your shoes by the door")
    guest
  end
end
