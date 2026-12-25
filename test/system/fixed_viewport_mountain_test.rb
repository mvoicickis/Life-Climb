# frozen_string_literal: true

require "application_system_test_case"

class FixedViewportMountainSystemTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    page.driver.browser.manage.window.resize_to(390, 568)

    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Ship the MVP",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Design battle card",
      closer_percent: 40,
      route_mission: true
    )
    @user.update!(support_milestones_shown: [ User::ADVENTURE_GUIDE_KEY ], character: "fox")
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    @goal = @user.strategy_goals.for_kind("goal").roots.first
    @plan = @goal.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "plan", title: "MVP path", position: 0
    )
    camps = [
      "Authentication",
      "Daily battles",
      "Dashboard",
      "Notifications"
    ].each_with_index.map do |title, i|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: title, position: i
      )
    end
    @leaf = practice_leaf_for!(camps[1])
    host = Strategy::EnsureFolderQuest.call(folder: @leaf)
    host.practice_tasks.create!(
      user: @user, title: "Design battle card", position: 0
    )
    @current = @leaf
    @daily_battles = camps[1]
  end

  test "short phone keeps the project list in the planning viewport" do
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5

    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#strategy-world", wait: 5

    visit life_journey_path(@journey.reload, goal_id: @goal.id, plan_id: @plan.id, focus_id: @current.id)
    assert_selector "#strategy-world.lp-rpg.is-focus-phase.is-v4-phone", wait: 5
    assert_no_selector ".lp-first-climb-shell"

    assert_selector ".lp-rpg__stage.is-planning", visible: :all
    assert_selector ".lp-rpg__stage-trail", visible: :all
    assert_selector "#mountain-trail.lp-trail.is-v4", visible: :all
    assert_no_selector ".lp-rpg-sheet.is-quest-space"
    assert_no_selector ".lp-rpg__stage-battle"
    assert_no_selector ".lp-rpg-breadcrumbs"
    camps = @plan.children.for_kind("project").order(:position).to_a
    # The bright tent is the camp of the "Next" card: the first camp that has a battle to win.
    assert_selector "#trail-dock [data-camp-id='#{camps[1].id}']", visible: :all, wait: 5
    assert_selector "#trail-map-camps #trail-camp-#{camps[1].id}.is-current[aria-label='Daily battles']", visible: :all, wait: 5
    assert_selector "#trail-map-camps .lp-trail-camp.is-current", visible: :all, count: 1
    assert_selector "#trail-camp-#{camps[0].id} .lp-trail-camp__caption", visible: :all, wait: 5
    assert_selector "#trail-map-camps #trail-camp-#{camps[0].id}.is-locked:not(.is-fogged)", visible: :all, wait: 5
    assert_no_selector ".trail-terrace"
    assert_no_selector "#terrace-sheet-range-4"
    assert_selector "#trail-map-camps .lp-trail-camp", visible: :all, count: 4, wait: 5
    title_metrics = page.evaluate_script(<<~JS)
      (() => {
        const banner = document.querySelector(".lp-trail__summit-banner");
        const title = banner?.querySelector(".lp-trail__goal-title");
        if (!banner || !title) return { ok: false };
        const br = banner.getBoundingClientRect();
        return {
          ok: true,
          w: br.width,
          h: br.height,
          text: (title.textContent || "").trim()
        };
      })()
    JS
    assert title_metrics["ok"], "Summit banner missing: #{title_metrics.inspect}"
    assert_match(/Ship the MVP/i, title_metrics["text"])
    assert_operator title_metrics["w"], :>=, 80,
                    "Summit pennant too narrow at 568px: #{title_metrics.inspect}"
    assert_operator title_metrics["h"], :>=, 36,
                    "Summit pennant collapsed at 568px: #{title_metrics.inspect}"
    assert_selector "#trail-camp-#{@daily_battles.id}", visible: :all, wait: 5
    assert_equal "Daily battles", find("#trail-camp-#{@daily_battles.id}", visible: :all)["aria-label"]
    assert_no_selector "#trail-camp-#{@daily_battles.id}.is-fogged", visible: :all
    assert_no_selector ".lp-rpg-camp-switch"
    assert_no_selector ".lp-rpg-stat.is-mountain"
    assert_no_text(/you are here · \d+%/i)
    assert_no_selector ".lp-rpg-section-head"
    # Battle win lives in the V4 camp sheet, not the old stage battle pane.
    assert_selector "#trail-sheet-body form[action*='battle_win']", visible: :all
    assert_no_selector ".lp-rpg__stage-battle form[action*='battle_win']"

    open_project_objectives(@current)
    within("dialog#section-objectives-#{@current.id}") do
      assert_selector ".lp-climb-path__quest-title", text: /Daily battles/i
      assert_selector ".lp-qs-obj__text[value='Design battle card']", visible: :all, wait: 5
      assert_selector ".lp-climb-path__quest-add-input", visible: :all
    end

    FileUtils.mkdir_p("/opt/cursor/artifacts/screenshots")
    page.save_screenshot("/opt/cursor/artifacts/screenshots/practice-category-focus-568px.png")

    assert_no_selector ".lp-rpg-camp-folder__cta", text: /Begin Today's Battles/i
    assert_no_selector ".lp-rpg-practice-add", text: /Prepare New Quest/i
    page.save_screenshot("/opt/cursor/artifacts/screenshots/practice-category-focus-cta-568px.png")

    metrics = page.evaluate_script(<<~JS)
      (() => {
        const root = document.querySelector('.lp-rpg.is-focus-phase');
        const trail = document.querySelector('.lp-rpg__stage-trail, .lp-rpg__stage-sections');
        const stage = document.querySelector('.lp-rpg__stage.is-planning');
        const chrome = document.querySelector('.lp-rpg__chrome-top, .lp-trail-hud, .lp-trail__summit');
        const stats = document.querySelector('.lp-rpg__chrome-bottom, .lp-rpg-stats');
        const visible = Array.from(document.querySelectorAll('.lp-trail-camp')).filter((el) => {
          const r = el.getBoundingClientRect();
          return r.width > 8 && r.height > 8 && r.right > 0 && r.left < window.innerWidth;
        }).length;
        const rootStyle = root ? getComputedStyle(root) : null;
        const htmlStyle = getComputedStyle(document.documentElement);
        return {
          visible,
          innerHeight: window.innerHeight,
          rootOverflow: rootStyle ? rootStyle.overflowY || rootStyle.overflow : '',
          htmlOverflow: htmlStyle.overflowY || htmlStyle.overflow,
          bodyOverflow: getComputedStyle(document.body).overflowY || getComputedStyle(document.body).overflow,
          trailH: trail ? Math.round(trail.getBoundingClientRect().height) : 0,
          stageH: stage ? Math.round(stage.getBoundingClientRect().height) : 0,
          statsPresent: !!stats,
          hasChrome: !!chrome
        };
      })()
    JS
    assert_operator metrics["visible"], :>=, 1
    assert_operator metrics["trailH"], :>=, 28, "climb path trail too short at 568px: #{metrics.inspect}"
    assert_operator metrics["stageH"], :>=, 88, "planning stage too short at 568px: #{metrics.inspect}"
    assert_includes %w[hidden clip], metrics["rootOverflow"]
    assert_includes %w[hidden clip], metrics["htmlOverflow"]
    assert_includes %w[hidden clip], metrics["bodyOverflow"]
    assert_equal false, metrics["statsPresent"], "bottom XP/streak/glow strip should be gone: #{metrics.inspect}"
    assert metrics["hasChrome"], "expected summit banner or trail HUD chrome: #{metrics.inspect}"

    assert File.exist?("/opt/cursor/artifacts/screenshots/practice-category-focus-568px.png")
    assert File.exist?("/opt/cursor/artifacts/screenshots/practice-category-focus-cta-568px.png")
  end
end
