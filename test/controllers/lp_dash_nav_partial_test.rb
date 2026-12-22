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

  test "each tab link lights on touch and still uses pressable" do
    [ dashboard_path, life_journey_path(@journey), life_points_path, settings_path ].each do |path|
      get path
      assert_response :success
      assert_select "nav.lp-dash-nav.is-v4[data-controller='dash-nav']", count: 1
      assert_select "a.lp-dash-nav__link[data-controller='pressable']", count: 4
      assert_select "a.lp-dash-nav__link[data-action*='pointerdown->dash-nav#down']", count: 4
      assert_select "a.lp-dash-nav__link[data-action*='pointerup->dash-nav#up']", count: 4
      assert_select "a.lp-dash-nav__link[data-action*='pointercancel->dash-nav#cancel']", count: 4
      assert_select "a.lp-dash-nav__link[data-action*='click->dash-nav#click']", count: 4
      assert_select "a.lp-dash-nav__link[data-action*='pointerdown->pressable#press']", count: 4
    end
  end

  test "each primary tab link has its own colour class" do
    get dashboard_path
    assert_select "a.lp-dash-nav__link--today", count: 1
    assert_select "a.lp-dash-nav__link--mountain", count: 1
    assert_select "a.lp-dash-nav__link--journey", count: 1
    assert_select "a.lp-dash-nav__link--you", count: 1

    get life_journey_path(@journey)
    assert_select "a.lp-dash-nav__link--today"
    assert_select "a.lp-dash-nav__link--mountain"
    assert_select "a.lp-dash-nav__link--journey"
    assert_select "a.lp-dash-nav__link--you"

    get life_points_path
    assert_select "a.lp-dash-nav__link--today"
    assert_select "a.lp-dash-nav__link--mountain"
    assert_select "a.lp-dash-nav__link--journey"
    assert_select "a.lp-dash-nav__link--you"

    get settings_path
    assert_select "a.lp-dash-nav__link--today"
    assert_select "a.lp-dash-nav__link--mountain"
    assert_select "a.lp-dash-nav__link--journey"
    assert_select "a.lp-dash-nav__link--you"
  end

  test "plant button keeps pressable and does not light a tab" do
    get life_journey_path(@journey)

    assert_response :success
    assert_select ".lp-dash-nav__fab[data-controller='pressable']"
    assert_select ".lp-dash-nav__fab[data-action*='dash-nav']", count: 0
  end
end
