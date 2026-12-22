# frozen_string_literal: true

require "test_helper"

class OfflineSavedPageLayoutTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @user.update!(character: "fox")
    sign_in_as @user
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Find a job",
      ideal_scene: "Hired",
      current_reality: "Searching",
      today_mission: "Plan the path",
      closer_percent: 10,
      route_mission: true
    )
    @user.reload
    @journey = @user.primary_focused_journey
  end

  test "signed-in Today has the win note and the saved-page pill, without the old offline texts" do
    get dashboard_path

    assert_response :success
    assert_select "meta[name='lp-no-internet-win-note'][content=?]", "No internet yet. Win it when you're back."
    assert_select "#lp-offline-snapshot-banner .lp-offline-snapshot-banner__text",
                  text: "No internet. This is your last saved page."
    assert_select "#lp-offline-snapshot-banner svg.lp-offline-snapshot-banner__icon"
    assert_select ".lp-offline-snapshot-banner__text.is-back",
                  text: "You're back! Your page is fresh."
    refute_includes response.body, "You're offline. Last updated"
    refute_includes response.body, "Last updated yesterday"
  end

  test "signed-in Mountain uses the same saved-page pill and win note" do
    get life_journey_path(@journey)

    assert_response :success
    assert_select "meta[name='lp-no-internet-win-note'][content=?]", "No internet yet. Win it when you're back."
    assert_select "#lp-offline-snapshot-banner .lp-offline-snapshot-banner__text",
                  text: "No internet. This is your last saved page."
    refute_includes response.body, "You're offline. Last updated"
  end
end
