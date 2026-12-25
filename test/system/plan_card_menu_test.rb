# frozen_string_literal: true

require "application_system_test_case"

# V4 dropped the plan rail overflow menu. Multi-plan focus uses HUD links;
# destination rename is via the goal menu → Edit name.
class PlanCardMenuTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    allow_extra_climbs!(@user)
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20,
      route_mission: true
    )
    @user.update!(support_milestones_shown: [ User::ADVENTURE_GUIDE_KEY ], character: "fox", mountain_trail_tour_ack: 7)
    @journey = @user.reload.primary_focused_journey
    @goal = @user.strategy_goals.for_kind("goal").roots.first
    @plan_a = @goal.children.create!(
      user: @user, life_area: @journey.life_area, life_journey: @journey,
      horizon: "plan", title: "Alpha Path", position: 0
    )
    @plan_b = @goal.children.create!(
      user: @user, life_area: @journey.life_area, life_journey: @journey,
      horizon: "plan", title: "Beta Path", position: 1
    )
    [ @plan_a, @plan_b ].each_with_index do |plan, idx|
      project = plan.children.create!(
        user: @user, life_area: @journey.life_area, life_journey: @journey,
        horizon: "project", title: "Camp #{idx}", position: 0
      )
      project_leaf = practice_leaf_for!(project)
      project_leaf.children.create!(
        user: @user, life_area: @journey.life_area, life_journey: @journey,
        horizon: "day", title: "Fight #{idx}", scheduled_on: Date.current, position: 0
      )
    end
  end

  test "HUD plan links switch focus between plans" do
    sign_in_and_visit_mountain!
    assert @journey.present?, "expected an onboarded journey"
    assert_no_selector ".lp-rpg-plan-rail"
    assert_no_selector ".lp-rpg-path__menu-btn"

    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__goal-menu:not([hidden])", wait: 3
    assert_selector ".lp-trail__peak-item--plan.is-active", text: /Alpha Path/
    assert_selector ".lp-trail__peak-item--plan", text: /Beta Path/

    find(".lp-trail__peak-item--plan", text: /Beta Path/).click
    assert_selector "#strategy-world", wait: 5
    assert_current_path life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan_b.id), wait: 5
    assert_includes page.current_url, "plan_id=#{@plan_b.id}"
    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__goal-menu:not([hidden])", wait: 3
    assert_selector ".lp-trail__peak-item--plan.is-active", text: /Beta Path/, wait: 5
    assert_no_selector ".lp-trail__peak-item--plan.is-active", text: /Alpha Path/
  end

  test "goal menu Edit name saves on Enter" do
    sign_in_and_visit_mountain!

    assert_selector ".lp-trail__goal-title", text: /Ship LifePoints/i, wait: 5
    assert_no_selector "dialog#destination-edit-#{@goal.id}", visible: :all

    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__goal-menu:not([hidden])", wait: 3
    click_button "Edit name"

    input = find(".lp-trail__goal-title-input", wait: 3)
    input.set("Renamed Destination")
    input.send_keys(:enter)

    assert_selector ".lp-trail__goal-title", text: /Renamed Destination/i, wait: 10
    assert_equal "Renamed Destination", @goal.reload.title
  end

  test "goal menu closes on outside tap" do
    sign_in_and_visit_mountain!

    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__goal-menu:not([hidden])", wait: 3

    page.execute_script(<<~JS)
      const photo = document.querySelector("#mountain-trail .lp-trail__photo--day, #mountain-trail .lp-trail__photo");
      if (!photo) throw new Error("expected mountain trail photo");
      const rect = photo.getBoundingClientRect();
      const x = rect.left + rect.width / 2;
      const y = rect.top + Math.min(rect.height * 0.8, Math.max(rect.height - 1, 0));
      const target = document.elementFromPoint(x, y) || photo;
      target.dispatchEvent(new PointerEvent("pointerdown", { bubbles: true, clientX: x, clientY: y }));
      target.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, clientX: x, clientY: y }));
    JS

    assert_selector "#mountain-trail", wait: 3
    assert page.evaluate_script("document.querySelector('.lp-trail__goal-menu').hidden")
  end

  test "V4 has no plan card delete menu; HUD plans and delete goal remain" do
    sign_in_and_visit_mountain!
    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__peak-item--plan.is-active", text: /Alpha Path/, wait: 5
    assert_selector ".lp-trail__peak-item--plan", text: /Beta Path/
    assert_no_selector ".lp-rpg-path__menu"
    assert_no_selector ".lp-rpg-path__menu-item.is-danger"
    assert_no_selector "dialog#destination-edit-#{@goal.id}", visible: :all
    assert_selector ".lp-trail__peak-item", text: /Delete goal/i, visible: :all
    assert StrategyGoal.exists?(@plan_a.id)
    assert StrategyGoal.exists?(@plan_b.id)
  end

  test "deleting a goal asks in our own window and Keep it changes nothing" do
    sign_in_and_visit_mountain!
    find(".lp-trail__summit-banner").click
    assert_selector ".lp-trail__peak-item.is-danger", wait: 5

    ask_to_delete_goal!
    assert_selector ".lp-ask-first .lp-ask-number__question", text: @goal.title
    assert_text "Your wins stay yours."
    click_button "Keep it"
    assert_no_selector ".lp-ask-first", wait: 5
    assert StrategyGoal.exists?(@goal.id)

    ask_to_delete_goal!
    within(".lp-ask-first") { click_button "Delete goal" }
    assert_no_selector ".lp-ask-first", wait: 5
    assert_no_selector "[action='#{strategy_goal_path(@goal)}']", visible: :all, wait: 10
    assert_not StrategyGoal.exists?(@goal.id)
  end

  test "a deleted camp leaves the mountain and Undo brings it back with its battle" do
    camp = @plan_a.children.for_kind("project").first
    sign_in_and_visit_mountain!
    visit life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan_a.id, open_camp: camp.id)
    assert_selector ".lp-trail-sheet.is-open", wait: 5

    page.execute_script("document.querySelector('#trail-sheet-menu-#{camp.id} .is-danger').click()")
    assert_selector ".lp-ask-first[open]", wait: 5
    wait_until_still!(".lp-ask-first")
    within(".lp-ask-first") { click_button "Delete" }

    assert_selector "#trail-map-toast .lp-toast", text: "is deleted", wait: 10
    assert_no_selector "#trail-camp-#{camp.id}"
    assert_no_selector ".lp-trail-sheet.is-open"

    page.execute_script("document.querySelector('#trail-map-toast .lp-toast__undo').click()")
    assert_selector "#trail-camps .lp-trail-camp", visible: :all, wait: 10
    assert_no_selector "#trail-map-toast .lp-toast"
    restored = @plan_a.children.for_kind("project").find_by!(title: "Camp 0")
    assert_selector "#trail-sheet-camp-#{restored.id} .lp-trail-battles__name", text: "Fight 0", visible: :all, wait: 5
  end

  private

  def ask_to_delete_goal!
    page.execute_script("document.querySelector('.lp-trail__peak-item.is-danger').click()")
    assert_selector ".lp-ask-first[open]", wait: 5
    wait_until_still!(".lp-ask-first")
  end

  def sign_in_and_visit_mountain!
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 8
    visit life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan_a.id)
    assert_selector "#strategy-world.lp-rpg.is-v4-phone", wait: 10
    assert_selector "#mountain-trail.lp-trail.is-v4", wait: 10
  end
end
