# frozen_string_literal: true

require "test_helper"

class SignedOutDashboardRedirectTest < ActionDispatch::IntegrationTest
  test "signed-out GET dashboard redirects to landing and stores no return path" do
    get dashboard_path

    assert_redirected_to root_path
    assert_nil session[:return_to_after_authenticating]
  end

  test "signed-out GET dashboard with distribution=play keeps the param and sets the play cookie" do
    get dashboard_path(distribution: "play")

    assert_redirected_to root_path(distribution: "play")
    assert_equal "play", response.cookies["lp_distribution"]
    assert_nil session[:return_to_after_authenticating]
  end

  test "signed-out GET settings still redirects to sign in" do
    get settings_path

    assert_redirected_to new_session_path
    assert_equal settings_path, session[:return_to_after_authenticating]
  end

  test "signed-in GET dashboard with distribution=play succeeds and sets the play cookie" do
    user = users(:one)
    sign_in_as user
    Onboarding::Run.call(
      user: user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20
    )

    get dashboard_path(distribution: "play")

    assert_response :success
    assert_equal "play", response.cookies["lp_distribution"]
  end
end
