# frozen_string_literal: true

require "test_helper"

class DailyTodosFirstTipStreamTest < ActionDispatch::IntegrationTest
  setup do
    @zone = "Europe/Berlin"
    # Noon, so the UTC day and the Berlin day are the same whenever this runs.
    today = Date.current
    travel_to Time.find_zone!(@zone).local(today.year, today.month, today.day, 12, 0, 0)

    @user = User.create!(
      name: "Alex",
      email_address: "first-tip-stream-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345",
      onboarding_completed_at: Time.current
    )
    @result = Onboarding::Bootstrap.call(
      user: @user,
      goal_title: "Ship",
      camp_titles: [ "Launch" ],
      complete_onboarding: true,
      first_camp_reveal_status: "done"
    )
    @journey = @result.journey
    mark_onboarding_v3!(@journey)
    Onboarding::PlantBattles.call(
      user: @user,
      journey: @journey,
      battle_titles: [ "Battle one", "Battle two" ]
    )
    @user.create_notification_preference!(time_zone: @zone) unless @user.notification_preference
    @user.notification_preference.update!(time_zone: @zone)
    sign_in_as(@user)
    @todo = @user.daily_todos.where(completed_at: nil).order(:id).first
  end

  test "first win turbo stream does not show mountain tip while a battle is open" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_match 'data-first-tip-key-value="mountain"', response.body
    assert_no_match %(action="replace" target="first-tip-host"), response.body
  end

  test "last win that clears the day without a camp done card streams the mountain tip" do
    make_camp_battles_daily!

    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok
    assert_no_match 'data-first-tip-key-value="mountain"', response.body

    last = @user.daily_todos.where(completed_at: nil).order(:id).first
    assert last, "expected a second open battle"

    post complete_daily_todo_path(last), as: :turbo_stream

    assert_response :ok
    assert_no_match "today-camp-done-card", response.body
    assert_match %(action="replace" target="first-tip-host"), response.body
    assert_match 'data-first-tip-key-value="mountain"', response.body
    assert_match 'data-controller="first-tip"', response.body
  end

  test "first all-clear win with the camp done card does not render the first tip" do
    others = @user.daily_todos.where(completed_at: nil).where.not(id: @todo.id).to_a
    assert others.any?, "expected a second battle to remove so the first win clears the day"
    goals = others.filter_map(&:strategy_goal)
    others.each(&:destroy!)
    goals.each(&:destroy!)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match 'data-controller="today-finale"', response.body
    assert_match "today-camp-done-card", response.body
    assert_select "turbo-stream[action=replace][target=first-tip-host]" do
      assert_select "#first-tip-host"
      assert_select "[data-controller=first-tip]", count: 0
    end
    assert_no_match 'data-controller="first-tip"', response.body
    refute @user.reload.first_tip_seen?("mountain")
  end

  test "win stream with streak moment still replaces first-tip-host with mountain key" do
    make_camp_battles_daily!
    extra = @user.daily_todos.where(completed_at: nil).where.not(id: @todo.id).to_a
    extra_goals = extra.filter_map(&:strategy_goal)
    extra.each(&:destroy!)
    extra_goals.each(&:destroy!)
    tz = Time.find_zone!(@zone)
    day1 = @todo.scheduled_on
    day2 = day1 + 1

    travel_to tz.local(day1.year, day1.month, day1.day, 12, 0, 0) do
      post complete_daily_todo_path(@todo), as: :turbo_stream
      assert_response :ok
    end

    travel_to tz.local(day2.year, day2.month, day2.day, 12, 0, 0) do
      get dashboard_path
      todo2 = @user.daily_todos.for_day(day2).where(completed_at: nil).order(:id).first
      assert todo2, "expected the daily battle to reopen"

      post complete_daily_todo_path(todo2), as: :turbo_stream

      assert_response :ok
      assert_match "data-controller=\"streak-moment\"", response.body
      assert_no_match "today-camp-done-card", response.body
      assert_match %(action="replace" target="first-tip-host"), response.body
      assert_match 'data-first-tip-key-value="mountain"', response.body
    end
  end

  test "streak win that also renders the camp done card omits the first tip" do
    tz = Time.find_zone!(@zone)

    travel_to tz.local(2026, 8, 5, 12, 0, 0) do
      post complete_daily_todo_path(@todo), as: :turbo_stream
      assert_response :ok
    end

    travel_to tz.local(2026, 8, 6, 12, 0, 0) do
      todo2 = @user.daily_todos.where(completed_at: nil).order(:id).first
      assert todo2, "expected a second open battle"

      post complete_daily_todo_path(todo2), as: :turbo_stream

      assert_response :ok
      assert_match "data-controller=\"streak-moment\"", response.body
      assert_match "today-camp-done-card", response.body
      assert_select "turbo-stream[action=replace][target=first-tip-host]" do
        assert_select "#first-tip-host"
        assert_select "[data-controller=first-tip]", count: 0
      end
      refute @user.reload.first_tip_seen?("mountain")
    end
  end

  test "card win replaces first-tip-host with an empty host and streams no tip" do
    others = @user.daily_todos.where(completed_at: nil).where.not(id: @todo.id).to_a
    goals = others.filter_map(&:strategy_goal)
    others.each(&:destroy!)
    goals.each(&:destroy!)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "today-camp-done-card", response.body
    assert_select "turbo-stream[action=replace][target=first-tip-host]" do
      assert_select "#first-tip-host" do
        assert_select "[data-controller=first-tip]", count: 0
      end
    end
    assert_no_match 'data-first-tip-key-value="mountain"', response.body
  end

  test "does not replace first-tip-host when next tip is nil" do
    @user.mark_first_tip_seen!("mountain")

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_match %(action="replace" target="first-tip-host"), response.body
  end

  test "uncomplete does not replace first-tip-host" do
    make_camp_battles_daily!
    extra = @user.daily_todos.where(completed_at: nil).where.not(id: @todo.id).to_a
    extra_goals = extra.filter_map(&:strategy_goal)
    extra.each(&:destroy!)
    extra_goals.each(&:destroy!)

    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_match "first-tip-host", response.body

    delete complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_match %(action="replace" target="first-tip-host"), response.body
  end

  private

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password12345" }
  end

  def mark_onboarding_v3!(journey)
    flags = (journey.setup_flags.presence || {}).stringify_keys.merge(
      Onboarding::Bootstrap::ONBOARDING_V3_FLAG => "true"
    )
    journey.update_columns(setup_flags: flags, updated_at: Time.current)
  end

  def make_camp_battles_daily!
    @user.strategy_goals.for_kind("day").find_each do |battle|
      battle.update!(repeat: "daily")
    end
  end
end
