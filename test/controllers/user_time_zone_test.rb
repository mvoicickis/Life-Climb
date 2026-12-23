# frozen_string_literal: true

require "test_helper"

class UserTimeZoneTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @user.notification_preference&.destroy
    @user.reload
    @user.daily_todos.destroy_all
    sign_in_as @user
  end

  test "a battle added at 00:30 in Berlin is saved on the new day" do
    zone = use_zone!("Europe/Berlin")

    travel_to zone.local(2026, 8, 7, 0, 30, 0) do
      seed_today!
      add_battle!("Day test")

      assert_saved_on Date.new(2026, 8, 7), "Day test"
    end
  end

  test "a battle added at 19:00 in Guatemala is saved on the same day" do
    zone = use_zone!("America/Guatemala")

    travel_to zone.local(2026, 8, 6, 19, 0, 0) do
      seed_today!
      add_battle!("Evening battle")

      assert_saved_on Date.new(2026, 8, 6), "Evening battle"
    end
  end

  test "Today does not jump to tomorrow in the evening in Guatemala" do
    zone = use_zone!("America/Guatemala")
    travel_to(zone.local(2026, 8, 6, 12, 0, 0)) { seed_today! }

    travel_to zone.local(2026, 8, 6, 19, 0, 0) do
      get dashboard_path
      assert_response :success
      assert_equal [ Date.new(2026, 8, 6) ], @user.daily_todos.reload.map(&:scheduled_on).uniq
    end
  end

  test "without a saved time zone the day stays UTC" do
    travel_to Time.utc(2026, 8, 6, 23, 30, 0) do
      seed_today!
      add_battle!("No zone")

      assert_saved_on Date.new(2026, 8, 6), "No zone"
    end
  end

  test "the clock goes back to UTC after the request" do
    zone = use_zone!("America/Guatemala")

    travel_to zone.local(2026, 8, 6, 12, 0, 0) do
      seed_today!
      get dashboard_path
      assert_response :success
      assert_equal "UTC", Time.zone.name
    end
  end

  test "the Mountain does not send its own UTC date with a battle" do
    source = Rails.root.join("app/javascript/controllers/trail_battles_controller.js").read
    refute_includes source, "toISOString"
  end

  private

  def use_zone!(name)
    @user.create_notification_preference!(time_zone: name)
    Time.find_zone!(name)
  end

  def seed_today!
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
  end

  def add_battle!(title)
    post today_battles_path, params: { title: title }, as: :turbo_stream
    assert_response :ok
  end

  def assert_saved_on(date, title)
    battle = @user.strategy_goals.find_by!(horizon: "day", title: title)
    assert_equal date, battle.scheduled_on
    assert_equal [ date ], @user.daily_todos.where(strategy_goal_id: battle.id).map(&:scheduled_on)
  end
end
