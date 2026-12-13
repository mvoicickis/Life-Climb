# frozen_string_literal: true

require "test_helper"

class LpDashNavPartialTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    @journey = seed_climb!(@user)
  end

  test "fab slot is absent without the plant fab" do
    get settings_path

    assert_response :success
    assert_select ".lp-dash-nav.is-v4"
    assert_select ".lp-dash-nav__fab-slot", count: 0
    assert_select ".lp-dash-nav__fab", count: 0
  end

  test "fab slot is present on Mountain" do
    get life_journey_path(@journey)

    assert_response :success
    assert_select ".lp-dash-nav.is-v4 .lp-dash-nav__fab-slot", count: 1
    assert_select ".lp-dash-nav.is-v4 .lp-dash-nav__fab", count: 1
  end
end
