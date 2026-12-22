# frozen_string_literal: true

require "application_system_test_case"

class DashNavLightOnTouchTest < ApplicationSystemTestCase
  include ClimbTestHelper

  setup do
    @user = users(:one)
    @journey = seed_climb!(@user)
    page.driver.browser.manage.window.resize_to(360, 640)
  end

  test "pointerdown lights the tab before click and pointercancel restores the old one" do
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav__link.is-active", text: /Today/i, wait: 8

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
end
