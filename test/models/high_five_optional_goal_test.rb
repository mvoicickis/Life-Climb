# frozen_string_literal: true

require "test_helper"

class HighFiveOptionalGoalTest < ActiveSupport::TestCase
  include ClimbTestHelper

  setup do
    @user = users(:one)
    @partner = users(:two)
    HighFive.delete_all
    allow_extra_climbs!(@user)
  end

  test "a cheer with no battle can be saved and marked seen" do
    cheer = HighFive.create!(from_user: @partner, to_user: @user, strategy_goal: nil, daily_todo: nil)
    assert_nil cheer.strategy_goal
    assert_nil cheer.daily_todo

    cheer.mark_seen!
    assert cheer.reload.seen_at.present?

    error = assert_raises(ActiveRecord::RecordInvalid) do
      HighFive.create!(from_user: @partner, to_user: @user, strategy_goal: nil, daily_todo: nil)
    end
    assert_match(/already/i, error.message)
  end

  test "deleting a battle or its todo clears the cheer link instead of raising" do
    seed_climb!(@user, today_mission: "Linked fight")
    battle = @user.strategy_goals.find_by!(horizon: "day", title: "Linked fight")
    todo = @user.daily_todos.find_by!(strategy_goal_id: battle.id)
    cheer = HighFive.create!(
      from_user: @partner,
      to_user: @user,
      strategy_goal: battle,
      daily_todo: todo
    )

    todo.destroy!
    assert_nil cheer.reload.daily_todo_id
    assert_equal battle.id, cheer.strategy_goal_id

    battle.destroy!
    assert HighFive.exists?(cheer.id)
    assert_nil cheer.reload.strategy_goal_id
    assert_nil cheer.daily_todo_id
  end

  test "developer restart nullifies battle cheers and leaves a no-battle cheer" do
    seed_climb!(@user, today_mission: "Reset fight")
    battle = @user.strategy_goals.find_by!(horizon: "day", title: "Reset fight")
    todo = @user.daily_todos.find_by!(strategy_goal_id: battle.id)
    linked = HighFive.create!(
      from_user: @partner,
      to_user: @user,
      strategy_goal: battle,
      daily_todo: todo
    )
    bare = HighFive.create!(from_user: @user, to_user: @partner, strategy_goal: nil, daily_todo: nil)

    Developer::RestartNewPlayerExperience.call(user: @user)

    assert_nil linked.reload.strategy_goal_id
    assert_nil linked.daily_todo_id
    assert_nil bare.reload.strategy_goal_id
    assert_nil bare.daily_todo_id
    assert User.exists?(@user.id)
  end

  test "account delete removes cheers with and without a battle" do
    target = User.create!(
      name: "Cheer Delete",
      email_address: "cheer-delete-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345"
    )
    area = target.life_areas.create!(key: "career", number: 3)
    goal = target.strategy_goals.create!(
      life_area: area,
      horizon: "goal",
      title: "Peak",
      position: 0
    )
    todo = target.daily_todos.create!(
      title: "Step",
      aspect_key: "career",
      scheduled_on: Date.current,
      strategy_goal: goal,
      position: 0
    )
    linked = HighFive.create!(
      from_user: @partner,
      to_user: target,
      strategy_goal: goal,
      daily_todo: todo
    )
    bare = HighFive.create!(
      from_user: target,
      to_user: @partner,
      strategy_goal: nil,
      daily_todo: nil
    )

    result = Accounts::DestroyUser.call(user: target)

    assert result.ok?
    assert_not User.exists?(target.id)
    assert_not HighFive.exists?(linked.id)
    assert_not HighFive.exists?(bare.id)
  end
end
