# frozen_string_literal: true

require "test_helper"

class NewStart::SaveClimbTest < ActiveSupport::TestCase
  test "email save keeps the same row, win, points and streak" do
    guest = planted_won_guest
    snapshot = climb_snapshot(guest)

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "email",
      email: "save-climb-#{SecureRandom.hex(4)}@example.com",
      password: "password12345"
    )

    assert result.ok?
    guest.reload
    refute guest.guest?
    assert_equal "email", guest.start_draft["saved"]
    assert_nil guest.onboarding_completed_at
    assert_climb_kept(guest, snapshot)
    assert guest.authenticate("password12345")
  end

  test "google save keeps the random password and writes the name only when blank" do
    guest = planted_won_guest
    digest = guest.password_digest
    snapshot = climb_snapshot(guest)
    email = "google-save-#{SecureRandom.hex(4)}@example.com"

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "google",
      email: email,
      google_uid: "sub-#{SecureRandom.hex(4)}",
      google_name: "A" * 90
    )

    assert result.ok?
    guest.reload
    refute guest.guest?
    assert_equal email, guest.email_address
    assert_equal digest, guest.password_digest
    assert_equal "google", guest.start_draft["saved"]
    assert_equal 80, guest.name.length
    assert OauthIdentity.exists?(user: guest, provider: "google", email: email)
    assert_climb_kept(guest, snapshot)
  end

  test "google does not overwrite a name the climber already has" do
    guest = planted_won_guest
    guest.update!(name: "Keep Me")

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "google",
      email: "google-named-#{SecureRandom.hex(4)}@example.com",
      google_uid: "sub-named-#{SecureRandom.hex(4)}",
      google_name: "Google Name"
    )

    assert result.ok?
    assert_equal "Keep Me", guest.reload.name
  end

  test "an email that belongs to someone else is taken and changes nothing" do
    other = User.create!(
      email_address: "taken-#{SecureRandom.hex(4)}@example.com",
      password: "password12345"
    )
    guest = planted_won_guest
    snapshot = climb_snapshot(guest)

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "email",
      email: other.email_address,
      password: "password12345"
    )

    assert result.taken?
    guest.reload
    assert guest.guest?
    assert_nil guest.email_address
    assert_nil guest.start_draft["saved"]
    assert_climb_kept(guest, snapshot)
  end

  test "a google uid that belongs to someone else is taken and changes nothing" do
    owner = User.create!(
      email_address: "uid-owner-#{SecureRandom.hex(4)}@example.com",
      password: "password12345"
    )
    OauthIdentity.create!(user: owner, provider: "google", uid: "sub-taken", email: owner.email_address)
    guest = planted_won_guest

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "google",
      email: "fresh-#{SecureRandom.hex(4)}@example.com",
      google_uid: "sub-taken",
      google_name: "Taken"
    )

    assert result.taken?
    assert guest.reload.guest?
    refute OauthIdentity.exists?(user: guest, provider: "google")
  end

  test "a bad email or short password is invalid" do
    guest = planted_won_guest

    bad_email = NewStart::SaveClimb.call(user: guest, method: "email", email: "not-an-email", password: "password12345")
    short = NewStart::SaveClimb.call(user: guest, method: "email", email: "ok-#{SecureRandom.hex(4)}@example.com", password: "short")

    assert bad_email.invalid?
    assert_equal :email, bad_email.reason
    assert short.invalid?
    assert_equal :password, short.reason
    assert guest.reload.guest?
  end

  test "a second tap with the same email on the saved row is ok" do
    guest = planted_won_guest
    email = "again-#{SecureRandom.hex(4)}@example.com"
    first = NewStart::SaveClimb.call(user: guest, method: "email", email: email, password: "password12345")
    assert first.ok?

    second = NewStart::SaveClimb.call(user: guest.reload, method: "email", email: email, password: "password12345")

    assert second.ok?
    assert_equal email, guest.reload.email_address
    refute guest.guest?
  end

  test "a saved climber never gets another email or password here" do
    guest = planted_won_guest
    email = "first-#{SecureRandom.hex(4)}@example.com"
    assert NewStart::SaveClimb.call(user: guest, method: "email", email: email, password: "password12345").ok?

    other_tab = NewStart::SaveClimb.call(
      user: User.find(guest.id),
      method: "email",
      email: "second-#{SecureRandom.hex(4)}@example.com",
      password: "another12345"
    )

    assert other_tab.ok?
    guest.reload
    assert_equal email, guest.email_address
    assert guest.authenticate("password12345")
  end

  test "after a failed save the climber in memory is still a guest" do
    guest = planted_won_guest
    original = OauthIdentity.method(:create!)
    begin
      OauthIdentity.define_singleton_method(:create!) { |*, **| raise ActiveRecord::RecordNotUnique, "taken" }
      result = NewStart::SaveClimb.call(
        user: guest,
        method: "google",
        email: "memory-#{SecureRandom.hex(4)}@example.com",
        google_uid: "sub-memory-#{SecureRandom.hex(4)}",
        google_name: "Memory"
      )
    ensure
      OauthIdentity.define_singleton_method(:create!, original)
    end

    assert result.taken?
    assert guest.guest?
    assert_nil guest.email_address
    refute guest.changed?
    assert User.find(guest.id).guest?
  end

  test "a password that is too long in bytes asks for another password" do
    guest = planted_won_guest

    result = NewStart::SaveClimb.call(
      user: guest,
      method: "email",
      email: "bytes-#{SecureRandom.hex(4)}@example.com",
      password: "ā" * 60
    )

    assert result.invalid?
    assert_equal :password, result.reason
    assert guest.guest?
  end

  test "save copies a beta signup referral now that the email exists" do
    referrer = users(:one)
    email = "beta-save-#{SecureRandom.hex(4)}@example.com"
    BetaSignup.create!(email: email, referred_by: referrer, device: "computer")
    guest = planted_won_guest

    result = NewStart::SaveClimb.call(user: guest, method: "email", email: email, password: "password12345")

    assert result.ok?
    assert_equal referrer.id, guest.reload.referred_by_id
  end

  test "RecordNotUnique outside the write is taken" do
    guest = planted_won_guest
    original = User.method(:transaction)
    begin
      User.define_singleton_method(:transaction) { |*| raise ActiveRecord::RecordNotUnique, "taken" }
      result = NewStart::SaveClimb.call(
        user: guest,
        method: "email",
        email: "race-#{SecureRandom.hex(4)}@example.com",
        password: "password12345"
      )
    ensure
      User.define_singleton_method(:transaction, original)
    end

    assert result.taken?
    assert guest.reload.guest?
  end

  private

  def planted_won_guest
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    guest.update!(start_draft: { "goal" => "Run a 10K", "goal_ready" => true, "win" => "Put your shoes by the door", "win_ready" => true })
    NewStart::PlantFirstWin.call(user: guest, goal_words: "Run a 10K", win_words: "Put your shoes by the door")
    NewStart::WinFirstBattle.call(user: guest)
    guest.reload
  end

  def climb_snapshot(user)
    {
      id: user.id,
      journeys: user.life_journeys.count,
      battles: user.strategy_goals.for_kind("day").count,
      won: user.strategy_goals.for_kind("day").first.completed?,
      todos: user.daily_todos.count,
      todo_done: user.daily_todos.first.completed?,
      points: user.total_points,
      streak: user.climb_streak_days,
      due_on: user.strategy_goals.for_kind("goal").first.due_on
    }
  end

  def assert_climb_kept(user, snapshot)
    assert_equal snapshot[:id], user.id
    assert_equal snapshot[:journeys], user.life_journeys.count
    assert_equal 1, user.life_journeys.count
    assert_equal snapshot[:battles], user.strategy_goals.for_kind("day").count
    assert user.strategy_goals.for_kind("day").first.completed?
    assert_equal snapshot[:todos], user.daily_todos.count
    assert user.daily_todos.first.completed?
    assert_equal snapshot[:points], user.total_points
    assert_equal snapshot[:streak], user.climb_streak_days
    assert_equal snapshot[:due_on], user.strategy_goals.for_kind("goal").first.due_on
  end
end
