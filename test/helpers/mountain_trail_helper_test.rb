# frozen_string_literal: true

require "test_helper"

class MountainTrailHelperTest < ActionView::TestCase
  include MountainTrailHelper
  include StrategyHelper
  include ClimbTestHelper

  test "day count is one-indexed from journey created_at" do
    journey = Struct.new(:created_at).new(9.days.ago.beginning_of_day)
    assert_equal 10, mountain_trail_day_count(journey)
  end

  test "day count is 1 when journey blank" do
    assert_equal 1, mountain_trail_day_count(nil)
  end

  test "today card plants first when the trail is empty" do
    card = mountain_trail_today_card(projects: [], open_battles: [], won_today: 0)
    assert_equal "plant_first", card[:mode]
    assert_match(/plant your first camp/i, card[:headline])
    assert_not card[:busy]
  end

  test "today card names how many battles to do" do
    battle = Struct.new(:completed_at, :title, :parent_id, keyword_init: true).new(
      completed_at: nil, title: "Pitch the tent", parent_id: 11
    )
    extra = Struct.new(:completed_at, :title, :parent_id, keyword_init: true).new(
      completed_at: nil, title: "Second fight", parent_id: 11
    )
    third = Struct.new(:completed_at, :title, :parent_id, keyword_init: true).new(
      completed_at: nil, title: "Third fight", parent_id: 11
    )
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      11, 0, 0, false, false, [ battle ], 0.5, 0.7, "Base camp"
    )
    card = mountain_trail_today_card(projects: [ camp ], open_battles: [ battle ], won_today: 0)
    assert_equal "win_next", card[:mode]
    assert_match(/1 battle to do/i, card[:headline])
    assert_match(/today/i, card[:sub])
    assert_equal 1, card[:count]
    assert_nil card[:camp_id]
    assert card[:busy]

    many = mountain_trail_today_card(
      projects: [ camp ],
      open_battles: [ battle, extra, third ],
      won_today: 0
    )
    assert_match(/3 battles to do/i, many[:headline])
    assert_equal 3, many[:count]
    assert_not many[:badge]
  end

  test "today card asks to add a battle on an empty camp" do
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      4, 0, 0, false, false, [], 0.5, 0.72, "Ridge"
    )
    card = mountain_trail_today_card(projects: [ camp ], open_battles: [], won_today: 0)
    assert_equal "add_battle", card[:mode]
    assert_equal 4, card[:camp_id]
    assert_match(/ridge/i, card[:sub])
  end

  test "today card cheers when today’s battles are already won" do
    won = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      8, 0, 0, false, false, [ won ], 0.5, 0.7, "Base camp"
    )
    card = mountain_trail_today_card(projects: [ camp ], open_battles: [], won_today: 2)
    assert_equal "cheer", card[:mode]
    assert_match(/all clear/i, card[:headline])
    assert_match(/2/, card[:sub])
  end

  test "dock card add battle on open stage before base due battles" do
    battle = Struct.new(:completed_at, :title, :parent_id, keyword_init: true).new(
      completed_at: nil, title: "Study PDC", parent_id: 99
    )
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      4, 0, 0, false, false, [], 0.5, 0.72, "Second tent"
    )
    card = mountain_trail_dock_card(projects: [ camp ], open_battles: [ battle ], won_today: 0)
    assert_equal "add_battle", card[:mode]
    assert_match(/second tent/i, card[:headline])
    assert_match(/add a battle/i, card[:sub])
    assert_equal 4, card[:camp_id]
  end

  test "dock card uses forward not cheer when today’s battles are won" do
    won = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :holding?, :children, :trail_x, :trail_y, :title).new(
      8, 0, 0, false, false, false, [ won ], 0.5, 0.7, "Ridge camp"
    )
    card = mountain_trail_dock_card(projects: [ camp ], open_battles: [], won_today: 0)
    assert_equal "forward", card[:mode]
    assert_no_match(/all clear/i, card[:headline])
    assert_no_match(/win today/i, card[:sub].to_s)
    assert_equal 8, card[:camp_id]
  end

  test "today card opens basics when journey has quantity habits but no daily battles" do
    user = users(:one)
    journey = seed_climb!(user)
    user.habits.destroy_all
    user.habits.create!(
      name: "Pages read",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      quantity_checkin: true,
      life_journey_id: journey.id
    )
    won = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      8, 0, 0, false, false, [ won ], 0.5, 0.7, "Base camp"
    )

    card = mountain_trail_today_card(
      projects: [ camp ],
      open_battles: [],
      won_today: 0,
      journey: journey,
      user: user
    )

    assert_equal "basics", card[:mode]
    assert card[:busy]
    assert_match(/basics|return every day/i, "#{card[:headline]} #{card[:sub]}")
  end

  test "today card plants next when the trail is quiet" do
    won = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      8, 0, 0, false, false, [ won ], 0.5, 0.7, "Base camp"
    )
    card = mountain_trail_today_card(projects: [ camp ], open_battles: [], won_today: 0)
    assert_equal "plant_next", card[:mode]
    assert_match(/plant the next camp/i, card[:headline])
  end

  test "climb fraction is zero with no projects" do
    assert_in_delta 0.0, mountain_trail_climb_fraction([]), 0.001
  end

  test "camps done counts completed camps on the full path" do
    done = Struct.new(:completed?).new(true)
    open = Struct.new(:completed?).new(false)
    assert_equal 1, mountain_trail_camps_done([ done, open ])
    assert_in_delta 0.5, mountain_trail_climb_fraction([ done, open ]), 0.001
  end

  test "hud plan title truncates long path names for trail chips" do
    assert_equal "Make LifePoints Succe...", mountain_trail_hud_plan_title("Make LifePoints Successsull")
    assert_equal "Learn German", mountain_trail_hud_plan_title("Learn German")
  end

  test "finish camp card when all one-shot battles won any day" do
    user = users(:one)
    seed_climb!(user, today_mission: "Earlier win")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    battle = camp.children.find_by!(horizon: "day", title: "Earlier win")
    battle.update!(completed_at: 2.days.ago)

    assert mountain_trail_finish_camp_card?(camp, user: user)
  end

  test "finish camp card false for daily battle camp" do
    user = users(:one)
    seed_climb!(user, today_mission: "Daily habit")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    battle = camp.children.find_by!(horizon: "day", title: "Daily habit")
    battle.update!(repeat: "daily", completed_at: Time.current)

    refute mountain_trail_finish_camp_card?(camp, user: user)
  end

  test "idle finish link for recurring camp not completed" do
    user = users(:one)
    seed_climb!(user, today_mission: "Daily habit")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.children.find_by!(horizon: "day", title: "Daily habit").update!(repeat: "daily")

    assert mountain_trail_idle_finish_camp?(camp)
  end

  test "idle finish link for one-shot camp not completed" do
    user = users(:one)
    seed_climb!(user, today_mission: "Once")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")

    assert mountain_trail_idle_finish_camp?(camp)
  end

  test "idle finish link false for completed camp" do
    user = users(:one)
    seed_climb!(user, today_mission: "Daily habit")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.children.find_by!(horizon: "day", title: "Daily habit").update!(repeat: "daily")
    camp.update!(completed_at: Time.current, manually_completed_at: Time.current)

    refute mountain_trail_idle_finish_camp?(camp)
  end

  test "finish card state settled when camp completed" do
    user = users(:one)
    seed_climb!(user, today_mission: "Done")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.update!(completed_at: Time.current, manually_completed_at: Time.current)

    assert_equal :finished_settled, mountain_trail_finish_card_state(camp, user: user)
  end

  test "finish card state prompt when finish card qualifies" do
    user = users(:one)
    seed_climb!(user, today_mission: "Earlier win")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.children.find_by!(horizon: "day").update!(completed_at: 2.days.ago)

    assert_equal :prompt, mountain_trail_finish_card_state(camp, user: user)
  end

  test "finish card state hidden for open camp" do
    user = users(:one)
    seed_climb!(user, today_mission: "Still open")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")

    assert_equal :hidden, mountain_trail_finish_card_state(camp, user: user)
  end

  test "finish camp card false with open battle" do
    user = users(:one)
    seed_climb!(user, today_mission: "Still open")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")

    refute mountain_trail_finish_camp_card?(camp, user: user)
  end

  test "finish camp card false for completed camp" do
    user = users(:one)
    seed_climb!(user, today_mission: "Done camp")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.children.find_by!(horizon: "day").update!(completed_at: Time.current)
    camp.update!(completed_at: Time.current, manually_completed_at: Time.current)

    refute mountain_trail_finish_camp_card?(camp, user: user)
  end

  test "finish camp card false with no battles" do
    user = users(:one)
    seed_climb!(user, today_mission: "Lonely camp")
    camp = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    camp.children.where(horizon: "day").destroy_all

    refute mountain_trail_finish_camp_card?(camp, user: user)
  end

  test "camp status is empty, ready, or cleared" do
    empty = Struct.new(:pages_mode?, :quantified?, :children, :completed?).new(false, false, [], false)
    assert_nil mountain_trail_camp_status(empty)

    done = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    open = Struct.new(:day?, :holding?, :completed?).new(true, false, false)
    cleared = Struct.new(:pages_mode?, :quantified?, :children, :completed?).new(false, false, [ done ], false)
    assert_equal "All cleared", mountain_trail_camp_status(cleared)

    mixed = Struct.new(:pages_mode?, :quantified?, :children, :completed?).new(false, false, [ done, open, open ], false)
    assert_match(/2 battles ready/, mountain_trail_camp_status(mixed))
  end

  test "spur path is a quadratic from the dirt curve" do
    d = mountain_trail_spur_d(0.5, 0.7)
    assert_match(/\AM[\d.]+ [\d.]+ Q /, d)
  end

  test "peak coordinates sit on default mountain photo summit" do
    assert_in_delta 0.542, MountainTrailHelper::PEAK_X, 0.001
    assert_in_delta 0.208, MountainTrailHelper::PEAK_Y, 0.001
  end

  test "default photo url uses day webp" do
    user = users(:one)
    area = user.life_areas.first || user.life_areas.create!(key: "career", number: 9)
    journey = user.life_journeys.create!(
      life_area: area, title: "Day", ideal_scene: "Done", current_reality: "Building"
    )

    assert_includes mountain_trail_photo_url(journey), "mountain_trail_day_v2"
    assert_includes mountain_trail_night_photo_url(journey), "mountain_trail_night_v2"
  end

  test "custom mountain photo url does not use builtin day or night assets" do
    user = users(:one)
    area = user.life_areas.first || user.life_areas.create!(key: "career", number: 9)
    journey = user.life_journeys.create!(
      life_area: area, title: "Custom", ideal_scene: "Done", current_reality: "Building"
    )
    journey.mountain_photo.attach(
      io: File.open(Rails.root.join("test/fixtures/files/mountain_trail_default.jpg")),
      filename: "custom.jpg",
      content_type: "image/jpeg"
    )

    assert_not_includes mountain_trail_photo_url(journey), "mountain_trail_day"
    assert_nil mountain_trail_night_photo_url(journey)
  end

  test "mountain_trail_daytime boundaries in stored time zone" do
    user = users(:one)
    user.notification_preference&.destroy
    user.create_notification_preference!(time_zone: "UTC")
    zone = ActiveSupport::TimeZone["UTC"]

    assert_equal false, mountain_trail_daytime?(user: user, at: zone.local(2026, 3, 21, 5, 59))
    assert_equal true, mountain_trail_daytime?(user: user, at: zone.local(2026, 3, 21, 6, 0))
    assert_equal true, mountain_trail_daytime?(user: user, at: zone.local(2026, 3, 21, 17, 59))
    assert_equal false, mountain_trail_daytime?(user: user, at: zone.local(2026, 3, 21, 18, 0))
  end

  test "mountain_trail_daytime is nil without stored time zone" do
    user = users(:one)
    user.notification_preference&.destroy

    assert_nil mountain_trail_daytime?(user: user)
  end

  test "summit anchor returns peak fractions for default photo" do
    user = users(:one)
    area = user.life_areas.first || user.life_areas.create!(key: "career", number: 9)
    journey = user.life_journeys.create!(
      life_area: area, title: "Summit", ideal_scene: "Done", current_reality: "Building"
    )
    goal = user.strategy_goals.create!(
      life_area: area, life_journey: journey, horizon: "goal", title: "Goal", position: 0
    )
    anchor = mountain_trail_summit_anchor(goal: goal, journey: journey)

    assert_in_delta MountainTrailHelper::MAP_PEAK_X, anchor[:x], 0.001
    assert_in_delta MountainTrailHelper::MAP_PEAK_Y, anchor[:y], 0.001
  end

  test "summit anchor is nil for custom mountain photo" do
    user = users(:one)
    area = user.life_areas.first || user.life_areas.create!(key: "career", number: 9)
    journey = user.life_journeys.create!(
      life_area: area, title: "Summit", ideal_scene: "Done", current_reality: "Building"
    )
    goal = user.strategy_goals.create!(
      life_area: area, life_journey: journey, horizon: "goal", title: "Goal", position: 0
    )
    journey.mountain_photo.attach(
      io: File.open(Rails.root.join("test/fixtures/files/mountain_trail_default.jpg")),
      filename: "custom.jpg",
      content_type: "image/jpeg"
    )

    assert_nil mountain_trail_summit_anchor(goal: goal, journey: journey)
  end

  test "summit anchor is nil without a goal" do
    user = users(:one)
    area = user.life_areas.first || user.life_areas.create!(key: "career", number: 9)
    journey = user.life_journeys.create!(
      life_area: area, title: "Summit", ideal_scene: "Done", current_reality: "Building"
    )

    assert_nil mountain_trail_summit_anchor(goal: nil, journey: journey)
  end

  test "point on curve returns x within trail bounds" do
    point = mountain_trail_point_on_curve(0.55)
    assert point[:x].between?(0.4, 0.7)
    assert_in_delta 0.55, point[:y], 0.001
  end

  test "footprints empty when no progress" do
    assert_empty mountain_trail_footprints([])
  end

  test "layout keeps planted tent pins on the dirt path without lifting labels" do
    p1 = Struct.new(:id, :trail_x, :trail_y, keyword_init: true).new(id: 1, trail_x: 0.5, trail_y: 0.55)
    p2 = Struct.new(:id, :trail_x, :trail_y, keyword_init: true).new(id: 2, trail_x: 0.52, trail_y: 0.56)
    layout = mountain_trail_layout([ p1, p2 ])
    s1 = MountainTrailHelper::AutoSlot.snap(0.5, 0.55)
    s2 = MountainTrailHelper::AutoSlot.snap(0.52, 0.56)
    assert_in_delta s1[:trail_y], layout[1][:y], 0.0001
    assert_in_delta s2[:trail_y], layout[2][:y], 0.0001
    assert_in_delta s1[:trail_y], layout[1][:label_y], 0.0001
    assert_in_delta s2[:trail_y], layout[2][:label_y], 0.0001
    assert layout.values.all? { |slot| slot[:leader_h].to_f.zero? }
  end

  test "auto slot matches the renderer for unplaced camps" do
    slot = MountainTrailHelper::AutoSlot.call(index: 0, total: 2)
    other = MountainTrailHelper::AutoSlot.call(index: 1, total: 2)
    assert_in_delta MountainTrailHelper::TRAIL_Y_MIN, slot[:trail_y], 0.0001
    assert_in_delta MountainTrailHelper::TRAIL_Y_MAX, other[:trail_y], 0.0001
    unplaced = Struct.new(:id, :trail_x, :trail_y, keyword_init: true).new(id: 9, trail_x: nil, trail_y: nil)
    layout = mountain_trail_slot(unplaced, index: 0, total: 2)
    assert_in_delta slot[:trail_x], layout[:x], 0.0001
    assert_in_delta slot[:trail_y], layout[:y], 0.0001
    assert_not layout[:placed]
  end

  test "snap pulls a point in the grass onto the dirt path" do
    on_path = MountainTrailHelper::AutoSlot.snap(0.5, 0.55)
    assert_in_delta on_path[:trail_x], MountainTrailHelper::AutoSlot.x_for(on_path[:trail_y]), 0.02

    grass = MountainTrailHelper::AutoSlot.snap(0.70, 0.55)
    assert grass[:trail_x] > 0.35
    assert grass[:trail_x] < 0.7
    assert_in_delta 0.55, grass[:trail_y], 0.08
  end

  test "layout keeps packed tents on their planted coords" do
    camps = (1..9).map do |i|
      Struct.new(:id, :trail_x, :trail_y, keyword_init: true).new(
        id: i, trail_x: 0.5, trail_y: 0.55
      )
    end
    layout = mountain_trail_layout(camps)
    expected = MountainTrailHelper::AutoSlot.snap(0.5, 0.55)
    assert layout.values.all? { |slot| (slot[:y] - slot[:anchor_y]).abs < 0.0001 }
    assert layout.values.all? { |slot| (slot[:y] - expected[:trail_y]).abs < 0.0001 }
    assert layout.values.all? { |slot| slot[:leader_h].to_f.zero? }
  end

  test "layout pulls a grass-planted tent onto the dirt path" do
    camp = Struct.new(:id, :trail_x, :trail_y, keyword_init: true).new(
      id: 1, trail_x: 0.70, trail_y: 0.55
    )
    layout = mountain_trail_layout([ camp ])
    expected = MountainTrailHelper::AutoSlot.snap(0.70, 0.55)
    assert_in_delta expected[:trail_x], layout[1][:x], 0.0001
    assert_in_delta expected[:trail_y], layout[1][:y], 0.0001
  end

  test "place mode clamp constants match mockup ranges" do
    assert_in_delta 0.03, MountainTrailHelper::PLACE_X_MIN, 0.0001
    assert_in_delta 0.97, MountainTrailHelper::PLACE_X_MAX, 0.0001
    assert_in_delta 0.03, MountainTrailHelper::PLACE_Y_MIN, 0.0001
    assert_in_delta 0.985, MountainTrailHelper::PLACE_Y_MAX, 0.0001
    assert_in_delta 0.95, MountainTrailHelper::BASE_YFRAC, 0.0001
  end

  test "seventh plant starter stops a bad habit" do
    starters = mountain_trail_plant_starters
    assert_equal 7, starters.size
    habit = starters.find { |s| s[:key] == "habit" }
    assert habit
    assert_equal "Stop a bad habit", habit[:label]
  end

  test "battle suggestion is stable per camp" do
    user = users(:one)
    Onboarding::Run.call(
      user: user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App live",
      current_reality: "Building",
      next_win: "Launch",
      today_mission: "Write tests",
      closer_percent: 20
    )
    journey = user.reload.primary_focused_journey
    area = journey.life_area
    goal = user.strategy_goals.create!(
      life_area: area, life_journey: journey, horizon: "goal", title: "Goal", position: 0
    )
    plan = user.strategy_goals.create!(
      life_area: area, life_journey: journey, parent: goal, horizon: "plan", title: "Plan", position: 0
    )
    project = user.strategy_goals.create!(
      life_area: area, life_journey: journey, parent: plan, horizon: "project", title: "Camp", position: 0
    )

    first = mountain_trail_battle_suggestion(project)
    second = mountain_trail_battle_suggestion(project)
    assert first.present?
    assert_equal first, second
  end

  test "battle suggestion falls back to generic list without journey" do
    project = Struct.new(:id, :life_journey).new(3, nil)
    assert mountain_trail_battle_suggestion(project).present?
  end

  test "camp shadow leans away from peak light" do
    shadow = mountain_trail_camp_shadow({ x: 0.3, y: 0.5 })
    assert shadow[:dx].negative?
    assert shadow[:width].positive?
    assert shadow[:opacity].between?(0.2, 0.5)
  end

  test "current project picks lowest open stage with an open battle" do
    battle = Struct.new(:day?, :holding?, :completed?).new(true, false, false)
    open_project = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 1, stage: 1, position: 1, completed?: false, pages_mode?: false, children: [ battle ], trail_x: 0.5, trail_y: 0.7)
    other = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 2, stage: 0, position: 0, completed?: false, pages_mode?: false, children: [ battle ], trail_x: 0.5, trail_y: 0.55)
    current = mountain_trail_current_project([ other, open_project ])
    assert_equal other, current
  end

  test "sort projects orders by stage position then id" do
    second = Struct.new(:id, :stage, :position).new(2, 0, 1)
    first = Struct.new(:id, :stage, :position).new(1, 0, 0)
    assert_equal [ first, second ], mountain_trail_sort_projects([ second, first ])
  end

  test "open camps returns trail-order incomplete projects" do
    @user = users(:one)
    Onboarding::Run.call(
      user: @user, area_key: "career", title: "Ship", ideal_scene: "Live",
      current_reality: "Build", next_win: "Launch", today_mission: "Test", closer_percent: 20,
      route_mission: true
    )
    journey = @user.reload.primary_focused_journey
    area = journey.life_area
    goal = @user.strategy_goals.for_kind("goal").roots.first
    plan = goal.children.create!(
      user: @user, life_area: area, life_journey: journey,
      horizon: "plan", title: "Path", position: 0
    )
    lower = plan.children.create!(
      user: @user, life_area: area, life_journey: journey,
      horizon: "project", title: "Lower", position: 1, stage: 0, trail_x: 0.5, trail_y: 0.8
    )
    summit = plan.children.create!(
      user: @user, life_area: area, life_journey: journey,
      horizon: "project", title: "Summit", position: 0, stage: 1, trail_x: 0.5, trail_y: 0.4
    )

    assert_equal [ lower, summit ], mountain_trail_open_camps(plan.reload)
  end

  test "base camp add parent is nil when no projects" do
    assert_nil mountain_trail_base_camp_add_parent([])
  end

  test "base camp add parent picks idle lowest-stage camp when no battles exist" do
    summit = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: false, children: [], trail_x: 0.5, trail_y: 0.4)
    lower = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, children: [], trail_x: 0.5, trail_y: 0.8)

    assert_equal summit, mountain_trail_base_camp_add_parent([ summit, lower ])
  end

  test "base camp add parent picks current camp with open battles over summit" do
    battle = Struct.new(:day?, :holding?, :completed?).new(true, false, false)
    summit = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: false, children: [], trail_x: 0.5, trail_y: 0.4)
    lower = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, children: [ battle ], trail_x: 0.5, trail_y: 0.8)

    assert_equal lower, mountain_trail_base_camp_add_parent([ summit, lower ])
  end

  test "base camp add parent falls back to first pages camp when all are pages mode" do
    pages = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y).new(
      1, 0, 0, false, true, [], 0.5, 0.6
    )

    assert_equal pages, mountain_trail_base_camp_add_parent([ pages ])
  end

  test "fire level scales with battle count" do
    days = Array.new(4) { Struct.new(:day?, :holding?).new(true, false) }
    project = Struct.new(:completed?, :pages_mode?, :children).new(false, false, days)
    assert_equal 1, mountain_trail_fire_level(project)
  end

  test "energy rises with wins and open battles" do
    battle_open = Struct.new(:day?, :holding?, :completed?).new(true, false, false)
    battle_won = Struct.new(:day?, :holding?, :completed?).new(true, false, true)
    project = Struct.new(:children).new([ battle_open, battle_won ])
    assert mountain_trail_energy([ project ]) > 0.1
  end

  test "base due hides a daily already rolled to tomorrow" do
    due = Struct.new(:repeat_daily?, :completed?, :scheduled_on).new(true, false, Date.current)
    later = Struct.new(:repeat_daily?, :completed?, :scheduled_on).new(true, false, Date.current + 1)
    done = Struct.new(:repeat_daily?, :completed?, :scheduled_on).new(true, true, Date.current)
    assert mountain_trail_base_due?(due)
    assert_not mountain_trail_base_due?(later)
    assert_not mountain_trail_base_due?(later)
    assert_not mountain_trail_base_due?(done)
  end

  test "base due battles includes past scheduled_on dailies for today card" do
    past = Struct.new(:day?, :holding?, :completed?, :repeat_daily?, :scheduled_on, :completed_at, :title).new(
      true, false, false, true, Date.yesterday, nil, "Read"
    )
    tomorrow = Struct.new(:day?, :holding?, :completed?, :repeat_daily?, :scheduled_on, :completed_at, :title).new(
      true, false, false, true, Date.current + 1, nil, "Later"
    )
    camp = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, :title).new(
      3, 0, 0, false, false, [ past, tomorrow ], 0.5, 0.7, "Base camp"
    )

    assert_equal [ past ], mountain_trail_base_due_battles([ camp ])

    card = mountain_trail_today_card(projects: [ camp ], open_battles: mountain_trail_base_due_battles([ camp ]), won_today: 0)
    assert_equal "win_next", card[:mode]
    assert_equal 1, card[:count]
  end

  test "done today uses completed_at for one-shot battles" do
    user = users(:one)
    seed_climb!(user, today_mission: "Ship auth")
    battle = user.strategy_goals.find_by!(horizon: "day", title: "Ship auth")
    assert_not mountain_trail_done_today?(battle, user: user)

    battle.complete!
    assert mountain_trail_done_today?(battle, user: user)
  end

  test "won today is false for one-shot won yesterday while done today stays true" do
    user = users(:one)
    seed_climb!(user, today_mission: "Yesterday win")
    battle = user.strategy_goals.find_by!(horizon: "day", title: "Yesterday win")
    battle.update!(completed_at: 1.day.ago)

    assert mountain_trail_done_today?(battle, user: user)
    assert_not mountain_trail_won_today?(battle, user: user)
  end

  test "done today uses today's todo for daily battles without setting completed_at" do
    user = users(:one)
    seed_climb!(user, today_mission: "Stretch daily")
    battle = user.strategy_goals.find_by!(horizon: "day", title: "Stretch daily")
    battle.update!(repeat: "daily")
    Strategy::CascadeToDaily.call(user: user, life_area: battle.life_area, from: Date.current, to: Date.current)
    todo = user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)

    assert_not mountain_trail_done_today?(battle, user: user)
    todo.update!(completed_at: Time.current)
    mountain_trail_preload_done_today!(user, [ battle ])
    assert mountain_trail_done_today?(battle, user: user)
    assert_nil battle.reload.completed_at
  end

  test "preload avoids per-row todo queries" do
    user = users(:one)
    seed_climb!(user, today_mission: "Query guard")
    battle = user.strategy_goals.find_by!(horizon: "day", title: "Query guard")
    battle.update!(repeat: "daily")
    Strategy::CascadeToDaily.call(user: user, life_area: battle.life_area, from: Date.current, to: Date.current)
    todo = user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)
    todo.update!(completed_at: Time.current)
    mountain_trail_preload_done_today!(user, [ battle ])

    queries = 0
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*_, payload|
      queries += 1 unless payload[:name] == "SCHEMA"
    end
    begin
      assert mountain_trail_done_today?(battle, user: user)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end
    assert_equal 0, queries
  end

  test "repeat weekday chip returns short labels and aria text for weekly battles" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Chip helper")
    project = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    battle = user.strategy_goals.create!(
      life_area: journey.life_area,
      life_journey: journey,
      parent: project,
      horizon: "day",
      title: "Weekly chip",
      scheduled_on: Date.current,
      repeat: "weekly",
      repeat_weekdays: [ 1, 3, 5 ],
      position: 9
    )

    chip = mountain_trail_repeat_weekday_chip(battle)
    assert_equal "M W F", chip[:label]
    assert_equal "Monday, Wednesday, Friday", chip[:aria_label]
    assert_nil mountain_trail_repeat_weekday_chip(project)
  end

  test "camp due hides weekly battles on off days" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Camp due weekly")
    project = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    off_day = (Date.current.wday + 1) % 7
    off_weekly = user.strategy_goals.create!(
      life_area: journey.life_area,
      life_journey: journey,
      parent: project,
      horizon: "day",
      title: "Off-day weekly",
      scheduled_on: Date.current,
      repeat: "weekly",
      repeat_weekdays: [ off_day ],
      position: 1
    )
    due_weekly = user.strategy_goals.create!(
      life_area: journey.life_area,
      life_journey: journey,
      parent: project,
      horizon: "day",
      title: "Due weekly",
      scheduled_on: Date.current,
      repeat: "weekly",
      repeat_weekdays: [ Date.current.wday ],
      position: 2
    )

    assert_not mountain_trail_camp_due?(off_weekly)
    assert mountain_trail_camp_due?(due_weekly)
    assert mountain_trail_camp_due?(project.children.find { |day| day.title == "Camp due weekly" })
  end

  test "camp open list excludes off-day weekly battles" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Weekly camp filter")
    project = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    off_day = (Date.current.wday + 1) % 7
    weekly = user.strategy_goals.create!(
      life_area: journey.life_area,
      life_journey: journey,
      parent: project,
      horizon: "day",
      title: "Off-day weekly",
      scheduled_on: Date.current,
      repeat: "weekly",
      repeat_weekdays: [ off_day ],
      position: 1
    )
    mountain_trail_preload_done_today!(user, project.children.select(&:day?))

    open = project.children.select(&:day?).select { |day| mountain_trail_camp_due?(day) }
      .reject { |day| mountain_trail_done_today?(day, user: user) }

    refute_includes open.map(&:id), weekly.id
  end

  test "camp progress excludes off-day weekly battles from open count" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Weekly progress")
    project = user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    off_day = (Date.current.wday + 1) % 7
    user.strategy_goals.create!(
      life_area: journey.life_area,
      life_journey: journey,
      parent: project,
      horizon: "day",
      title: "Off-day weekly",
      scheduled_on: Date.current,
      repeat: "weekly",
      repeat_weekdays: [ off_day ],
      position: 1
    )
    mountain_trail_preload_done_today!(user, project.children.select(&:day?))

    progress = mountain_trail_camp_progress(project, user: user)
    assert_equal 1, progress[:open]
    assert_equal 1, progress[:total]
  end

  test "camp progress counts daily wins as won today" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Camp progress")
    battle = user.strategy_goals.find_by!(horizon: "day", title: "Camp progress")
    project = battle.parent
    battle.update!(repeat: "daily")
    Strategy::CascadeToDaily.call(user: user, life_area: journey.life_area, from: Date.current, to: Date.current)
    todo = user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)
    mountain_trail_preload_done_today!(user, [ battle ])

    before = mountain_trail_camp_progress(project, user: user)
    assert_equal 1, before[:open]
    assert_equal 0, before[:won]

    todo.update!(completed_at: Time.current)
    mountain_trail_preload_done_today!(user, [ battle ])
    after = mountain_trail_camp_progress(project, user: user)
    assert_equal 0, after[:open]
    assert_equal 1, after[:won]
  end

  test "base habits are user-scoped like Today and require on_home" do
    user = users(:one)
    seed_climb!(user, today_mission: "Ship auth")
    journey = user.primary_focused_journey
    user.habits.destroy_all

    quantity = user.habits.create!(
      name: "Push-Ups",
      unit: "reps",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 25,
      quantity_checkin: true,
      life_journey_id: journey.id
    )
    binary = user.habits.create!(
      name: "Meditate",
      unit: "times",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 1,
      quantity_checkin: false,
      life_journey_id: journey.id
    )
    second_quantity = user.habits.create!(
      name: "Pages",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 10,
      quantity_checkin: true
    )
    other_journey = user.life_journeys.create!(
      life_area: journey.life_area,
      title: "Side climb",
      ideal_scene: "Elsewhere",
      current_reality: "Other",
      next_win: "Other win",
      gap_percent: 80,
      status: "active"
    )
    other_linked = user.habits.create!(
      name: "Other climb",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: true,
      stat_type: "growth",
      goal: 10,
      quantity_checkin: true,
      life_journey_id: other_journey.id
    )
    hidden = user.habits.create!(
      name: "Hidden home",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: true,
      show_on_home: false,
      stat_type: "growth",
      goal: 10,
      quantity_checkin: true,
      life_journey_id: journey.id
    )
    inactive = user.habits.create!(
      name: "Old habit",
      unit: "pages",
      points: 5,
      frequency: "daily",
      active: false,
      show_on_home: true,
      stat_type: "growth",
      goal: 10,
      quantity_checkin: true,
      life_journey_id: journey.id
    )

    habits = mountain_trail_base_habits(journey: journey, user: user)
    assert_equal [ quantity, binary, second_quantity, other_linked ].sort_by(&:id), habits.sort_by(&:id)
    refute_includes habits, hidden
    refute_includes habits, inactive

    other_habits = mountain_trail_base_habits(journey: other_journey, user: user)
    assert_equal habits.sort_by(&:id), other_habits.sort_by(&:id)
  end

  test "base habits returns empty when journey blank" do
    user = users(:one)
    assert_equal [], mountain_trail_base_habits(journey: nil, user: user)
  end

  test "camp sheet title strips first-climb Start prefix" do
    project = Struct.new(:title).new(I18n.t("strategy.first_climb.project_title", plan: "Learn guitar"))
    assert_equal "Learn guitar", mountain_trail_camp_sheet_title(project)
  end

  test "stage ordering wins over trail_y for current idle and focus helpers" do
    battle = Struct.new(:day?, :holding?, :completed?).new(true, false, false)
    summit = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: false, children: [ battle ], trail_x: 0.5, trail_y: 0.4)
    base = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, children: [ battle ], trail_x: 0.5, trail_y: 0.8)
    idle_summit = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 3, stage: 0, position: 0, completed?: false, pages_mode?: false, children: [], trail_x: 0.5, trail_y: 0.4)
    idle_base = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :children, :trail_x, :trail_y, keyword_init: true
    ).new(id: 4, stage: 1, position: 1, completed?: false, pages_mode?: false, children: [], trail_x: 0.5, trail_y: 0.8)

    assert_equal summit, mountain_trail_current_project([ summit, base ])
    assert_equal idle_summit, mountain_trail_idle_camp([ idle_summit, idle_base ])
    assert_equal summit, mountain_trail_focus_camp([ summit, base ])
  end

  test "next camp picks lowest open stage then position not trail_y" do
    lower_stage = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, :trail_x, :trail_y, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: false, holding?: false, trail_x: 0.5, trail_y: 0.55)
    higher_stage = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, :trail_x, :trail_y, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, holding?: false, trail_x: 0.5, trail_y: 0.8)

    assert_equal lower_stage, mountain_trail_next_camp([ higher_stage, lower_stage ])
  end

  test "next camp is nil when all camps are complete" do
    done = Struct.new(:id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true).new(
      id: 1, stage: 0, position: 0, completed?: true, pages_mode?: false, holding?: false
    )

    assert_nil mountain_trail_next_camp([ done ])
  end

  test "next camp uses lowest open stage among unfinished camps" do
    cleared = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: true, pages_mode?: false, holding?: false)
    current = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, holding?: false)
    later = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 3, stage: 2, position: 2, completed?: false, pages_mode?: false, holding?: false)

    assert_equal current, mountain_trail_next_camp([ cleared, current, later ])
  end

  test "next camp skips pages mode camps" do
    pages = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: true, holding?: false)
    battle = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, holding?: false)

    assert_equal battle, mountain_trail_next_camp([ pages, battle ])
  end

  test "next camp skips holding camps" do
    holding = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 1, stage: 0, position: 0, completed?: false, pages_mode?: false, holding?: true)
    open = Struct.new(
      :id, :stage, :position, :completed?, :pages_mode?, :holding?, keyword_init: true
    ).new(id: 2, stage: 1, position: 1, completed?: false, pages_mode?: false, holding?: false)

    assert_equal open, mountain_trail_next_camp([ holding, open ])
  end

  test "spine path d runs base to summit in viewBox space" do
    d = mountain_trail_spine_path_d
    assert_match(/\AM /, d)
    assert_includes d, "L "
    coords = d.delete_prefix("M ").split(" L ").map { |pair| pair.split.map(&:to_f) }
    first_y = coords.first.last
    last_y = coords.last.last
    assert_operator first_y, :>, 90
    assert_operator last_y, :<, 35
  end

  test "reveal camps use curve index delays without terrace metadata" do
    projects = reveal_test_projects(3)
    camps = mountain_trail_reveal_camps(projects)
    assert_equal 3, camps.size
    assert_equal [ 0, 150, 300 ], camps.map { |entry| entry[:delay_ms] }
    assert camps.none? { |entry| entry.key?(:terrace_index) }
  end

  test "reveal camps json encodes curve landing metadata" do
    projects = reveal_test_projects(3)
    parsed = JSON.parse(mountain_trail_reveal_camps_json(projects))
    assert_equal 3, parsed.size
    assert_equal [ "delay_ms", "id", "slot_index" ], parsed.first.keys.sort
  end

  test "map nodes follow Strategy::Trail, the newest flag first" do
    user = users(:one)
    Onboarding::Run.call(
      user: user,
      area_key: "career",
      title: "Ship",
      ideal_scene: "Live",
      current_reality: "Build",
      next_win: "Launch",
      today_mission: "Test",
      closer_percent: 20
    )
    journey = user.reload.primary_focused_journey
    area = journey.life_area
    goal = user.strategy_goals.for_kind("goal").roots.first || user.strategy_goals.create!(
      life_area: area, life_journey: journey, horizon: "goal", title: "Goal", position: 0
    )
    plan = user.strategy_goals.create!(
      life_area: area, life_journey: journey, parent: goal, horizon: "plan", title: "Path", position: 0
    )
    camps = 5.times.map do |index|
      plan.children.create!(
        user: user, life_area: area, life_journey: journey,
        horizon: "project", title: "Camp #{index}", position: index, stage: index
      )
    end
    camps[0].complete!

    trail = Strategy::Trail.for(plan: plan.reload)
    nodes = mountain_trail_map_nodes(trail)
    assert_operator nodes.size, :<=, 4
    assert_includes nodes.map(&:state), :current
    assert_equal camps[0].id, nodes.first.id
    assert_equal camps[1..3].map(&:id), mountain_trail_map_tents(trail).map(&:id)
  end

  test "map camps finished count matches completed plan camps" do
    user = users(:one)
    Onboarding::Run.call(
      user: user,
      area_key: "career",
      title: "Ship",
      ideal_scene: "Live",
      current_reality: "Build",
      next_win: "Launch",
      today_mission: "Test",
      closer_percent: 20
    )
    journey = user.reload.primary_focused_journey
    area = journey.life_area
    goal = user.strategy_goals.for_kind("goal").roots.first || user.strategy_goals.create!(
      life_area: area, life_journey: journey, horizon: "goal", title: "Goal", position: 0
    )
    plan = user.strategy_goals.create!(
      life_area: area, life_journey: journey, parent: goal, horizon: "plan", title: "Path", position: 0
    )
    2.times do |index|
      plan.children.create!(
        user: user, life_area: area, life_journey: journey,
        horizon: "project", title: "Camp #{index}", position: index
      ).tap(&:complete!)
    end
    plan.children.create!(
      user: user, life_area: area, life_journey: journey,
      horizon: "project", title: "Open", position: 2
    )
    trail = Strategy::Trail.for(plan: plan.reload)
    assert_equal 2, mountain_trail_map_camps_finished_count(trail)
  end

  test "camps_finished pluralizes in English without missing translation" do
    text = I18n.t("strategy.rpg.trail.camps_finished", count: 5, locale: :en)
    assert_includes text, "5"
    refute_match(/translation_missing/, text)
  end

  test "intro camp positions match builtin tent slots as percent left and top" do
    positions = mountain_trail_intro_camp_positions(3)
    assert_equal 3, positions.size
    MountainTrailHelper::BUILTIN_TENT_SLOTS.first(3).each_with_index do |slot, index|
      pos = positions[index]
      assert_in_delta slot[:x], pos[:x], 0.0001
      assert_in_delta slot[:y], pos[:y], 0.0001
      assert_in_delta slot[:x] * 100, pos[:left], 0.0001
      assert_in_delta slot[:y] * 100, pos[:top], 0.0001
    end
  end

  test "builtin map layout uses fixed tent slots bottom-up" do
    nodes = [
      Strategy::Trail::Node.new(id: 1, title: "A", state: :done, pct: 100, position: 0, record: nil, y: 80),
      Strategy::Trail::Node.new(id: 2, title: "B", state: :current, pct: 10, position: 1, record: nil, y: 50),
      Strategy::Trail::Node.new(id: 3, title: "C", state: :locked, pct: 0, position: 2, record: nil, y: 20),
      Strategy::Trail::Node.new(id: 4, title: "D", state: :locked, pct: 0, position: 3, record: nil, y: 10)
    ]
    slots = nodes.map { |node| mountain_trail_map_layout_slot(node, nodes, builtin_map: true) }
    MountainTrailHelper::MAP_TENT_SLOTS.each_with_index do |expected, index|
      assert_in_delta expected[:y], slots[index][:y], 0.001
      assert_in_delta expected[:x], slots[index][:x], 0.001
      assert_in_delta expected[:width], slots[index][:width_frac], 0.001
    end
  end

  test "builtin tent slots order bottom widest then middle then top at 360px" do
    viewport_w = 360
    widths_px = MountainTrailHelper::BUILTIN_TENT_SLOTS.map do |slot|
      scale = slot[:width] / MountainTrailHelper::BUILTIN_TENT_WIDTH_REF
      28.0 * scale * (viewport_w / viewport_w)
    end
    assert_operator widths_px[0], :>, widths_px[1]
    assert_operator widths_px[1], :>, widths_px[2]
  end

  test "builtin middle and top tent slots use fixed centre x" do
    middle, top = MountainTrailHelper::BUILTIN_TENT_SLOTS.drop(1)
    assert_in_delta 0.480, middle[:x], 0.001
    assert_in_delta 0.478, top[:x], 0.001
  end

  test "builtin middle tent base sits on trail curve at its x" do
    middle = MountainTrailHelper::BUILTIN_TENT_SLOTS[1]
    top_y = MountainTrailHelper::BUILTIN_TENT_SLOTS[2][:y]
    bottom_y = MountainTrailHelper::BUILTIN_TENT_SLOTS[0][:y]
    curve_y = MountainTrailHelper::AutoSlot.y_for_x(middle[:x], between: [ top_y, bottom_y ], prefer_y: 0.680)
    assert curve_y, "expected trail y for x=#{middle[:x]}"
    assert_in_delta curve_y, middle[:y], 0.0005
    assert_in_delta middle[:x], MountainTrailHelper::AutoSlot.x_for(middle[:y]), 0.002
  end

  test "builtin tent slots leave vertical room for captions at 360px wide" do
    viewport_w = 360
    viewport_h = viewport_w * MountainTrailHelper::MAP_ASPECT_HEIGHT / MountainTrailHelper::MAP_ASPECT_WIDTH.to_f
    caption_px = 28
    margin_px = 4
    slots = MountainTrailHelper::BUILTIN_TENT_SLOTS

    (0...(slots.size - 1)).each do |index|
      lower = slots[index]
      upper = slots[index + 1]
      tent_h_px = lower[:width] * viewport_w * MountainTrailHelper::TENT_CSS_HEIGHT_OVER_WIDTH
      gap_px = (lower[:y] - upper[:y]) * viewport_h
      required_px = tent_h_px + caption_px + margin_px
      if index == 1
        mid_scale = lower[:width] / MountainTrailHelper::BUILTIN_TENT_WIDTH_REF
        top_scale = upper[:width] / MountainTrailHelper::BUILTIN_TENT_WIDTH_REF
        ring_above_px = (MountainTrailHelper::MAP_CAMP_RING_SIZE_PX * 0.52 + MountainTrailHelper::MAP_CAMP_RING_R) * mid_scale
        top_tent_above_px = 28 * top_scale
        top_caption_below_px = caption_px
        required_px = top_tent_above_px + top_caption_below_px + margin_px + ring_above_px
      end
      assert_operator gap_px, :>=, required_px - 1,
                      "slot #{index} caption should clear slot #{index + 1} tent at 360px"
    end
  end

  test "map camps shrink towards the peak and stay above the campfire" do
    slots = MountainTrailHelper::MAP_TENT_SLOTS
    assert_equal Strategy::Trail::VISIBLE_MAX, slots.size
    assert_operator slots.first[:y], :<, 0.62
    assert_operator slots.last[:y], :>, MountainTrailHelper::MAP_PEAK_Y + 0.1
    slots.each_cons(2) do |lower, upper|
      assert_operator lower[:width], :>, upper[:width]
      photo_h = 360.0 * MountainTrailHelper::MAP_PHOTO_HEIGHT / MountainTrailHelper::MAP_PHOTO_WIDTH
      assert_operator (lower[:y] - upper[:y]) * photo_h, :>=, 58
    end
  end

  test "the map frame has the shape of the photo it shows" do
    own_photo = Struct.new(:attached?).new(true)
    assert_equal "1080 / 1830", mountain_trail_map_aspect(nil)
    assert_equal "1024 / 1536", mountain_trail_map_aspect(Struct.new(:mountain_photo).new(own_photo))
  end

  test "every camp colour has its own tent picture" do
    StrategyGoal::PICKER_COLOR_KEYS.each do |key|
      assert Rails.root.join("app/assets/images/camp_tent_#{key}.webp").exist?
      assert_includes mountain_trail_tent_image_path(key), "camp_tent_#{key}"
    end
    assert_includes mountain_trail_tent_image_path(nil), "camp_tent_green"
  end

  test "builtin map single camp uses nearest bottom slot" do
    one = [ Strategy::Trail::Node.new(id: 1, title: "A", state: :current, pct: 0, position: 0, record: nil, y: 0) ]
    slot = mountain_trail_map_layout_slot(one.first, one, builtin_map: true)
    assert_in_delta MountainTrailHelper::MAP_TENT_SLOTS[0][:y], slot[:y], 0.001
    assert_in_delta MountainTrailHelper::MAP_TENT_SLOTS[0][:width], slot[:width_frac], 0.001
  end

  test "custom map layout uses lower slots of the four-peg ladder" do
    one = [ Strategy::Trail::Node.new(id: 1, title: "A", state: :current, pct: 0, position: 0, record: nil, y: 0) ]
    slot = mountain_trail_map_layout_slot(one.first, one, builtin_map: false)
    assert_in_delta MountainTrailHelper::TRAIL_Y_MAX, slot[:y], 0.001

    two = [
      Strategy::Trail::Node.new(id: 1, title: "A", state: :done, pct: 100, position: 0, record: nil, y: 80),
      Strategy::Trail::Node.new(id: 2, title: "B", state: :current, pct: 0, position: 1, record: nil, y: 50)
    ]
    slots = two.map { |node| mountain_trail_map_layout_slot(node, two, builtin_map: false) }
    assert_in_delta MountainTrailHelper::TRAIL_Y_MAX, slots[0][:y], 0.001
    slot_two_y = MountainTrailHelper::AutoSlot.y_for(2, MountainTrailHelper::MAP_LAYOUT_SLOTS)
    assert_in_delta slot_two_y, slots[1][:y], 0.001
  end

  test "camps ahead counts uncleared nodes after current" do
    nodes = (0...6).map do |index|
      Strategy::Trail::Node.new(
        id: index + 1, title: "C#{index}", state: :locked, pct: 0, position: index, record: nil, y: 0
      )
    end
    nodes[0].state = :done
    nodes[1].state = :current
    trail = Strategy::Trail::Result.new(
      nodes: nodes,
      visible_nodes: nodes[0..2],
      current_node: nodes[1],
      progress: 0,
      next_node: nodes[2],
      plan: nil,
      label: ""
    )
    assert_equal 4, mountain_trail_map_camps_ahead_count(trail)
  end

  test "map tent height frac uses css triangle aspect" do
    nodes = (0...3).map do |index|
      Strategy::Trail::Node.new(
        id: index + 1, title: "C#{index}", state: :locked, pct: 0, position: index, record: nil, y: 0
      )
    end
    nodes[0].state = :current

    base_w = mountain_trail_map_tent_width_frac(nodes[0], nodes, builtin_map: true)
    top_w = mountain_trail_map_tent_width_frac(nodes[2], nodes, builtin_map: true)
    base_h = mountain_trail_map_tent_height_frac(nodes[0], nodes, builtin_map: true)
    top_h = mountain_trail_map_tent_height_frac(nodes[2], nodes, builtin_map: true)

    assert_in_delta base_w * MountainTrailHelper::TENT_CSS_HEIGHT_OVER_WIDTH, base_h, 0.0001
    assert_in_delta top_w / base_w, top_h / base_h, 0.0001
  end

  test "builtin tent width does not depend on camp state" do
    nodes = [
      Strategy::Trail::Node.new(id: 1, title: "A", state: :current, pct: 0, position: 0, record: nil, y: 80),
      Strategy::Trail::Node.new(id: 2, title: "B", state: :locked, pct: 0, position: 1, record: nil, y: 20)
    ]
    current_w = mountain_trail_map_tent_width_frac(nodes[0], nodes, builtin_map: true)
    locked_w = mountain_trail_map_tent_width_frac(nodes[1], nodes, builtin_map: true)
    assert_in_delta MountainTrailHelper::MAP_TENT_SLOTS[0][:width], current_w, 0.001
    assert_in_delta MountainTrailHelper::MAP_TENT_SLOTS[1][:width], locked_w, 0.001
    assert_equal 1.0, mountain_trail_map_peg_scale(nodes[0], nodes, builtin_map: true)
  end

  test "picker fill var for all tags and nil" do
    expected = {
      nil => "var(--lp-picker-green)",
      "green" => "var(--lp-picker-green)",
      "amber" => "var(--lp-picker-amber)",
      "purple" => "var(--lp-picker-purple)",
      "blue" => "var(--lp-picker-blue)",
      "teal" => "var(--lp-picker-blue)",
      "coral" => "var(--lp-picker-amber)",
      "pink" => "var(--lp-picker-purple)",
      "gray" => "var(--lp-picker-green)"
    }

    expected.each do |tag, fill|
      project = StrategyGoal.new(color_key: tag)
      assert_equal fill, mountain_trail_picker_fill(project), "tag #{tag.inspect}"
      assert_equal fill, mountain_trail_picker_fill(tag), "tag #{tag.inspect} direct"
    end
  end

  test "map ring stroke is at least 2px" do
    assert_operator mountain_trail_map_ring_stroke_px(0.1), :>=, 2.0
    assert_in_delta 4.0, mountain_trail_map_ring_stroke_px(1.0), 0.01
  end

  test "custom peg scale ignores current state and floors at 0.75 on peak-side tents" do
    nodes = (0...4).map do |index|
      Strategy::Trail::Node.new(
        id: index + 1, title: "C#{index}", state: :locked, pct: 0, position: index, record: nil, y: 0
      )
    end
    nodes[0].state = :current
    nodes[3].state = :current
    peak_scale = mountain_trail_map_peg_scale(nodes[3], nodes, builtin_map: false)
    base_scale = mountain_trail_map_peg_scale(nodes[0], nodes, builtin_map: false)
    assert_in_delta 0.75, peak_scale, 0.001
    assert_operator base_scale, :>, peak_scale
  end

  test "reveal camps stagger base to summit by delay" do
    camps = (0...3).map do |stage|
      Struct.new(:id, :stage, :position, :completed?, :holding?, :title, keyword_init: true).new(
        id: stage + 1, stage: stage, position: 0, completed?: false, holding?: false, title: "C#{stage}"
      )
    end

    reveal = mountain_trail_reveal_camps(camps)
    assert reveal.all? { |entry| entry.key?(:delay_ms) }
    assert reveal.map { |entry| entry[:delay_ms] }.each_cons(2).all? { |a, b| b >= a }
  end

  test "the camps page keeps open camps in order and finished camps apart" do
    done = Struct.new(:id, :stage, :position, :completed?, :holding?, keyword_init: true).new(
      id: 1, stage: 0, position: 0, completed?: true, holding?: false
    )
    open_a = Struct.new(:id, :stage, :position, :completed?, :holding?, keyword_init: true).new(
      id: 2, stage: 1, position: 1, completed?: false, holding?: false
    )
    open_b = Struct.new(:id, :stage, :position, :completed?, :holding?, keyword_init: true).new(
      id: 3, stage: 1, position: 2, completed?: false, holding?: false
    )
    projects = [ done, open_a, open_b ]

    active = mountain_trail_arrange_active_camps(projects.reverse)
    assert_equal [ 2, 3 ], active.map(&:id)
    assert_equal({ 2 => :here, 3 => :next }, mountain_trail_arrange_places(active))

    finished = mountain_trail_arrange_finished_camps(projects)
    assert_equal [ 1 ], finished.map(&:id)
  end

  test "visible camp ids match Strategy::Trail visible_nodes" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Ship auth")
    plan = user.strategy_goals.for_kind("goal").roots.first.children.for_kind("plan").not_holding.ordered.first
    trail = Strategy::Trail.for(plan: plan.reload)

    assert_equal trail.visible_nodes.map(&:id), mountain_trail_visible_camp_ids(trail)
  end

  test "next arrange stage follows max stage" do
    projects = reveal_test_projects(3)
    assert_equal 3, mountain_trail_next_arrange_stage(projects)
    assert_equal 0, mountain_trail_next_arrange_stage([])
  end

  test "summit reached when all path camps are completed" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Ship")
    plan = user.strategy_goals.for_kind("goal").roots.first.children.for_kind("plan").not_holding.ordered.first
    project = plan.children.for_kind("project").not_holding.first
    project.complete!

    assert mountain_trail_summit_reached?(plan: plan.reload)
  end

  test "summit not reached with zero camps" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Ship")
    plan = user.strategy_goals.for_kind("goal").roots.first.children.for_kind("plan").not_holding.ordered.first
    plan.children.for_kind("project").destroy_all

    refute mountain_trail_summit_reached?(plan: plan.reload)
  end

  test "the camps page shows from the first camp on" do
    user = users(:one)
    journey = seed_climb!(user, today_mission: "Ship auth")
    plan = user.strategy_goals.for_kind("goal").roots.first.children.for_kind("plan").not_holding.ordered.first
    trail = Strategy::Trail.for(plan: plan.reload)

    assert_equal 1, mountain_trail_all_projects(trail).size
    assert mountain_trail_show_arrange_camps?(trail: trail, plan: plan)

    plan.children.create!(
      user: user,
      life_area: journey.life_area,
      life_journey: journey,
      horizon: "project",
      title: "Second camp",
      position: 1,
      stage: 1
    )
    trail_two = Strategy::Trail.for(plan: plan.reload)
    assert mountain_trail_show_arrange_camps?(trail: trail_two, plan: plan)
    refute mountain_trail_show_arrange_camps?(trail: trail_two, plan: plan, first_camp_reveal: true)
  end

  private

  test "base pills stay empty when journey has no habits even if daily battles are due" do
    @user = users(:one)
    seed_climb!(@user, area_key: "career", title: "Ship", today_mission: "Test")
    journey = @user.reload.primary_focused_journey
    area = journey.life_area
    goal = @user.strategy_goals.for_kind("goal").roots.first
    plan = goal.children.find(&:plan?)
    project = plan.children.for_kind("project").first
    @user.habits.destroy_all
    project.children.create!(
      user: @user, life_area: area, life_journey: journey,
      horizon: "day", title: "Pitch the tent", scheduled_on: Date.current,
      position: 0, repeat: "daily"
    )

    pills = mountain_trail_base_pills(journey: journey, projects: [ project ], user: @user)

    assert_empty pills[:items]
    assert_equal 0, pills[:total]
  end

  test "picker color maps stored tags to the four camp colours" do
    assert_equal "green", mountain_trail_picker_color_key(nil)
    assert_equal "green", mountain_trail_picker_color_key("")
    assert_equal "green", mountain_trail_picker_color_key("green")
    assert_equal "amber", mountain_trail_picker_color_key("amber")
    assert_equal "purple", mountain_trail_picker_color_key("purple")
    assert_equal "blue", mountain_trail_picker_color_key("blue")
    assert_equal "blue", mountain_trail_picker_color_key("teal")
    assert_equal "amber", mountain_trail_picker_color_key("coral")
    assert_equal "purple", mountain_trail_picker_color_key("pink")
    assert_equal "green", mountain_trail_picker_color_key("gray")
  end

  def reveal_test_projects(count)
    (0...count).map do |index|
      Struct.new(:id, :stage, :position, :completed?, :holding?, :trail_x, :trail_y, :title, keyword_init: true).new(
        id: index + 1,
        stage: index,
        position: 0,
        completed?: false,
        holding?: false,
        trail_x: 0.5,
        trail_y: 0.55,
        title: "Camp #{index + 1}"
      )
    end
  end
end
