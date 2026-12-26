# frozen_string_literal: true

require "application_system_test_case"

# "Your day is here!" on a phone-sized screen.
class CampDayTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.manage.window.resize_to(360, 800)
    @user = User.create!(
      name: "Alex",
      email_address: "camp-day@example.com",
      password: "password12345",
      planning_version: 2
    )
    allow_extra_climbs!(@user)
    Onboarding::Bootstrap.call(user: @user, goal_title: "Climb goal", camp_titles: [ "Alpha", "Beta" ])
    @journey = @user.primary_focused_journey
    @journey.clear_first_camp_reveal!
    @user.update!(
      support_milestones_shown: [ User::ADVENTURE_GUIDE_KEY ],
      character: "fox",
      mountain_trail_tour_ack: 7
    )
    @plan = @user.strategy_goals.for_kind("plan").not_holding.first
    @camp = @plan.children.for_kind("project").find_by!(title: "Alpha")

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 8
    @camp.update!(aim_on: 2.days.ago.to_date)
    visit settings_path
    assert_selector "#camp-day-window dialog[open]", text: "Did you finish this camp?", wait: 10
    wait_until_still!("#camp-day-window dialog[open]")
  end

  test "give me more time: one tap, a new day, and it doesn't ask again" do
    click_button "Give me more time"
    assert_selector "#camp-day-window .lp-ask-number[open]", text: "How much more time do you want?", wait: 5
    wait_until_still!("#camp-day-window .lp-ask-number[open]")
    find("#camp-day-window [data-choice='two_weeks']").click

    assert_selector "#camp-day-window .lp-camp-day__bubble", text: "No problem!", wait: 5
    assert_no_selector "#camp-day-window dialog[open]", wait: 6
    assert_operator @camp.reload.aim_on, :>, 10.days.from_now.to_date

    visit settings_path
    assert_no_selector "#camp-day-window", visible: :all
  end

  test "yes, I made it: the party on Today" do
    click_button "Yes, I made it"

    assert_selector "#today-camp-finished-moment", text: "Camp finished!", wait: 10
    assert_no_match(/camp_finished/, page.current_url)
    assert @camp.reload.manually_completed?
  end

  test "a new page before the climber answers: the window comes again" do
    page.execute_script(<<~JS)
      document.getElementById("camp-day-window").dataset.firstPage = "true"
      window.Turbo.visit(window.location.href, { action: "replace" })
    JS

    assert_selector "#camp-day-window:not([data-first-page]) dialog[open]", text: "Did you finish this camp?", wait: 10
    assert_nil @camp.reload.aim_asked_for
  end

  test "closed: the question waits in the camp" do
    find("#camp-day-window .lp-camp-day__close").click
    assert_no_selector "#camp-day-window dialog[open]", wait: 5

    visit life_journey_path(@journey, goal_id: @plan.root_goal.id, plan_id: @plan.id, open_camp: @camp.id)
    assert_selector ".lp-trail-sheet.is-open .lp-camp-day-card", text: "Did you finish this camp?", wait: 10
    assert_no_selector "#camp-day-window", visible: :all
  end
end
