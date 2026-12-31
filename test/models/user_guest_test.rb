# frozen_string_literal: true

require "test_helper"

class UserGuestTest < ActiveSupport::TestCase
  test "two guests can be saved at the same time both with no email" do
    first = User.create_guest!
    second = User.create_guest!

    assert first.persisted?
    assert second.persisted?
    assert first.guest?
    assert second.guest?
    assert_nil first.email_address
    assert_nil second.email_address
    assert_nil first.reload.email_address
    assert_nil second.reload.email_address
  end

  test "a guest with an email is not valid" do
    guest = User.create_guest!
    guest.email_address = "guest-with-email@example.com"

    refute guest.valid?
    assert guest.errors[:email_address].any?
  end

  test "a normal user without an email is still not valid" do
    user = User.new(password: "password12345", guest: false)

    refute user.valid?
    assert user.errors[:email_address].any?
  end

  test "blank email stays blank in normalize so lookup never becomes nil" do
    assert_equal "", User.normalize_value_for(:email_address, "  ")
    assert_nil User.normalize_value_for(:email_address, nil)
  end

  test "a guest turns into a normal account with the same id and wins" do
    guest = User.create_guest!
    todo = guest.daily_todos.create!(
      title: "Walk",
      aspect_key: "self",
      scheduled_on: Date.current
    )
    Battles::CompleteTodo.call(todo: todo, user: guest, session: {})
    guest_id = guest.id

    guest.update!(
      email_address: "converted-guest@example.com",
      password: "password12345",
      guest: false
    )

    guest.reload
    assert_equal guest_id, guest.id
    refute guest.guest?
    assert_equal "converted-guest@example.com", guest.email_address
    assert todo.reload.completed?
  end

  test "a guest wins a DailyTodo with no strategy_goal and the win stays after reload" do
    guest = User.create_guest!
    todo = guest.daily_todos.create!(
      title: "Walk",
      aspect_key: "self",
      scheduled_on: Date.current
    )
    assert_nil todo.strategy_goal_id

    Battles::CompleteTodo.call(todo: todo, user: guest, session: {})

    assert todo.completed?
    assert todo.reload.completed?
  end

  test "excluding_privileged still includes a guest" do
    guest = User.create_guest!

    assert_includes User.excluding_privileged.pluck(:id), guest.id
    refute_includes User.counted.pluck(:id), guest.id
    assert_includes User.guests.pluck(:id), guest.id
  end
end
