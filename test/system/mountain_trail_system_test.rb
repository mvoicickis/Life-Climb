# frozen_string_literal: true

require "application_system_test_case"

class MountainTrailSystemTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    page.driver.browser.manage.window.resize_to(430, 900)
    Onboarding::Run.call(
      user: @user, area_key: "career", title: "Ship LifePoints",
      ideal_scene: "App live", current_reality: "Building", next_win: "Launch",
      today_mission: "Write tests", closer_percent: 20, route_mission: true
    )
    first_tip_milestones = User::FIRST_TIP_KEYS.map { |key| "first_tip_#{key}" }
    @user.update!(
      support_milestones_shown: [
        User::ADVENTURE_GUIDE_KEY,
        User::BASE_CAMP_INTRO_KEY,
        *first_tip_milestones
      ],
      character: "fox",
      mountain_trail_tour_ack: 7
    )
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    @goal = @user.strategy_goals.for_kind("goal").roots.first
    @plan = @goal.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "plan", title: "Main trail", position: 0
    )
    @project = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Base camp", position: 0,
      trail_x: 0.5, trail_y: 0.62, color_key: "teal"
    )
    @battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pitch the tent", scheduled_on: Date.current,
      position: 0, repeat: "daily"
    )
  end

  test "trail camps open battle sheet and hide holding" do
    holding_plan = @goal.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "plan", title: "Hold", position: 99, holding: true
    )
    holding_plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Secret hold", position: 0, holding: true
    )

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }

    assert_selector "#mountain-trail", wait: 5
    assert_selector "#trail-camp-#{@project.id}[aria-label='Base camp']", visible: :all
    assert_no_text "Secret hold"

    open_trail_camp_sheet!(@project)
    assert_selector "#trail-battle-#{@battle.id}", text: /Pitch the tent/, visible: :all
    assert_selector "#trail-battles-#{@project.id} form[action*='battle_win']", visible: :all

    # Next-action bar is in the trail scroll, after the photo.
    assert_selector ".lp-trail__scroll .lp-trail__dock .lp-trail-base-card"
    assert_no_selector ".lp-trail__mountain .lp-trail-today"
    position = page.evaluate_script("getComputedStyle(document.querySelector('.lp-trail-sheet.is-open')).position")
    assert_equal "fixed", position
  end

  test "FAB opens plant composer and camp tap opens sheet" do
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5

    assert_no_selector ".lp-trail-camp.is-dragging"
    assert_no_selector "#mountain-trail.is-relocating"
    assert_no_selector ".lp-trail-plant.is-open"

    find(".lp-dash-nav__fab").click
    assert_selector ".lp-trail-plant.is-open", wait: 5
    # The page slides in. A click on a moving button can miss it, so wait until it stands still.
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      const slides = document.querySelector(".lp-trail-plant").getAnimations()
      Promise.allSettled(slides.map((slide) => slide.finished)).then(() => done(true))
    JS

    find(".lp-trail-plant__cancel").click
    assert_no_selector ".lp-trail-plant.is-open"

    open_trail_camp_sheet!(@project)
    assert_selector ".lp-trail-sheet.is-open", visible: :all
  end

  test "camp sheet can move an open battle up" do
    @battle.update!(repeat: "none")
    later = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pack the bags", scheduled_on: Date.current, position: 1
    )

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5
    assert_selector "#trail-camp-#{@project.id}", visible: :all
    assert_selector ".lp-trail-camp__status", text: /battles? ready/i, visible: :all

    open_trail_camp_sheet!(@project)
    assert_selector "#trail-battles-list-#{@project.id} .lp-trail-battles__row.is-open",
                    count: 2, visible: :all, wait: 5

    move_up = I18n.t("strategy.rpg.trail.battle_move_up")
    open_kebab_in!("#trail-battle-#{later.id}")
    within("#trail-battle-#{later.id} .lp-trail-battles__kebab-menu", visible: :all) { click_button move_up }
    assert_selector "#trail-battles-#{@project.id} .lp-trail-battles__list li:first-child", text: /Pack the bags/, visible: :all, wait: 5
  end

  test "base camp can add a quantity habit in basics" do
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector ".lp-trail-base-card", wait: 5

    # The Next card floats over the photo on short screens, so bring the sign to the middle first.
    scroll_to find(".lp-trail-base-sign"), align: :center
    find(".lp-trail-base-sign").click
    assert_selector "#trail-base-sheet:not([hidden])", visible: :all, wait: 5

    within("#trail-base-sheet") do
      fill_in placeholder: I18n.t("strategy.rpg.trail.base_camp.add_placeholder"), with: "Read"
      find("label.is-qty").click
      click_button I18n.t("strategy.rpg.trail.base_camp.add_habit")
    end

    assert_selector "#trail-base-sheet", text: /Read/, visible: :all, wait: 5
    assert_selector "#trail-base-sheet .lp-trail-battles__basics-add", visible: :all, wait: 5
    assert_no_selector "#trail-base-sheet", text: /0 pages/i, visible: :all
  end

  test "winning a camp battle swaps the row and keeps the sheet open" do
    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5

    open_trail_camp_sheet!(@project)
    assert_selector "#trail-battle-#{@battle.id} form[action*='battle_win']", visible: :all
    within("#trail-battle-#{@battle.id}") { find(".lp-trail-battles__tick").click }

    assert_selector "#trail-battle-#{@battle.id}.is-won", visible: :all, wait: 5
    assert_selector ".lp-trail-sheet.is-open", visible: :all
    assert_selector "#trail-battle-#{@battle.id}", text: /Pitch the tent/, visible: :all
    assert_no_selector "dialog#trail-battle-number[open]", visible: :all
  end

  test "winning a daily camp battle shows done row without full page navigation" do
    @battle.update!(repeat: "daily")
    Strategy::CascadeToDaily.call(user: @user, life_area: @area, from: Date.current, to: Date.current + 1.day)

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5

    open_trail_camp_sheet!(@project)
    within("#trail-battle-#{@battle.id}") { find(".lp-trail-battles__tick").click }

    assert_selector "#trail-battle-#{@battle.id}.is-won", visible: :all, wait: 5
    assert_selector ".lp-trail-sheet.is-open", visible: :all
    assert_nil @battle.reload.completed_at
    assert @battle.repeat_daily?
  end

  test "base camp kebab opens edit sheet and scrim tap closes without saving" do
    habit = @user.habits.create!(
      name: "One German lesson",
      unit: "times",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: false,
      life_journey_id: @journey.id
    )
    edit_sheet_id = ActionView::RecordIdentifier.dom_id(habit, :edit_sheet)

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5
    assert_selector ".lp-trail-base-card", wait: 5

    # The Next card floats over the photo on short screens, so bring the sign to the middle first.
    scroll_to find(".lp-trail-base-sign"), align: :center
    find(".lp-trail-base-sign").click
    assert_selector "#trail-base-sheet:not([hidden])", visible: :all, wait: 5
    open_kebab_in!("#trail-base-habit-#{habit.id}")
    assert_selector "body > ##{edit_sheet_id}", visible: :all, wait: 5

    scrim = find("body > .lp-dash-habit__scrim", visible: :all)
    page.driver.browser.action.move_to(scrim.native, 20, 20).click.perform
    assert_no_selector "body > ##{edit_sheet_id}", visible: :all, wait: 3
    assert_selector "#trail-base-habit-#{habit.id}", text: "One German lesson", visible: :all
    assert_equal "One German lesson", habit.reload.name
  end

  test "base camp edit basic saves name and leaves no portaled scrim in body" do
    page.driver.browser.manage.window.resize_to(360, 800)
    habit = @user.habits.create!(
      name: "Pages read",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: true,
      quick_add_amount: 10,
      life_journey_id: @journey.id
    )
    edit_sheet_id = ActionView::RecordIdentifier.dom_id(habit, :edit_sheet)

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5
    # The Next card floats over the photo on short screens, so bring the sign to the middle first.
    scroll_to find(".lp-trail-base-sign"), align: :center
    find(".lp-trail-base-sign").click
    assert_selector "#trail-base-sheet:not([hidden])", visible: :all, wait: 5

    open_kebab_in!("#trail-base-habit-#{habit.id}")
    assert_selector "body > ##{edit_sheet_id}", visible: :all, wait: 5

    within("##{edit_sheet_id}") do
      find("textarea.lp-basic-edit__name-area").fill_in with: "Deep read", fill_options: { clear: :backspace }
      find(".lp-basic-sheet__done").click
    end

    assert_selector "#trail-base-habit-#{habit.id} .lp-trail-battles__name", text: "Deep read", visible: :all, wait: 10
    assert_equal 0, page.evaluate_script("document.querySelectorAll('body > .lp-dash-habit__scrim').length")
    assert_equal 0, page.evaluate_script("document.querySelectorAll('body > .lp-dash-habit__sheet--basic-edit').length")
    assert_equal "Deep read", habit.reload.name
  end

  test "camp sheet composer sits close to battle list at 360px with one battle" do
    page.driver.browser.manage.window.resize_to(360, 800)

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5

    open_trail_camp_sheet!(@project)

    metrics = page.evaluate_script(<<~JS)
      (() => {
        const root = document.querySelector("#trail-battles-#{@project.id}");
        const anchor = root?.querySelector(".lp-trail-battles__list li:last-child")
          || root?.querySelector(".lp-trail-battles__composer-trigger");
        const composer = root?.querySelector(".lp-trail-battles__composer");
        const menuBtn = document.querySelector("#trail-sheet-menu-#{@project.id} .lp-trail-sheet__menu-btn");
        if (!anchor || !composer || !menuBtn) return null;
        const menuRect = menuBtn.getBoundingClientRect();
        return {
          gap: Math.round(composer.getBoundingClientRect().top - anchor.getBoundingClientRect().bottom),
          menuH: Math.round(menuRect.height)
        };
      })()
    JS

    assert metrics, "expected battle list, composer, and header menu in camp sheet"
    assert_operator metrics["gap"], :<=, 48, "expected composer near battle list, gap was #{metrics['gap']}px"
    assert_equal 44, metrics["menuH"]
  end

  test "camp sheet long list keeps last battle above sticky composer at 360px" do
    page.driver.browser.manage.window.resize_to(360, 800)

    14.times do |i|
      @project.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "day", title: "Battle #{i + 2}", scheduled_on: Date.current, position: i + 1
      )
    end

    visit new_session_path
    fill_in "Email", with: @user.email_address
    fill_in "Password", with: "password12345"
    click_button "Sign in"
    assert_selector ".lp-dash-nav", wait: 5
    within(".lp-dash-nav") { click_link "Mountain" }
    assert_selector "#mountain-trail", wait: 5

    open_trail_camp_sheet!(@project)

    overlap = page.evaluate_script(<<~JS)
      (() => {
        const body = document.querySelector(".lp-trail-sheet__body");
        const list = document.querySelector("#trail-battles-list-#{@project.id}");
        const lastRow = list?.querySelector("li:last-child");
        const composer = document.querySelector("#trail-battles-#{@project.id} .lp-trail-battles__composer");
        if (!body || !lastRow || !composer) return null;

        body.scrollTop = body.scrollHeight;
        return Math.round(composer.getBoundingClientRect().top - lastRow.getBoundingClientRect().bottom);
      })()
    JS

    assert overlap, "expected camp sheet body, last battle row, and composer"
    assert_operator overlap, :>=, 0,
      "expected composer below last battle when scrolled, gap was #{overlap}px"
  end

  private

  def open_kebab_in!(row_selector)
    assert_selector "#{row_selector} [data-controller~='tcard-menu']", wait: 5
    btn_selector = "#{row_selector} .lp-trail-battles__kebab-btn"
    open_selector = "#{row_selector} .lp-trail-battles__kebab[open]"

    find(btn_selector, visible: :all).click
    unless page.has_css?(open_selector, wait: 3)
      find(btn_selector, visible: :all).click
    end
    assert_selector open_selector, wait: 5
  end
end
