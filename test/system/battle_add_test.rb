# frozen_string_literal: true

require "application_system_test_case"

class BattleAddTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.manage.window.resize_to(360, 800)
    @user = User.create!(
      name: "Alex",
      email_address: "battle-add@example.com",
      password: "password12345",
      planning_version: 2
    )
    allow_extra_climbs!(@user)
    Onboarding::Bootstrap.call(user: @user, goal_title: "Climb goal", camp_titles: [ "Alpha" ])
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

  test "just do it: write it, add it, and it stands in the camp" do
    open_add_page!
    fill_in "trail-battle-add-name", with: "Buy a book"
    add_battle!

    assert_no_selector "dialog#trail-battle-add[open]", wait: 8
    assert_selector "#trail-battles-list-#{@camp.id}", text: "Buy a book", wait: 8
    battle = @camp.children.for_kind("day").find_by!(title: "Buy a book")
    assert_equal [ "none", "none" ], [ battle.repeat, battle.quantity_kind ]
  end

  test "count it: comes back every day with its unit and goal" do
    open_add_page!
    fill_in "trail-battle-add-name", with: "Read"
    find("#trail-battle-add .lp-trail-battle-add__choice", text: "Count it").click
    within("#trail-battle-add > form") { click_button "Next" }
    assert_selector "#trail-battle-add dialog[open]", wait: 5
    wait_until_still!("#trail-battle-add dialog[open]")

    assert_selector "#trail-battle-add dialog[open]", text: "What do you count?", wait: 5
    fill_in "trail-battle-add-unit", with: "pages"
    within("#trail-battle-add dialog") { click_button "Next" }
    wait_until_still!("#trail-battle-add dialog[open]")
    assert_selector "#trail-battle-add dialog", text: "Do you want a goal for your pages?"
    find("#trail-battle-add [data-answer='yes']").click
    find("#trail-battle-add [data-answer='total']").click
    assert_selector "#trail-battle-add dialog", text: "How many pages in total?"
    find("#trail-battle-add [data-trail-battle-add-target='amount']").set("300")
    within("#trail-battle-add dialog") { click_button "Add battle" }

    assert_no_selector "dialog#trail-battle-add[open]", wait: 8
    assert_selector "#trail-battles-list-#{@camp.id}", text: "Read", wait: 8
    battle = @camp.children.for_kind("day").find_by!(title: "Read")
    assert_equal [ "daily", "up", "pages", 300, "total" ],
                 [ battle.repeat, battle.quantity_kind, battle.unit, battle.target_amount.to_i, battle.quantity_goal ]
  end

  test "count it without a goal: one tap and it is added" do
    open_add_page!
    fill_in "trail-battle-add-name", with: "Drink"
    find("#trail-battle-add .lp-trail-battle-add__choice", text: "Count it").click
    within("#trail-battle-add > form") { click_button "Next" }
    assert_selector "#trail-battle-add dialog[open]", wait: 5
    wait_until_still!("#trail-battle-add dialog[open]")
    fill_in "trail-battle-add-unit", with: "glasses"
    within("#trail-battle-add dialog") { click_button "Next" }
    wait_until_still!("#trail-battle-add dialog[open]")
    find("#trail-battle-add [data-answer='no']").click

    assert_no_selector "dialog#trail-battle-add[open]", wait: 8
    assert_selector "#trail-battles-list-#{@camp.id}", text: "Drink", wait: 8
    battle = @camp.children.for_kind("day").find_by!(title: "Drink")
    assert_equal [ "daily", "up", "glasses", nil, nil ],
                 [ battle.repeat, battle.quantity_kind, battle.unit, battle.target_amount, battle.quantity_goal ]
  end

  test "win a counted battle by typing the number, and it stays in the won bar" do
    plan = @camp.parent
    battle = @camp.children.create!(
      user: @user, life_area: @camp.life_area, life_journey: @camp.life_journey, horizon: "day", title: "Read",
      scheduled_on: Date.current, position: 0, repeat: "daily", quantity_kind: "up", unit: "pages"
    )
    visit life_journey_path(@user.primary_focused_journey, goal_id: plan.root_goal.id, plan_id: plan.id, open_camp: @camp.id)
    assert_selector ".lp-trail-sheet.is-open #trail-battle-#{battle.id}", wait: 10

    find("#trail-battle-#{battle.id} .lp-trail-battles__tick").click
    assert_selector "dialog#trail-battle-number[open]", text: "How many pages today?", wait: 5
    wait_until_still!("#trail-battle-number")
    assert_equal "amount", page.evaluate_script("document.activeElement.name")
    find("#trail-battle-number .lp-ask-number__amount").set("20")
    click_button "Win this battle"

    assert_no_selector "dialog#trail-battle-number[open]", wait: 8
    assert_selector "#trail-battles-won-strip-#{@camp.id}", wait: 8
    assert_equal 20, battle.reload.current_amount.to_i
  end

  test "back closes the page and leaves the camp open" do
    open_add_page!
    page.go_back
    assert_no_selector "dialog#trail-battle-add[open]", wait: 5
    assert_selector ".lp-trail-sheet.is-open .lp-camp-hero__title", text: "Alpha"
  end

  private

  def open_add_page!
    find("#trail-battles-#{@camp.id} .lp-trail-battles__composer-trigger").click
    assert_selector "dialog#trail-battle-add[open]", wait: 5
    wait_until_still!("#trail-battle-add")
  end

  def add_battle!
    within("#trail-battle-add") { click_button I18n.t("strategy.rpg.trail.add_battle") }
  end
end
