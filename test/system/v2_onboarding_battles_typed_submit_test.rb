# frozen_string_literal: true

require "application_system_test_case"

class V2OnboardingBattlesTypedSubmitTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.manage.window.resize_to(360, 800)
    @password = "password12345"
  end

  test "first battle typed without plus is saved when Done planning is tapped" do
    user = climber_at_battles!("typed-first-battle")
    sign_in_via_ui!(user)
    visit v2_onboarding_path(step: "battles")

    assert_selector "[data-controller='onboarding-v3-battles']", wait: 12
    assert_selector "input.lp-ob-battles__done[disabled]", wait: 8

    fill_in "onboarding_battle_add", with: "Write the intro"
    assert_selector "input.lp-ob-battles__done:not([disabled])", wait: 8
    click_button I18n.t("v2_onboarding.battles_done")

    finish_celebrate_to_today!
    assert_battle_row!(title: "Write the intro")
    assert user.daily_todos.where(scheduled_on: Date.current, title: "Write the intro").exists?
  end

  test "second battle typed without plus is saved with the battle added by plus" do
    user = climber_at_battles!("typed-second-battle")
    sign_in_via_ui!(user)
    visit v2_onboarding_path(step: "battles")

    assert_selector "[data-controller='onboarding-v3-battles']", wait: 12
    fill_in "onboarding_battle_add", with: "Draft outline"
    find(".lp-ob-battles__add .lp-ob-steps__add-btn").click
    fill_in "onboarding_battle_add", with: "Edit chapter"
    click_button I18n.t("v2_onboarding.battles_done")

    finish_celebrate_to_today!
    assert_battle_row!(title: "Draft outline")
    assert_battle_row!(title: "Edit chapter")
    titles = user.daily_todos.where(scheduled_on: Date.current).pluck(:title)
    assert_includes titles, "Draft outline"
    assert_includes titles, "Edit chapter"
  end

  private

  def climber_at_battles!(label)
    user = User.create!(
      name: "Alex",
      email_address: "#{label}-#{SecureRandom.hex(4)}@example.com",
      password: @password,
      password_confirmation: @password,
      character: "fox",
      avatar_key: "fox"
    )
    Onboarding::Bootstrap.call(
      user: user,
      goal_title: "Edit my book",
      camp_titles: [ "Learn baking basics" ],
      complete_onboarding: false,
      first_camp_reveal_status: "done"
    )
    user.primary_focused_journey.mark_onboarding_v3_climb_done!
    user
  end

  def sign_in_via_ui!(user)
    visit new_session_path
    fill_in I18n.t("auth.email"), with: user.email_address
    fill_in I18n.t("auth.password"), with: @password
    click_button I18n.t("auth.sign_in_submit")
  end

  def finish_celebrate_to_today!
    assert_selector "h1", text: I18n.t("v2_onboarding.celebrate_title"), wait: 8
    click_button I18n.t("v2_onboarding.celebrate_cta")
    assert_selector ".lp-dash-nav", wait: 12
    assert_today_v2_shell!
  end
end
