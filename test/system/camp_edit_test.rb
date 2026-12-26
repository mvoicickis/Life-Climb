# frozen_string_literal: true

require "application_system_test_case"

class CampEditTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.manage.window.resize_to(360, 800)
    @user = User.create!(
      name: "Alex",
      email_address: "camp-edit@example.com",
      password: "password12345",
      planning_version: 2
    )
    allow_extra_climbs!(@user)
    Onboarding::Bootstrap.call(user: @user, goal_title: "Climb goal", camp_titles: [ "Alpha", "Beta" ])
    @user.primary_focused_journey.clear_first_camp_reveal!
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
    visit life_journey_path(@user.primary_focused_journey, goal_id: @plan.root_goal.id, plan_id: @plan.id, open_camp: @camp.id)
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__title", text: "Alpha", wait: 10
  end

  test "tap the name, change name and tent, save, and the camp shows it" do
    page.execute_script("window.__samePage = true")
    find(".lp-trail-sheet.is-open .lp-camp-hero__name").click
    assert_selector "dialog#trail-camp-edit[open]", wait: 5
    wait_until_still!("#trail-camp-edit")

    fill_in "trail-camp-edit-name", with: "Run my first 5K"
    find("#trail-camp-edit .lp-trail-camp-edit__tent:has(input[value='purple'])").click
    within("#trail-camp-edit") { click_button "Save" }

    assert_no_selector "dialog#trail-camp-edit[open]", wait: 8
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__title", text: "Run my first 5K"
    assert_selector "#trail-camp-#{@camp.id} .lp-trail-camp__tent[style*='camp_tent_purple']", visible: :all
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__tent-img[src*='camp_tent_purple']"
    assert page.evaluate_script("window.__samePage === true"), "the page was reloaded"
    assert_equal [ "Run my first 5K", "purple" ], @camp.reload.slice(:title, :color_key).values
  end

  test "back closes the edit page and leaves the camp open" do
    find(".lp-trail-sheet.is-open .lp-camp-hero__name").click
    assert_selector "dialog#trail-camp-edit[open]", wait: 5
    wait_until_still!("#trail-camp-edit")

    page.go_back
    assert_no_selector "dialog#trail-camp-edit[open]", wait: 5
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__title", text: "Alpha"
  end

  test "a new camp from an idea, with a blue tent, is planted once and opens" do
    visit life_journey_path(@user.primary_focused_journey, goal_id: @plan.root_goal.id, plan_id: @plan.id)
    assert_selector "#mountain-trail", wait: 10
    open_v4_plant_composer!

    within(".lp-trail-plant.is-open") do
      click_button "Need an idea?"
      find(".lp-trail-plant__starter", text: "Read more").click
      assert_field "title", with: "Read more"
      find(".lp-trail-camp-edit__tent:has(input[value='blue'])").click
      click_button "Plant camp"
    end

    assert_no_selector ".lp-trail-plant.is-open", wait: 10
    camps = @plan.reload.children.for_kind("project").where(title: "Read more")
    assert_equal [ "blue" ], camps.map(&:color_key)

    # The tent falls, then the card asks for the first battle, with the camp behind the page.
    wait_for_landing!
    find("#trail-dock .lp-trail-base-card__main", text: "Add your first battle").click
    assert_selector "dialog#trail-battle-add[open]", wait: 8
    wait_until_still!("#trail-battle-add")
    page.go_back
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__title", text: "Read more", wait: 8
  end

  test "aim for a date in a new camp, then take it away in edit camp" do
    visit life_journey_path(@user.primary_focused_journey, goal_id: @plan.root_goal.id, plan_id: @plan.id)
    assert_selector "#mountain-trail", wait: 10
    open_v4_plant_composer!

    within(".lp-trail-plant.is-open") do
      fill_in "title", with: "Run my first 5K"
      click_button "Aim for a date"
      assert_selector "dialog[open]", text: "When do you want to finish this camp?", wait: 5
      wait_until_still!(".lp-trail-plant dialog[open]")
      find("dialog [data-choice='two_weeks']").click
      assert_no_selector "dialog[open]", wait: 5
      assert_selector ".lp-trail-aim__line", text: "14 days to go"
      click_button "Plant camp"
    end

    wait_for_landing!
    camp = @plan.reload.children.for_kind("project").find_by!(title: "Run my first 5K")
    find("#trail-camp-#{camp.id}").click
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__line", text: "14 days to go", wait: 10
    assert camp.aim_on.present?

    # The camp slides up: a tap on a moving name can miss it.
    wait_until_still!(".lp-trail-sheet.is-open")
    find(".lp-trail-sheet.is-open .lp-camp-hero__name").click
    assert_selector "dialog#trail-camp-edit[open]", wait: 5
    wait_until_still!("#trail-camp-edit")
    find("#trail-camp-edit .lp-trail-aim__line").click
    assert_selector "#trail-camp-edit dialog[open]", wait: 5
    wait_until_still!("#trail-camp-edit dialog[open]")
    click_button "No date"
    assert_no_selector "#trail-camp-edit dialog[open]", wait: 5
    within("#trail-camp-edit") { click_button "Save" }

    assert_no_selector "dialog#trail-camp-edit[open]", wait: 8
    assert_no_selector ".lp-trail-sheet.is-open .lp-camp-hero__line"
    assert_nil camp.reload.aim_on
  end

  private

  def wait_for_landing!
    assert_selector "#trail-dock", text: "Add your first battle", visible: :all, wait: 10
    assert_no_selector "#mountain-trail.is-landing-camp", wait: 10
  end
end
