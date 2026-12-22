# frozen_string_literal: true

require "application_system_test_case"

class DashNavLightOnTouchTest < ApplicationSystemTestCase
  include ClimbTestHelper

  NATIVE_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android;"

  setup do
    @user = users(:one)
    @journey = seed_climb!(@user)
    page.driver.browser.manage.window.resize_to(360, 640)
  end

  teardown do
    reset_emulated_user_agent!
  end

  test "pointerdown lights the tab before click and pointercancel restores the old one" do
    sign_in_to_today!

    page.execute_script(<<~JS)
      const link = document.querySelector('.lp-dash-nav a.lp-dash-nav__link[href*="/life_journeys/"]')
      if (!link) throw new Error("expected Mountain tab")
      link.dispatchEvent(new PointerEvent("pointerdown", {
        bubbles: true, cancelable: true, pointerId: 1, pointerType: "touch",
        isPrimary: true, button: 0
      }))
    JS

    assert_selector ".lp-dash-nav__link.is-active", text: /Mountain/i
    assert_no_selector ".lp-dash-nav__link.is-active", text: /Today/i

    page.execute_script(<<~JS)
      const link = document.querySelector('.lp-dash-nav a.lp-dash-nav__link[href*="/life_journeys/"]')
      link.dispatchEvent(new PointerEvent("pointercancel", {
        bubbles: true, cancelable: true, pointerId: 1, pointerType: "touch",
        isPrimary: true, button: 0
      }))
    JS

    assert_selector ".lp-dash-nav__link.is-active", text: /Today/i
    assert_no_selector ".lp-dash-nav__link.is-active", text: /Mountain/i
  end

  test "a browser tab click opens the page" do
    sign_in_to_today!

    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#strategy-world", wait: 5
    assert_selector ".lp-dash-nav__link.is-active", text: /Mountain/i
  end

  test "an Android app tab click lights the tab and then opens the page" do
    sign_in_to_today!
    emulate_hotwire_native_android_ua!

    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector ".lp-dash-nav__link.is-active", text: /Mountain/i
    assert_selector "#strategy-world", wait: 5
    assert_selector ".lp-dash-nav__link.is-active", text: /Mountain/i
  end

  def sign_in_to_today!
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav__link.is-active", text: /Today/i, wait: 8
  end

  def emulate_hotwire_native_android_ua!
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: NATIVE_UA)
  end

  def reset_emulated_user_agent!
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  rescue StandardError
    nil
  end
end
