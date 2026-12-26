# frozen_string_literal: true

require "test_helper"

class MountainTrailTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    allow_extra_climbs!(@user)
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20
    )
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      horizon: "goal", title: "Trail summit"
    }
    @goal = @user.strategy_goals.for_kind("goal").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      parent_id: @goal.id, horizon: "plan", title: "Main path"
    }
    @plan = @user.strategy_goals.for_kind("plan").last
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id,
      parent_id: @plan.id, horizon: "project", title: "Base camp",
      color_key: "teal", trail_x: 0.48, trail_y: 0.72
    }
    @project = @user.strategy_goals.for_kind("project").last
  end

  test "map tents use css markup not webp images" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-map-camps .lp-trail-camp.is-map-tent .lp-trail-camp__tent[style*='camp_tent_blue']", minimum: 1
    assert_select "#trail-map-camps img.lp-trail-camp__tent-img", count: 0
    assert_select "#trail-map-camps img.lp-trail-camp__fire", count: 0
    assert_select "#trail-map-camps .lp-trail-camp.is-current .lp-trail-camp__ring", minimum: 1
    assert_select "#trail-map-camps .lp-trail-camp.is-current .lp-trail-camp__fire", minimum: 1
  end

  test "a single camp has the Camps map and its page with a next step" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-camp-#{@project.id}.is-map-tent .lp-trail-camp__tent"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__tent"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__tent-img", count: 0
    assert_select "#trail-camp-#{@project.id} img.lp-trail-camp__fire", count: 0
    assert_includes response.body, "var(--lp-picker-blue)"
    assert_select ".lp-trail-arrange-entry", count: 0
    assert_select ".lp-trail__goal-menu button[data-action*='openArrangeCamps']", text: /Your camps/
    assert_select "button#trail-camps-sign[data-action*='openArrangeCamps']", text: /Camps/
    assert_select "#trail-arrange-camps[hidden]" do
      assert_select ".lp-trail-arrange-row", count: 1
      assert_select ".lp-trail-arrange-row__place", text: /\AYou are here/
      assert_select ".lp-pointer-reorder__handle", count: 0
      assert_select ".lp-trail-arrange-next[data-action*='openPlantFromArrange']", text: /Plan your next camp/
      assert_select ".lp-trail-arrange-add__btn", text: "+ Add a camp"
    end
  end

  test "two camps show arrange entry and overlay shell outside trail" do
    @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge lookout", position: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail-arrange-entry", count: 0
    assert_select ".lp-trail__goal-menu button[data-action*='openArrangeCamps']", text: /Your camps/
    assert_select "#trail-arrange-camps[data-controller*='arrange-camps']"
    assert_select "#trail-arrange-camps[hidden]"
    assert_select "#mountain-trail #trail-arrange-camps", count: 0
    assert_select "#strategy-world #trail-arrange-camps", count: 1
    assert_select ".lp-trail-arrange__hint", text: /drag to change the order/
    assert_select "#trail-arrange-camps .lp-pointer-reorder__handle", count: 2
    assert_select ".lp-trail-arrange-next", count: 0
    assert_select "#trail-arrange-camps[style*='mountain_trail_day'][style*='mountain_trail_night']"
  end

  test "the camps page lists open camps in order and keeps finished camps in their own row" do
    stage0 = @project
    stage0.update_columns(stage: 0, position: 0)
    stage0.complete!

    stage1_a = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge lookout", position: 1, stage: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber"
    )
    @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Summit push", position: 2, stage: 2,
      trail_x: 0.52, trail_y: 0.4, color_key: "teal"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success

    assert_select "#trail-arrange-camps .lp-trail-arrange-finished__summary", text: /1 camp finished/
    assert_select "#trail-arrange-camps .lp-trail-arrange-finished__title", text: stage0.title
    assert_select "#trail-arrange-camps .lp-pointer-reorder__row[data-camp-id=?]", stage0.id.to_s, count: 0

    assert_select "#trail-arrange-camps .lp-trail-arrange-row.is-here[data-camp-id='#{stage1_a.id}'][data-stage='1']"
    assert_select "#trail-arrange-camps .lp-trail-arrange-row.is-next[data-stage='2'] .lp-trail-arrange-row__place", text: "Next"
  end

  test "five open camps say where they come in the climb" do
    @project.update_columns(stage: 0, position: 0)
    4.times do |i|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: "Ridge #{i}", position: i + 1, stage: i + 1,
        trail_x: 0.5, trail_y: 0.55 - (i * 0.03), color_key: "amber"
      )
    end

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success

    places = css_select("#trail-arrange-camps .lp-trail-arrange-row__place").map { |node| node.text.strip }
    assert_match(/\AYou are here/, places.first)
    assert_equal %w[Next Later Later Later], places.drop(1)
  end

  test "goal menu keeps delete and reset photo without edit change photo or mark reached" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail__peak-item", text: /Edit name/i
    assert_select ".lp-trail__peak-item", text: /Edit Destination/i, count: 0
    assert_select ".lp-trail__peak-item", text: /Change photo/i, count: 0
    assert_select ".lp-trail__peak-item", text: /Mark destination reached/i, count: 0
    assert_select ".lp-trail__peak-item", text: /Delete goal/i
    assert_select ".lp-trail__peak-item", text: /Remove my photo/i, count: 0
    assert_select "dialog#destination-edit-#{@goal.id}", count: 0
    assert_select ".lp-trail__photo-drop", count: 0

    photo = fixture_file_upload("mountain_trail_default.jpg", "image/jpeg")
    patch life_journey_path(@journey), params: {
      mountain_photo_intent: "upload",
      life_journey: { mountain_photo: photo }
    }
    assert_redirected_to life_journey_path(@journey)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail__peak-item", text: /Remove my photo/i
    assert_select ".lp-trail.is-custom-mountain-photo"
    assert_select ".lp-trail__summit-glass-hud"
    assert_select ".lp-trail__summit-banner"
    assert_select ".lp-trail__goal-plaque", count: 0
    assert_select ".lp-trail-hud"
    assert_select ".lp-trail__summit", count: 0
    assert_select ".lp-trail__backlight"
    assert_select ".lp-trail__haze"
    assert_select ".lp-trail__warm"
    assert_select ".lp-trail__mist"
    assert_select ".lp-trail__embers"
    assert_select ".lp-trail__lightning"
    assert_select ".lp-trail__snow"
    assert_select ".lp-trail__ambient"
  end

  test "custom mountain photo shows centred glass HUD goal control without on-trail summit" do
    photo = fixture_file_upload("mountain_trail_default.jpg", "image/jpeg")
    patch life_journey_path(@journey), params: {
      mountain_photo_intent: "upload",
      life_journey: { mountain_photo: photo }
    }
    assert_redirected_to life_journey_path(@journey)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail.is-custom-mountain-photo"
    assert_select ".lp-trail-hud"
    assert_select ".lp-trail__summit-glass-hud"
    assert_select ".lp-trail__summit-banner"
    assert_select ".lp-trail__goal-title", text: /Trail summit/i
    assert_select ".lp-trail__summit", count: 0
    assert_select ".lp-trail__summit-pole", count: 0
    assert_select ".lp-trail__goal-plaque", count: 0
  end

  test "map trail renders mountain world and dock anchor with dock" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-mountain-world"
    assert_select "#trail-dock-anchor #trail-dock"
    assert_select "#trail-map-camps"
  end

  test "default mountain photo shows summit glass banner without top plaque" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail__summit-banner"
    assert_select ".lp-trail__goal-title", text: /Trail summit/i
    assert_select ".lp-trail__summit-pole", count: 0
    assert_select ".lp-trail__goal-plaque", count: 0
    assert_select ".lp-trail-hud", count: 0
  end

  test "tour step 4 hides Got it and keeps Skip tour" do
    refute @journey.onboarding_v3?
    @user.update!(mountain_trail_tour_ack: 0)
    @project.children.create!(
      user: @user,
      life_area: @area,
      life_journey: @journey,
      horizon: "day",
      title: "Write the pitch",
      scheduled_on: Date.current,
      position: 0
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail-coach"
    assert_select ".lp-trail-coach__ack[hidden]", count: 1
    assert_select ".lp-trail-coach__ack:not([hidden])", count: 0
    assert_select ".lp-trail-coach__skip", text: I18n.t("strategy.rpg.trail.coach.skip")
  end

  test "mountain show renders V4 trail canvas with camps and hides holding" do
    holding_plan = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @goal,
      horizon: "plan", title: "Hold", position: 99, holding: true
    )
    holding = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: holding_plan,
      horizon: "project", title: "Secret hold", position: 0, holding: true
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#mountain-trail.lp-trail.is-v4.is-builtin-mountain-photos"
    assert_select "#mountain-trail.lp-trail.is-terraced", count: 0
    assert_select "#trail-map-camps"
    assert_select "#trail-camps"
    assert_select "#trail-stages", count: 0
    assert_select "#trail-camp-#{@project.id}[aria-label=?]", "Base camp"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__tent"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__tent-img", count: 0
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__status", count: 0
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__sign", count: 0
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__post", count: 0
    assert_select "#trail-camp-#{holding.id}", count: 0
    assert_select ".lp-trail-hud", count: 0
    assert_select ".lp-trail-segments", count: 0
    assert_select ".lp-trail__stars", count: 0
    assert_select ".lp-trail__footprints", count: 0
    assert_select "#trail-climber", count: 0
    assert_select ".lp-trail-camp__quick", count: 0
    assert_select ".lp-trail-camp__leader", count: 0
    assert_select ".lp-trail__summit"
    assert_select ".lp-trail__summit-banner"
    assert_select ".lp-trail__goal-plaque", count: 0
    assert_select ".lp-trail__goal-title"
    assert_select ".lp-trail__backlight", count: 0
    assert_select ".lp-trail__haze", count: 0
    assert_select ".lp-trail__warm", count: 0
    assert_select ".lp-trail__snow", count: 0
    assert_select ".lp-trail__ambient", count: 0
    assert_select ".lp-trail__mist", count: 0
    assert_select ".lp-trail__embers", count: 0
    assert_select ".lp-trail__lightning", count: 0
    assert_select ".lp-trail-coach"
    assert_select ".lp-dash-nav.is-v4 .lp-dash-nav__fab"
    assert_select ".lp-rpg-scenic", count: 0
    assert_match(/mountain_trail_day|mountain_trail_night|mountain_photo/, response.body)
  end

  test "six camps show one flag and three tents with map sign camps ahead" do
    @plan.children.for_kind("project").destroy_all
    camps = 6.times.map do |index|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: "Camp #{index + 1}", position: index, stage: index
      )
    end
    camps[0].complete!

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-map-camps #trail-camp-#{camps[0].id}.is-done[aria-label=?]", "Camp 1, Finished"
    assert_select "#trail-camp-#{camps[0].id} .lp-camp-flag"
    assert_select "#trail-camp-#{camps[0].id} .lp-trail-camp__tent", count: 0
    assert_select "#trail-camp-finish-#{camps[0].id} [data-trail-camp-finish-target='settledCard']"
    assert_select "template#trail-camp-flag"
    assert_select ".lp-trail-camps-sign__count", text: "5"
    assert_select "#trail-map-camps #trail-camp-#{camps[1].id}.is-current"
    assert_select "#trail-map-camps #trail-camp-#{camps[2].id}.is-locked:not(.is-fogged)"
    assert_select "#trail-map-camps #trail-camp-#{camps[2].id}[data-action*='trail-camp-sheet#open']"
    assert_select "#trail-map-camps #trail-camp-#{camps[3].id}.is-locked:not(.is-fogged)"
    assert_select "#trail-map-camps #trail-camp-#{camps[4].id}", count: 0
    assert_select "#trail-map-camps #trail-camp-#{camps[5].id}", count: 0
    assert_select "#trail-map-camps .lp-trail-camp", count: 4
    assert_select "#trail-camps-sign[aria-label*='4 camps ahead']"
    assert_select "#trail-camps-sign[aria-label*='1 camp finished']"
    assert_select ".lp-trail-more", count: 0
    assert_select ".lp-trail__summit"
    assert_select ".trail-terrace", count: 0
    assert_select "#trail-camps-fallback", count: 0
  end

  test "four camps on path show map sign with camps ahead count" do
    @plan.children.for_kind("project").destroy_all
    4.times do |index|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: "Camp #{index + 1}", position: index, stage: index
      )
    end

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-map-camps .lp-trail-camp", count: 4
    assert_select "#trail-camps-sign[aria-label*='3 camps ahead']"
    assert_select ".lp-trail-more", count: 0
  end

  test "plant add fourth camp fits on the map with the other three" do
    [ "Beta", "Gamma" ].each_with_index do |title, index|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: title, position: index + 1, stage: 0
      )
    end

    post strategy_goals_path, params: {
      life_area_id: @area.id,
      life_journey_id: @journey.id,
      parent_id: @plan.id,
      horizon: "project",
      title: "Delta camp"
    }, as: :turbo_stream

    assert_response :success
    delta = @plan.reload.children.for_kind("project").find_by!(title: "Delta camp")
    beta = @plan.children.for_kind("project").find_by!(title: "Beta")
    gamma = @plan.children.for_kind("project").find_by!(title: "Gamma")
    trail = Strategy::Trail.for(plan: @plan, ensure_visible_id: delta.id)
    assert_equal [ @project.id, beta.id, gamma.id, delta.id ], trail.visible_nodes.map(&:id)

    assert_select "turbo-stream[action='replace'][target='trail-map-camps']" do
      assert_select "#trail-camp-#{delta.id}"
    end
    assert_select "#trail-camps-sign[aria-label*='3 camps ahead']"
    assert_select ".lp-trail-more", count: 0
  end

  test "weekly battle row shows weekday chip and omits every day from kebab" do
    weekly = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Guitar", scheduled_on: Date.current, position: 2,
      repeat: "weekly", repeat_weekdays: [ Date.current.wday, (Date.current.wday + 2) % 7 ]
    )
    chip = ApplicationController.helpers.mountain_trail_repeat_weekday_chip(weekly)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battle-#{weekly.id} .lp-trail-battles__body .lp-trail-battles__repeat-tag .lp-trail-battles__repeat-icon"
    assert_select "#trail-battle-#{weekly.id} .lp-trail-battles__repeat-label", text: chip[:label]
    assert_select "#trail-battle-#{weekly.id} .lp-trail-battles__kebab[data-controller='tcard-menu']"
    assert_select "#trail-battle-#{weekly.id} .lp-trail-battles__kebab-menu form input[name='repeat'][value='daily']",
                  count: 0
    assert_select "#trail-base-sheet [id^='trail-base-battle-']", count: 0
  end

  test "camp sheet daily battle stacks repeat tag below title with icon" do
    daily = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day",
      title: "Transfer spare change into savings every evening after dinner",
      scheduled_on: Date.current,
      position: 0,
      repeat: "daily"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battle-#{daily.id} .lp-trail-battles__body .lp-trail-battles__name",
                  text: daily.title
    assert_select "#trail-battle-#{daily.id} .lp-trail-battles__body .lp-trail-battles__repeat-tag .lp-trail-battles__repeat-icon"
    assert_select "#trail-battle-#{daily.id} .lp-trail-battles__repeat-label",
                  text: I18n.t("strategy.rpg.trail.every_day")
  end

  test "battle sheet includes daily toggle and checkbox rows" do
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pitch the tent", scheduled_on: Date.current, position: 0
    )
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Stretch", scheduled_on: Date.current, position: 1, repeat: "daily"
    )
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_no_match(/translation_missing/i, response.body)
    assert_select "#trail-base-sheet[data-trail-battles-need-days-value=?]",
                  I18n.t("strategy.rpg.trail.first_camp_reveal.need_days")
    hint_sel = "dialog#trail-battle-add [data-trail-battle-add-target='everyDayHint']"
    assert_select hint_sel, text: I18n.t("strategy.rpg.trail.every_day_hint_off")
    assert_select "#{hint_sel}[data-on-text=?]", I18n.t("strategy.rpg.trail.every_day_hint_on")
    assert_select "#{hint_sel}[data-off-text=?]", I18n.t("strategy.rpg.trail.every_day_hint_off")
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__tick"
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__kebab[data-controller='tcard-menu']"
    assert_select "#trail-battles-#{@project.id} form button.is-danger", text: /Delete battle/
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__composer-trigger"
    daily = @project.children.find_by!(repeat: "daily")
    assert_select "#trail-battle-#{daily.id} .lp-trail-battles__repeat-label",
                  text: I18n.t("strategy.rpg.trail.every_day")
    assert_select "#trail-battle-#{daily.id} .lp-trail-battles__kebab[data-controller='tcard-menu']"
    assert_select "#trail-base-sheet [id^='trail-base-battle-']", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__dock-spacer"
    assert_select "#trail-base-sheet .lp-trail-battles__composer.is-dock"
    assert_select "#trail-battles-#{@project.id} form.lp-trail-battles__add", count: 0
    assert_select "#trail-base-sheet input.lp-trail-battles__input[enterkeyhint='done']"
    assert_select "#trail-battles-#{@project.id} .lp-trail-plant__wheel", count: 0
  end

  test "planting quantified range project persists quantity_kind" do
    assert_difference -> { @plan.children.for_kind("project").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id, life_journey_id: @journey.id,
        parent_id: @plan.id, horizon: "project", title: "Sleep band",
        color_key: "blue", trail_x: 0.5, trail_y: 0.6,
        track_quantity: "1", quantity_kind: "range",
        range_min: "6", range_max: "8", unit: "hours"
      }
    end
    camp = @user.strategy_goals.for_kind("project").order(:id).last
    assert_equal "range", camp.quantity_kind
    assert_equal 6, camp.range_min.to_i
    assert_equal 8, camp.range_max.to_i
    assert camp.quantified?
  end

  test "mountain v4 phone includes cream tabs journey and today card hooks" do
    @user.habits.destroy_all
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pitch the tent", scheduled_on: Date.current,
      position: 0, repeat: "daily"
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-dash-nav.is-v4 a[href='#{life_points_path}']"
    assert_select ".lp-dash-nav.is-v4 a[href='#{dashboard_path}']"
    assert_select ".lp-trail__summit-banner"
    assert_select ".lp-trail__goal-plaque", count: 0
    assert_select ".lp-trail__goal-title"
    assert_select ".lp-trail.is-v4"
    assert_select ".lp-trail.is-terraced", count: 0
    assert_select ".lp-trail__mountain .lp-trail__dock", count: 0
    assert_select ".lp-trail__scroll #trail-dock-anchor #trail-dock .lp-trail-base-card"
    assert_select ".lp-trail__scroll .lp-trail__dock .lp-trail-base-card"
    assert_select "#mountain-trail > .lp-trail__dock", count: 0
    assert_select ".lp-trail-base-card.is-battle.is-busy"
    assert_select ".lp-trail-base-card.has-battle-tick"
    assert_select ".lp-trail-base-card__main[data-action*='openFromDock'][data-camp-id=?]", @project.id.to_s
    assert_select ".lp-trail-base-card.is-next-only"
    assert_select ".lp-trail-base-card__base-row", count: 0
    assert_select "#trail-mountain-world button#trail-base-sign[data-action*='openBase']", text: /#{I18n.t("strategy.rpg.trail.base_camp.kicker")}/
    assert_select "#trail-base-sign .lp-trail-base-sign__add", text: I18n.t("strategy.rpg.trail.base_camp.dock_add_pill")
    assert_select "#trail-base-sign .lp-trail-base-sign__done", count: 0
    assert_select ".lp-trail-base-card__title", text: "Pitch the tent"
    assert_select ".lp-trail-base-card__main > img.lp-trail-base-card__animal[src*='avatars/'][alt='']", count: 1
    assert_select ".lp-trail-base-card__kicker", text: /Next in/i
    assert_select ".lp-trail-base-card form[action*='battle_win'] input[name=source][value=camp_sheet]"
    assert_select ".lp-trail-base-card[data-action*='openBase']", count: 0
    assert_select "#trail-sheet-camp-base"
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__kind", count: 0
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__kebab"
    assert_select ".lp-trail-camp__shadow", minimum: 1
    assert_select ".lp-trail-sheet"
    assert_select ".lp-trail__plant-colors"
    assert_select ".lp-trail__plant-colors input[name='color_key']", count: 4
    assert_select ".lp-trail__plant-colors input[name='color_key'][value=green][checked]"
    assert_no_match %r{mountain_tent\.webp}, response.body
    assert_select ".lp-trail-plant__wheel", count: 0
    assert_select ".lp-trail-plant__hue-range", count: 0
    # Counting belongs to the battle, not to the camp.
    assert_select ".lp-trail-plant input[name='quantity_kind']", count: 0
    assert_select ".lp-trail-plant input[name='track_quantity']", count: 0
  end

  test "one add a battle page: just do it is picked, counting asks one question at a time" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "dialog#trail-battle-add", count: 1
    assert_select "dialog#trail-battle-add" do
      assert_select "input[name=battle_add_way][value=do][checked]"
      assert_select "input[name=battle_add_way][value=count]:not([checked])"
      assert_select "dialog.lp-ask-number:not([open]) [data-step]", count: 4
      assert_select "[data-step]:not([hidden])", count: 1
      assert_select "[data-step=unit]:not([hidden]) #trail-battle-add-unit"
      assert_select "[data-step=goal] button[data-answer]", count: 2
      kinds = css_select("[data-step=kind] button[data-answer]").map { |button| button["data-answer"] }
      assert_equal StrategyGoal::QUANTITY_GOALS.sort, kinds.sort
      assert_select "input[data-trail-battle-add-target=everyDay]:not([checked])"
    end
  end

  test "planting a quantified camp without a target still tracks the number" do
    assert_difference -> { @plan.children.for_kind("project").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id, life_journey_id: @journey.id,
        parent_id: @plan.id, horizon: "project", title: "Pages log",
        color_key: "green", trail_x: 0.5, trail_y: 0.6,
        track_quantity: "1", quantity_kind: "up", unit: "pages"
      }
    end
    camp = @user.strategy_goals.for_kind("project").find_by!(title: "Pages log")
    assert camp.quantified?
    assert_equal "up", camp.quantity_kind
    assert_equal "pages", camp.unit
    assert camp.target_amount.blank?
  end

  test "after planting, the Next card belongs to the new camp and opens its first battle" do
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: @plan.id,
      horizon: "project", title: "Ridge camp", color_key: "purple"
    }, as: :turbo_stream

    created = @plan.children.for_kind("project").find_by!(title: "Ridge camp")
    card = css_select("turbo-stream[target='trail-dock']").to_s
    assert_match(/Ridge camp.*Add your first battle/m, card)
    assert_match(/data-camp-id="#{created.id}"\s+data-add-battle="1"/, card)
    assert_match(/camp_tent_purple/, card)
    assert_operator response.body.index('target="trail-dock"'), :<, response.body.index('action="land_trail_camp"')
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test "planting a project via turbo stream appends a trail camp" do
    assert_difference -> { @plan.children.for_kind("project").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id,
        life_journey_id: @journey.id,
        parent_id: @plan.id,
        horizon: "project",
        title: "Ridge camp",
        trail_x: 0.52,
        trail_y: 0.44,
        color_key: "amber"
      }, as: :turbo_stream
    end
    assert_equal Mime[:turbo_stream].to_s, response.media_type
    created = @plan.children.for_kind("project").find_by!(title: "Ridge camp")
    assert_includes response.body, "trail-map-camps"
    assert_includes response.body, "trail-camp-#{created.id}"
    assert_includes response.body, 'action="land_trail_camp"'
    assert_includes response.body, 'target="mountain-trail"'
    assert_includes response.body, "camp-id=\"#{created.id}\""
    assert_equal @project.stage, created.stage
  end

  test "camp sheet lists day battles and win forms" do
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pack the tent", scheduled_on: Date.current, position: 0
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-sheet-camp-#{@project.id}"
    assert_select ".lp-trail-sheet__back"
    assert_select ".lp-trail-sheet__stage #trail-sheet-body"
    assert_select "#trail-battles-#{@project.id} #trail-battle-#{battle.id}", text: /Pack the tent/
    assert_select "#trail-battles-#{@project.id} form[action*='battle_win']"
    assert_select "#trail-battles-#{@project.id} input[name=source][value=camp_sheet]"
    assert_select "#trail-sheet-menu-#{@project.id}[data-controller='plan-card-menu']"
    assert_select "#trail-sheet-menu-#{@project.id} .lp-trail-sheet__menu-btn"
    assert_select "#trail-sheet-menu-#{@project.id} button[data-action*='trail-camp-sheet#editCamp']", text: /Edit/
    assert_select "#trail-sheet-menu-#{@project.id} button[data-action*='trail-camp-sheet#editCampDescription']", text: /Description/
    assert_select "#trail-sheet-menu-#{@project.id} form.lp-climb-path__menu-form[action=?]",
                  strategy_goal_manual_completion_path(@project)
    assert_select "#trail-sheet-menu-#{@project.id} form.lp-climb-path__menu-form[action=?]",
                  strategy_goal_path(@project)
    assert_select "#trail-camp-#{@project.id}.is-current .lp-trail-camp__tent"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__fire"
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__ring"
    assert_select "#trail-camp-#{@project.id} img.lp-trail-camp__fire", count: 0
    assert_select "#trail-camp-#{@project.id} .lp-trail-camp__title", text: /Base camp/
    markup = css_select("#trail-battles-#{@project.id}").first.to_s
    assert_includes markup, "lp-trail-battles__composer-trigger"
    assert_not_includes markup, "lp-trail-battles__camp-fold"
    header_index = response.body.index("lp-trail-sheet__title-row")
    battles_index = response.body.index("trail-battles-#{@project.id}")
    assert header_index, "expected camp sheet header menu row"
    assert battles_index, "expected camp battles panel"
    assert_operator header_index, :<, battles_index
  end

  test "idle state A shows start copy for empty camp" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_no_match(/translation_missing/i, response.body)
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__scroll.is-idle"
    assert_select ".lp-trail-camp-idle__title", text: I18n.t("strategy.rpg.trail.camp_idle.start_title")
    assert_select ".lp-trail-camp-idle__body", text: I18n.t("strategy.rpg.trail.camp_idle.start_body")
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__composer-trigger",
                  text: I18n.t("strategy.rpg.trail.camp_idle.start_button")
    assert_select "#trail-battle-suggestion-#{@project.id}", count: 0
    assert_select "#trail-battles-#{@project.id} input[name=seed_win]", count: 0
  end

  test "adding first battle from idle replaces camp battles frame" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success

    assert_difference -> { @project.children.for_kind("day").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id,
        life_journey_id: @journey.id,
        parent_id: @project.id,
        horizon: "day",
        scheduled_on: Date.current,
        repeat: "none",
        title: "First step"
      }, as: :turbo_stream
    end

    assert_response :success
    assert_match %(action="replace" target="trail-battles-#{@project.id}"), response.body
    assert_no_match %(action="append" target="trail-battles-list-#{@project.id}"), response.body
    assert_no_match "data-trail-battles-open-composer-on-connect-value=\"true\"", response.body
  end

  test "camp with a battle hides seed suggestion" do
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Existing fight", scheduled_on: Date.current, position: 0
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battle-suggestion-#{@project.id}", count: 0
    assert_select "#trail-sheet-menu-#{@project.id} .lp-trail-sheet__menu-btn"
  end

  test "idle state B shows won today copy when battles cleared" do
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Won fight", scheduled_on: Date.current, position: 0,
      repeat: "daily"
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)
    Battles::CompleteTodo.call(todo: todo, user: @user, session: {})

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__scroll.is-idle"
    assert_select ".lp-trail-camp-idle__pill-text", text: I18n.t("strategy.rpg.trail.camp_idle.won_pill")
    assert_select ".lp-trail-camp-idle__body", count: 0
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__composer-trigger",
                  text: I18n.t("strategy.rpg.trail.camp_idle.won_button")
    assert_select "#trail-battles-won-strip-#{@project.id}"
  end

  test "idle state C shows keep climbing copy on off-day weekly battle" do
    off_day = (Date.current.wday + 1) % 7
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Off-day weekly", scheduled_on: Date.current,
      repeat: "weekly", repeat_weekdays: [ off_day ], position: 0
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__scroll.is-idle"
    assert_select ".lp-trail-camp-idle__title", text: I18n.t("strategy.rpg.trail.camp_idle.keep_title")
    assert_select ".lp-trail-camp-idle__body", text: I18n.t("strategy.rpg.trail.camp_idle.keep_body")
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__composer-trigger",
                  text: I18n.t("strategy.rpg.trail.camp_idle.keep_button")
  end

  test "winning last camp sheet battle replaces battles frame with finish composer and card" do
    warmup = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Prior win", scheduled_on: Date.current - 1.day, position: 99
    )
    warmup_todo = Strategy::CascadeToDaily.sync_goal!(user: @user, goal: warmup)
    Battles::CompleteTodo.call(todo: warmup_todo, user: @user, session: {})

    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Last open fight", scheduled_on: Date.current, position: 0
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)

    post battle_win_path(battle), params: { source: "camp_sheet" }, as: :turbo_stream

    assert_response :success
    assert_match %(action="replace" target="trail-battles-#{@project.id}"), response.body
    assert_match "is-finish-composer", response.body
    assert_match I18n.t("strategy.rpg.trail.finish_camp_card.title"), response.body
    assert_match %(action="replace" target="trail-camp-finish-#{@project.id}"), response.body
  end

  test "battle won toast host sits below camp sheet header" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail-sheet__panel #trail-toast-host.lp-trail-toast-host"
    header_index = response.body.index("lp-trail-sheet__header")
    toast_index = response.body.index('id="trail-toast-host"')
    body_index = response.body.index('id="trail-sheet-body"')
    assert header_index, "expected camp sheet header"
    assert toast_index, "expected trail toast host"
    assert body_index, "expected camp sheet body"
    assert_operator header_index, :<, toast_index
    assert_operator toast_index, :<, body_index
  end

  test "camp sheet does not show project check panel" do
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pack the tent", scheduled_on: Date.current, position: 0
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    todo = @user.daily_todos.for_day(Date.current).find_by!(strategy_goal_id: battle.id)

    post complete_daily_todo_path(todo)
    assert_redirected_to dashboard_path

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__camp-check", count: 0
    assert_select "#trail-battles-#{@project.id} .lp-dash-project-check", count: 0
  end

  test "camp description renders on tent data attribute and sheet subtitle target" do
    @project.update!(description: "Daily strength work")

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-camp-#{@project.id}[data-camp-description=?]", "Daily strength work"
    assert_select ".lp-trail-sheet__subtitle[data-trail-camp-sheet-target='subtitle'][hidden]"
    assert_select ".lp-trail-plant textarea[name='description']"
    assert_select "#trail-battles-#{@project.id}[data-project-description=?]", "Daily strength work"
    assert_select "#trail-sheet-menu-#{@project.id} button[data-action*='trail-camp-sheet#editCampDescription']"
    assert_select "#trail-battles-#{@project.id} .lp-trail-battles__kind", count: 0
    assert_select "dialog#trail-camp-edit textarea[data-trail-camp-edit-target='description']", count: 1
  end

  test "edit camp is one page with the name, four tents and one save button" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "dialog#trail-camp-edit", count: 1
    assert_select "#trail-camp-edit input[data-trail-camp-edit-target='name'][maxlength='120']", count: 1
    assert_equal StrategyGoal::PICKER_COLOR_KEYS,
                 css_select("#trail-camp-edit input[name='camp_edit_tent']").map { |input| input["value"] }
    assert_select "#trail-camp-edit button[type='submit']", text: "Save", count: 1
    assert_select "#trail-camp-hero-#{@project.id} button.lp-camp-hero__name[data-action='click->trail-camp-sheet#editCamp']"
    assert_select "#trail-battles-#{@project.id}[data-project-tent='blue']"
    assert_no_match(/translation[_ ]missing/i, css_select("#trail-camp-edit").to_s)
    sounds = JSON.parse(css_select("meta[name='lp-sound-urls']").first["content"])
    assert_match(%r{\A/assets/page_open-\w+\.mp3\z}, sounds["page_open"])
  end

  test "new camp is the same page as edit camp, with ideas and more folded away" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-plant-home .lp-trail-plant[hidden]", count: 1
    assert_select ".lp-trail-plant input[name='title'][maxlength='120']", count: 1
    assert_select ".lp-trail-plant .lp-trail-camp-edit__tent img[src*='camp_tent_']", count: 4
    assert_select ".lp-trail-plant #trail-plant-ideas[hidden] .lp-trail-plant__starter--icon", minimum: 4
    assert_select ".lp-trail-plant #trail-plant-more[hidden] textarea[name='description']", count: 1
    assert_select ".lp-trail-plant button[type='submit']", text: "Plant camp", count: 1
    assert_no_match(/translation[_ ]missing/i, css_select(".lp-trail-plant").to_s)
  end

  test "new camp and edit camp both ask for a date in one small window" do
    @project.update!(aim_on: Date.new(2027, 1, 8))
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success

    [ ".lp-trail-plant", "#trail-camp-edit" ].each do |page|
      assert_select "#{page} .lp-trail-aim__line", text: /Aim for a date/, count: 1
      assert_select "#{page} input[name='aim_on'][value='']", count: 1
      assert_select "#{page} dialog h2", text: "When do you want to finish this camp?", count: 1
      assert_select "#{page} dialog [data-choice]", count: 4
      assert_select "#{page} dialog input[type='date'][form='']", count: 1
      assert_no_match(/translation[_ ]missing/i, css_select("#{page} .lp-trail-aim").to_s)
    end
    assert_select "#trail-battles-#{@project.id}[data-project-aim='2027-01-08']"
    words = JSON.parse(css_select("#trail-camp-hero-#{@project.id} [data-camp-line]").first["data-words"])
    assert_equal "%{count} days to go", words["other"]
  end

  test "edit camp answers with the date it saved" do
    patch strategy_goal_path(@project), params: { camp_edit: "1", title: "Run", aim_on: "2027-01-08" }, as: :turbo_stream

    assert_response :success
    assert_includes response.body, 'data-aim="2027-01-08"'
  end

  test "a new camp can be edited right away" do
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: @plan.id,
      horizon: "project", title: "Run my first 5K", color_key: "blue"
    }, as: :turbo_stream

    assert_response :success
    camp = @plan.reload.children.for_kind("project").find_by!(title: "Run my first 5K")
    assert_match(/id="trail-sheet-camp-#{camp.id}"[^>]*data-camp-id="#{camp.id}"/m, response.body)
  end

  test "saving edit camp refreshes tents, next card and camps page without a reload" do
    patch strategy_goal_path(@project), params: {
      camp_edit: "1", title: "Run my first 5K", description: "Feel strong",
      color_key: "purple", accent_hex: MountainTrailHelper::ACCENT_HEX["purple"]
    }, as: :turbo_stream

    assert_response :success
    @project.reload
    assert_equal "Run my first 5K", @project.title
    assert_equal "Feel strong", @project.description
    assert_equal "purple", @project.color_key
    %w[trail-map-camps trail-dock trail-arrange-camps].each do |target|
      assert_match(/<turbo-stream action="replace" target="#{target}"/, response.body)
    end
    assert_match(/<turbo-stream action="update" target="trail-sheet-menu-#{@project.id}"/, response.body)
    assert_match(/<turbo-stream action="append" target="trail-camp-edit"/, response.body)
    assert_includes response.body, 'data-trail-camp-edit-target="saved"'
    assert_includes response.body, "camp_tent_purple"
    assert_no_match(/data-rpg-refresh/, response.body)
  end

  test "saving edit camp without a new tent keeps the old colour" do
    patch strategy_goal_path(@project), params: { camp_edit: "1", title: "New name", description: "" }, as: :turbo_stream

    assert_response :success
    assert_equal "teal", @project.reload.color_key
    assert_equal "New name", @project.title
  end

  test "a camp can't be saved without a name" do
    patch strategy_goal_path(@project), params: { camp_edit: "1", title: " " }, as: :turbo_stream

    assert_response :see_other
    assert_equal "Base camp", @project.reload.title
  end

  test "patching camp description persists on project row" do
    patch strategy_goal_path(@project), params: { description: "Morning mobility" }
    assert_response :redirect
    assert_equal "Morning mobility", @project.reload.description
  end

  test "camp sheet title strips Start prefix for sheet display" do
    @project.update!(title: I18n.t("strategy.first_climb.project_title", plan: "Learn guitar"))

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-camp-#{@project.id}[data-camp-title=?]",
                  I18n.t("strategy.first_climb.project_title", plan: "Learn guitar")
    assert_select "#trail-camp-#{@project.id}[data-camp-sheet-title=?]", "Learn guitar"
  end

  test "won battles today show count above done fold" do
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Won fight", scheduled_on: Date.current, position: 0
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)
    Battles::CompleteTodo.call(todo: todo, user: @user, session: {})

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-battles-won-strip-#{@project.id}",
                  text: /1 battle won/
    assert_select "#trail-battles-done-list-#{@project.id} #trail-battle-#{battle.id}.is-won"
    assert_select "#trail-battle-#{battle.id} form.lp-trail-battles__reopen-form[action=?][data-turbo-stream=?]",
                  battle_reopen_path(battle), "true"
    assert_select "#trail-battle-#{battle.id} form[data-action*='trail-battles#battleReopened']"
  end

  test "moving a camp patches trail coords" do
    patch strategy_goal_path(@project), params: { trail_x: 0.41, trail_y: 0.66 }
    assert_response :redirect
    @project.reload
    expected = MountainTrailHelper::AutoSlot.snap(0.41, 0.66)
    assert_in_delta expected[:trail_x], @project.trail_x, 0.0001
    assert_in_delta expected[:trail_y], @project.trail_y, 0.0001
  end

  test "two curve camps both show captions and stay on the map window" do
    extra = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge lookout", position: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-camp-#{@project.id}[aria-label=?]", "Base camp"
    assert_select "#trail-camp-#{extra.id}[aria-label=?]", "Ridge lookout"
    assert_select "#trail-camp-#{@project.id}.is-current .lp-trail-camp__caption .lp-trail-camp__title", text: /Base camp/
    assert_select "#trail-camp-#{extra.id}.is-locked:not(.is-fogged) .lp-trail-camp__caption .lp-trail-camp__title", text: /Ridge lookout/
    assert_select ".trail-terrace", count: 0
    assert_select ".lp-trail-camp__chip", count: 0
    assert_select ".lp-trail-camp.is-chip-start", count: 0
  end

  test "three incomplete same-stage camps still fit the trail window" do
    open_stage = @project.stage
    second = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge lookout", position: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber",
      stage: open_stage
    )
    third = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Summit camp", position: 2,
      trail_x: 0.5, trail_y: 0.55, color_key: "purple",
      stage: open_stage
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    # Plans with ≤3 camps show the full window (Trail returns all nodes).
    assert_select "#trail-map-camps #trail-camp-#{@project.id}"
    assert_select "#trail-map-camps #trail-camp-#{second.id}"
    assert_select "#trail-map-camps #trail-camp-#{third.id}"
    assert_select "#trail-map-camps .lp-trail-camp", count: 3
    assert_select ".trail-terrace", count: 0
  end

  test "planting a camp opens trail sheet without terrace overflow" do
    open_stage = @project.stage
    @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge lookout", position: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber",
      stage: open_stage
    )

    assert_difference -> { @plan.children.for_kind("project").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id,
        life_journey_id: @journey.id,
        parent_id: @plan.id,
        horizon: "project",
        title: "Summit camp",
        trail_x: 0.52,
        trail_y: 0.44,
        color_key: "purple"
      }, as: :turbo_stream
    end

    created = @plan.children.for_kind("project").find_by!(title: "Summit camp")
    assert_includes response.body, 'action="land_trail_camp"'
    assert_includes response.body, "camp-id=\"#{created.id}\""
    assert_not_includes response.body, 'action="open_terrace_sheet"'
    assert_not_includes response.body, "terrace-sheet-overflow"
  end

  test "planting a project assigns the open stage" do
    assert_difference -> { @plan.children.for_kind("project").count }, 1 do
      post strategy_goals_path, params: {
        life_area_id: @area.id,
        life_journey_id: @journey.id,
        parent_id: @plan.id,
        horizon: "project",
        title: "Strategy camp",
        color_key: "teal"
      }
    end
    created = @plan.children.for_kind("project").find_by!(title: "Strategy camp")
    assert_equal @project.stage, created.stage
  end

  test "the newest finished camp is a flag below the open tents" do
    older = @project
    older.update!(completed_at: Time.current, manually_completed_at: Time.current)
    cleared = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Cleared camp", position: 1,
      trail_x: 0.5, trail_y: 0.55, color_key: "teal"
    )
    cleared.update!(completed_at: Time.current, manually_completed_at: Time.current)
    still_open = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Ridge camp", position: 2,
      trail_x: 0.5, trail_y: 0.55, color_key: "amber"
    )
    fogged = @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Fog camp", position: 3,
      trail_x: 0.5, trail_y: 0.55, color_key: "purple"
    )
    @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Far camp", position: 4,
      trail_x: 0.5, trail_y: 0.55, color_key: "teal"
    )
    @plan.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "project", title: "Summit camp", position: 5,
      trail_x: 0.5, trail_y: 0.55, color_key: "purple"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-map-camps #trail-camp-#{older.id}", count: 0
    assert_select "#trail-map-camps #trail-camp-#{cleared.id}.is-done .lp-camp-flag"
    assert_select "#trail-map-camps #trail-camp-#{still_open.id}.is-current[aria-label=?]", "Ridge camp"
    assert_select "#trail-map-camps #trail-camp-#{fogged.id}.is-locked:not(.is-fogged)"
    assert_select "#trail-map-camps [id^=trail-camp-]", count: 4
    assert_select "#trail-camps-sign[aria-label*='3 camps ahead']"
    assert_select "#trail-camps-sign[aria-label*='2 camps finished']"
    assert_select ".lp-trail-more", count: 0
    assert_select "#trail-sheet-camp-#{still_open.id}"
    assert_select ".lp-trail-hud__pill", count: 0
  end

  test "all camps finished shows summit reached screen without dock" do
    @plan.children.for_kind("project").destroy_all
    camps = 3.times.map do |index|
      @plan.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "project", title: "Done #{index}", position: index, stage: index
      )
    end
    camps.each do |camp|
      camp.children.create!(
        user: @user, life_area: @area, life_journey: @journey,
        horizon: "day", title: "Battle", scheduled_on: Date.current, position: 0
      ).tap { |b| b.update!(completed_at: Time.current) }
      camp.complete!
    end

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-mountain-world"
    assert_select "#trail-dock-anchor"
    assert_select "#trail-camps .lp-trail-camp", count: 0
    assert_select ".lp-trail-summit-scene"
    assert_select ".lp-trail-summit-scene__pill", text: /3 camps finished/
    assert_select ".lp-trail-summit-card__cta", text: I18n.t("summit_next_goal.choose_next_goal")
    assert_select "button.lp-trail-summit-card__link[data-action*='openPlant']"
    assert_select "#trail-dock-anchor"
    assert_select "#trail-dock", count: 0
    assert_select "#trail-plant-home [data-trail-canvas-target='plantForm']"
    assert_select ".lp-trail__summit-banner", count: 0
  end

  test "upload and reset mountain photo" do
    photo = fixture_file_upload("mountain_trail_default.jpg", "image/jpeg")

    patch life_journey_path(@journey), params: {
      mountain_photo_intent: "upload",
      life_journey: { mountain_photo: photo }
    }
    assert_redirected_to life_journey_path(@journey)
    assert @journey.reload.mountain_photo.attached?

    # Sync purge in test (controller uses purge_later).
    perform_enqueued_jobs do
      patch life_journey_path(@journey), params: { mountain_photo_intent: "reset" }
    end
    assert_redirected_to life_journey_path(@journey)
    assert_not @journey.reload.mountain_photo.attached?
  end

  test "base camp composer posts habits with optional quantity" do
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-sheet form[action=?]", habits_path
    assert_select "#trail-base-sheet input[name='habit[name]']"
    assert_select "#trail-base-sheet input[name='return_to'][value='mountain']"
    assert_select "#trail-base-sheet [data-trail-battles-target='quantityToggle']"
    assert_select "#trail-base-sheet input[name='repeat']", count: 0

    assert_difference "Habit.count", 1 do
      assert_no_difference "StrategyGoal.battles.count" do
        post habits_path, params: {
          return_to: "mountain",
          life_journey_id: @journey.id,
          goal_id: @goal.id,
          plan_id: @plan.id,
          habit: {
            name: "Read",
            frequency: "daily",
            quantity_checkin: "1",
            unit: "pages",
            life_journey_id: @journey.id
          }
        }, as: :turbo_stream
      end
    end

    habit = @user.habits.find_by!(name: "Read")
    assert habit.quantity_checkin?
    assert_equal "pages", habit.unit

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}", text: /Read/
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__basics-add"
    assert_select "#trail-base-habit-#{habit.id} form[action*='daily_logs']"
  end

  test "basics block on base camp sheet for journey quantity habits" do
    @user.habits.destroy_all
    habit = @user.habits.create!(
      name: "Pages read",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 25,
      quantity_checkin: true,
      life_journey_id: @journey.id
    )
    @user.daily_logs.create!(habit: habit, logged_on: Date.current, amount: 12, goal: 25)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}", text: /Pages read/
    assert_select "#trail-base-habit-#{habit.id}", text: /12 pages/
    assert_select "#trail-base-habit-#{habit.id} form[action*='daily_logs']"
    assert_select "#trail-base-habit-#{habit.id} input[name='return_to'][value='mountain']"
    assert_select "#trail-base-habit-#{habit.id} input[name='life_journey_id'][value='#{@journey.id}']"
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__basics-add"
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__kebab"
    assert_select "#trail-base-habit-#{habit.id} [data-controller~='tcard-menu'][data-tcard-menu-portal-value='true']"
    assert_select "#trail-base-habit-#{habit.id} ##{dom_id(habit, :edit_sheet)}"
    assert_select "#trail-base-habit-#{habit.id} a[href=?]", habit_path(habit), count: 0
    assert_select "#trail-base-habit-#{habit.id} form[action=?][method='post']",
          habit_path(habit),
          count: 0
  end

  test "unlinked Basic renders on Mountain and quick-add uses the open journey" do
    @user.habits.destroy_all
    habit = @user.habits.create!(
      name: "Water glasses",
      unit: "glasses",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: true,
      quick_add_amount: 1,
      life_journey_id: nil
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}", text: /Water glasses/
    assert_select "#trail-base-habit-#{habit.id} input[name='life_journey_id'][value='#{@journey.id}']"
    assert_select "#trail-base-habit-#{habit.id} input[name='goal_id'][value='#{@goal.id}']"
    assert_select "#trail-base-habit-#{habit.id} input[name='plan_id'][value='#{@plan.id}']"
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__basics-add"

    assert_difference -> { habit.reload.today_amount.to_i }, 1 do
      post daily_logs_path(habit_id: habit.id), params: {
        mode: "add",
        return_to: "mountain",
        life_journey_id: @journey.id,
        goal_id: @goal.id,
        plan_id: @plan.id,
        daily_log: { amount: 1 }
      }, as: :turbo_stream
    end
    assert_response :success
    assert_match "trail-base-sheet", response.body
    assert_match "Water glasses", response.body
  end

  test "basics block shows tick checkbox for binary journey habits" do
    @user.habits.destroy_all
    habit = @user.habits.create!(
      name: "Meditate",
      unit: "times",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: false,
      life_journey_id: @journey.id
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}.is-check"
    assert_select "#trail-base-habit-#{habit.id}", text: /Meditate/
    assert_select "#trail-base-habit-#{habit.id} form[action=?]", completions_path(habit_id: habit.id)
    assert_select "#trail-base-habit-#{habit.id} input[name='return_to'][value='mountain']"
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__basics-add", count: 0
    assert_select "#trail-base-habit-#{habit.id} .lp-trail-battles__tick"
  end

  test "non-developer sees basics block on base camp sheet" do
    @user.update_columns(developer: false)
    @user.habits.destroy_all
    habit = @user.habits.create!(
      name: "Pages read",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 25,
      quantity_checkin: true,
      life_journey_id: @journey.id
    )
    @user.daily_logs.create!(habit: habit, logged_on: Date.current, amount: 12, goal: 25)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}", text: /Pages read/
    assert_select "#trail-base-sheet .lp-trail-battles__kind.is-daily", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__empty", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__composer.is-dock"
  end

  test "base camp sheet shows starter when no basics habits" do
    @user.habits.destroy_all

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-sheet .lp-trail-base-sheet__starter"
    assert_select "#trail-base-sheet .lp-trail-base-sheet__example-pill", count: 3
    assert_select "#trail-base-sheet .lp-trail-base-sheet__section-label", count: 0
  end

  test "forward dock card names open stage camp when nothing fightable today" do
    @user.habits.destroy_all
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Not today", scheduled_on: Date.yesterday,
      position: 0, repeat: "weekly", repeat_weekdays: [ (Date.current.wday + 1) % 7 ]
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail-base-card.is-forward"
    assert_select ".lp-trail-base-card__title", text: /Base camp/i
    assert_select ".lp-trail-base-card__main[data-action*='openFromDock']"
    assert_select ".lp-trail-base-card__main[data-action*='openComposerFromFab']", count: 0
    assert_select ".lp-trail-base-card[data-base-title=?]", I18n.t("strategy.rpg.trail.base_camp.kicker")
  end

  test "base camp dock opens sheet when journey has basics habits but no daily battles" do
    @user.habits.destroy_all
    @user.habits.create!(
      name: "Pages read",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: true,
      life_journey_id: @journey.id
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select ".lp-trail-base-card.is-add-battle"
    assert_select ".lp-trail-base-card.is-next-only"
    assert_select "#trail-base-sign[data-action*='openBase']"
    assert_select "#trail-base-sign .lp-trail-base-sign__add", count: 0
    assert_select ".lp-trail-base-card__main[data-action*='openFromDock']"
    assert_select ".lp-trail-base-card__main[data-action*='openBase']", count: 0
    assert_select ".lp-trail-base-card[data-action*='openComposerFromFab']", count: 0
    assert_select "#trail-sheet-camp-base"
    assert_select "#trail-base-sheet .lp-trail-battles__kind.is-daily", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__stats", count: 0
    assert_select "#trail-base-sheet .lp-trail-base-sheet__starter", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__empty", count: 0
    assert_select "#trail-base-sheet .lp-trail-battles__composer.is-dock"
  end

  test "base camp sheet lists basics only when camp has a daily battle" do
    @user.habits.destroy_all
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
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Read daily", scheduled_on: Date.current,
      position: 0, repeat: "daily"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-habit-#{habit.id}", text: /One German lesson/
    assert_select "#trail-base-sheet [id^='trail-base-battle-']", count: 0
    assert_no_match(/From your camps/i, response.body)
    assert_select "#trail-battle-#{battle.id}"
  end

  test "base camp card opens sheet when daily is due from past scheduled_on" do
    battle = @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Read daily", scheduled_on: Date.yesterday,
      position: 0, repeat: "daily"
    )

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-sheet [id^='trail-base-battle-']", count: 0
    assert_select "#trail-battle-#{battle.id} .lp-trail-battles__repeat-label",
                  text: I18n.t("strategy.rpg.trail.every_day")
    assert_select "#trail-battle-#{battle.id} .lp-trail-battles__kebab[data-controller='tcard-menu']"
    assert_select ".lp-trail-base-card.is-battle"
    assert_select ".lp-trail-base-card__main[data-action*='openFromDock']"
    assert_select "#trail-base-sign[data-action*='openBase']"
    assert_select ".lp-trail-base-card[data-action*='openComposerFromFab']", count: 0
  end

  test "base camp sign counts the habits done today" do
    @user.habits.destroy_all
    ticked, counted, _open = %w[Stretch Read Water].map.with_index do |name, index|
      @user.habits.create!(
        name: name, unit: "times", points: 5, frequency: "daily", active: true, show_on_home: true,
        stat_type: "growth", quantity_checkin: name == "Read", life_journey_id: @journey.id, position: index
      )
    end

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_select "#trail-base-sign .lp-trail-base-sign__done", count: 0
    assert_select "#trail-base-sign .lp-trail-base-sign__add", count: 0

    ticked.completions.create!(user: @user, completed_on: @user.local_today)
    counted.daily_logs.create!(logged_on: @user.local_today, amount: 4)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_select "#trail-base-sign .lp-trail-base-sign__done", text: "2 done today"
  end

  test "custom photo dock base row shows Base camp and one full habit name plus two for three trackers" do
    @user.habits.destroy_all
    [ "Do a Lecture", "Do german clases", "Read philosophy chapters" ].each_with_index do |name, index|
      @user.habits.create!(
        name: name,
        unit: "times",
        points: 5,
        frequency: "daily",
        active: true,
        show_on_home: true,
        stat_type: "growth",
        life_journey_id: @journey.id,
        position: index
      )
    end
    @project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Pitch the tent", scheduled_on: Date.current,
      position: 0, repeat: "daily"
    )
    patch life_journey_path(@journey), params: {
      mountain_photo_intent: "upload",
      life_journey: { mountain_photo: fixture_file_upload("mountain_trail_default.jpg", "image/jpeg") }
    }

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_select "#trail-base-sign", count: 0
    assert_select ".lp-trail-base-card.has-base-row"
    assert_select ".lp-trail-base-card.is-battle"
    assert_select ".lp-trail-base-card__base-label", text: I18n.t("strategy.rpg.trail.base_camp.kicker")
    assert_select ".lp-trail-base-card__base-row[data-action*='openBase']"
    assert_select ".lp-trail-base-card__pill", text: "Do a Lecture"
    assert_select ".lp-trail-base-card__pill.is-more", text: "+2"
    refute_match(/Do a Lectur\.\.\./, response.body)
  end
end
