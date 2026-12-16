# frozen_string_literal: true

require "test_helper"

class TodayCheerBackTest < ActionDispatch::IntegrationTest
  include ClimbTestHelper
  include TodayV2TestHelper

  setup do
    @viewer = users(:one)
    @partner = users(:two)
    ClimbPartnership.delete_all
    HighFive.delete_all
    @zone = "Europe/Berlin"
    @partner.create_notification_preference!(time_zone: @zone) unless @partner.notification_preference
    @partner.notification_preference.update!(time_zone: @zone)
    @viewer.create_notification_preference!(time_zone: @zone) unless @viewer.notification_preference
    @viewer.notification_preference.update!(time_zone: @zone)
    @partner.update!(name: "Birdie")

    travel_to Time.find_zone!(@zone).local(2026, 11, 19, 9, 30, 0) do
      seed_climb!(@viewer, today_mission: "Viewer fight")
      seed_climb!(@partner, area_key: "self", today_mission: "Partner fight")
      invite = ClimbTogether::Invite.call(user: @viewer)
      ClimbTogether::Accept.call(user: @partner, token: invite.token)
      dismiss_onboarding_missions!(@viewer)
    end
    sign_in_as @viewer
  end

  test "dashboard renders the cheer-back controller only with cheer_back=1" do
    travel_to Time.find_zone!(@zone).local(2026, 11, 19, 10, 0, 0) do
      get dashboard_path
      assert_response :success
      assert_select "#today-cheer-back", count: 1
      assert_select "#today-cheer-back[data-controller=?]", "cheer-back", count: 0
      assert_select "#today-partner-row #today-cheer-back", count: 0
      assert_nil response.headers["X-LP-No-Page-Cache"]

      get dashboard_path(cheer_back: "1")
      assert_response :success
      assert_select "#today-cheer-back[data-controller=?]", "cheer-back", count: 1
      assert_select "#today-partner-row #today-cheer-back", count: 0
      assert_equal "1", response.headers["X-LP-No-Page-Cache"]
    end
  end

  test "cheer-back hook stays when the partner row is hidden" do
    @partner.strategy_goals.battles.update_all(completed_at: nil)

    travel_to Time.find_zone!(@zone).local(2026, 11, 19, 10, 0, 0) do
      get dashboard_path(cheer_back: "1")

      assert_response :success
      assert_select "#today-partner-row .lp-partner-row", count: 0
      assert_select "#today-cheer-back[data-controller=?]", "cheer-back", count: 1
    end
  end

  test "partner row cheered state does not read a battle off the cheer" do
    battle = @partner.strategy_goals.find_by!(horizon: "day", title: "Partner fight")
    battle.update!(completed_at: Time.find_zone!(@zone).local(2026, 11, 19, 9, 0, 0))

    travel_to Time.find_zone!(@zone).local(2026, 11, 19, 10, 0, 0) do
      HighFive.create!(from_user: @viewer, to_user: @partner, strategy_goal: nil, daily_todo: nil)

      get dashboard_path
      assert_response :success
      assert_match(/You cheered Birdie/, response.body)
    end
  end

  test "a cheer with no battle still renders Today and side by side" do
    travel_to Time.find_zone!(@zone).local(2026, 11, 19, 10, 0, 0) do
      HighFive.create!(
        from_user: @partner,
        to_user: @viewer,
        strategy_goal: nil,
        daily_todo: nil
      )

      get dashboard_path
      assert_response :success
      assert_select "#today-top-bar .lp-today-top__cheer .lp-today-top__hi", text: "Birdie cheered you"
      assert_select "#today-partner-row .lp-partner-row", count: 0

      get climb_together_path
      assert_response :success
    end
  end
end
