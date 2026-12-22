# frozen_string_literal: true

require "test_helper"

class TodayMountainTurboNoCacheTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    @journey = seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
  end

  test "GET /dashboard tells Turbo not to cache Today" do
    get dashboard_path

    assert_response :success
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "GET Mountain tells Turbo not to cache the page" do
    get life_journey_path(@journey)

    assert_response :success
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "GET Stats tells Turbo not to cache the page" do
    get life_points_path

    assert_response :success
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "GET More stats tells Turbo not to cache the page" do
    get more_life_points_path

    assert_response :success
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "GET You tells Turbo not to cache the page" do
    get settings_path

    assert_response :success
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end
end
