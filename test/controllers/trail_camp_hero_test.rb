# frozen_string_literal: true

require "test_helper"

# The big tent on top of an open camp: the ring, the light, the name and the small line under it.
class TrailCampHeroTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  setup do
    travel_to Time.zone.local(2026, 12, 25, 12)
    @user = users(:one)
    sign_in_as @user
    allow_extra_climbs!(@user)
    Onboarding::Run.call(
      user: @user, area_key: "career", title: "Get fit", ideal_scene: "Fit", current_reality: "Tired",
      next_win: "Run", today_mission: "Walk", closer_percent: 20
    )
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    @goal = plant!("goal", "Get fit")
    @plan = plant!("plan", "Main path", @goal)
    @camp = plant!("project", "First 5K", @plan)
    @hero = "#trail-camp-hero-#{@camp.id}"
  end

  test "an empty camp has a dark tent and an empty ring" do
    open_mountain

    assert_select "#{@hero}.is-lit", count: 0
    assert_select "#trail-camp-#{@camp.id}.is-map-tent", count: 1
    assert_select "#trail-camp-#{@camp.id}.is-lit", count: 0
    assert_select "#{@hero} .lp-camp-hero__ring-won", count: 0
    assert_select "#{@hero} .lp-camp-hero__title", text: "First 5K"
    assert_equal "", css_select("#{@hero} .lp-camp-hero__line").first.inner_html
    assert_no_match(/next stop/i, css_select(@hero).to_s)
  end

  test "the first battle turns the light on, and half won fills half the ring" do
    battle!("Run")
    battle!("Buy shoes", completed_at: Time.current)
    open_mountain

    assert_select "#{@hero}.is-lit"
    assert_select "#trail-camp-#{@camp.id}.is-lit .lp-trail-camp__light img", count: 1
    assert_equal "50.0", css_select("#{@hero} .lp-camp-hero__ring-won").first["stroke-dashoffset"]
    assert_select "#{@hero} .lp-camp-hero__line", text: "1 battle ready, 1 won"
    assert_select "#trail-camp-won-#{@camp.id} button", text: /1 battle won/
  end

  test "a camp with a date shows the date instead" do
    battle!("Run")
    @camp.update!(aim_on: @user.local_today + 14)
    open_mountain
    assert_select "#{@hero} .lp-camp-hero__line", text: "8 January, 14 days to go"

    @camp.update!(aim_on: @user.local_today - 3)
    open_mountain
    assert_select "#{@hero} .lp-camp-hero__line", text: "22 December"
  end

  test "a win draws the ring and the won row again" do
    battle = battle!("Run")
    battle!("Buy shoes")
    battle!("Stretch")

    post battle_win_path(battle), params: { source: "camp_sheet" }, as: :turbo_stream

    assert_response :success
    assert_select "turbo-stream[action=replace][method=morph][target=?]", "trail-camp-hero-#{@camp.id}", count: 1
    assert_select "turbo-stream[action=replace][target=?]", "trail-camp-won-#{@camp.id}", count: 1
    assert_includes response.body, "2 battles ready, 1 won"
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test "the tent on the mountain knows today's wins, for the stars" do
    old = battle!("Old", completed_at: 2.days.ago)
    won = battle!("Run", completed_at: Time.current)
    battle!("Buy shoes")
    open_mountain

    tent = css_select("#trail-camp-#{@camp.id}").first
    assert_equal [ "#{won.id}-20261225", "2", "3" ], tent.to_h.values_at("data-won", "data-done", "data-total")
    assert_no_match(/#{old.id}-/, tent["data-won"])
    assert_select "#mountain-trail[data-controller~=trail-stars]"
  end

  test "a win tells the tent on the mountain, and undo takes it back" do
    battle = battle!("Run")
    battle!("Buy shoes")

    post battle_win_path(battle), params: { source: "camp_sheet" }, as: :turbo_stream
    stream = css_select("turbo-stream[action=refresh_trail_tent][target='trail-camp-#{@camp.id}']")
    assert_equal 1, stream.size
    assert_equal [ "#{battle.id}-20261225", "1", "2" ], stream.first.to_h.values_at("won", "done", "total")
    assert_match(/lp-trail-camp__ring-fg/, stream.to_s)

    post battle_reopen_path(battle), as: :turbo_stream
    stream = css_select("turbo-stream[action=refresh_trail_tent][target='trail-camp-#{@camp.id}']")
    assert_equal [ "", "0", "2" ], stream.first.to_h.values_at("won", "done", "total")
  end

  test "only the camp of the next card is bright on the mountain" do
    battle!("Run", repeat: "weekly", repeat_weekdays: [ (Date.current.wday + 1) % 7 ])
    other = plant!("project", "Read more", @plan)
    @camp = other
    battle!("Read 5 pages")
    open_mountain

    assert_equal [ "trail-camp-#{other.id}" ], css_select("#trail-camps .lp-trail-camp.is-current").map { |tent| tent["id"] }
    assert_select "#trail-dock [data-camp-id='#{other.id}']"
    assert_select ".lp-trail-camps-sign__count", count: 0
  end

  test "the camps sign counts the camps to go when they do not all fit" do
    5.times { |number| plant!("project", "Camp #{number}", @plan) }
    open_mountain

    assert_select "#trail-camps .lp-trail-camp", count: 4
    assert_select ".lp-trail-camps-sign__count", text: "6"
  end

  test "edit camp draws the tent in its new colour" do
    patch strategy_goal_path(@camp), params: { camp_edit: "1", title: "Run", color_key: "purple" }, as: :turbo_stream

    assert_response :success
    assert_select "turbo-stream[target=?]", "trail-camp-hero-#{@camp.id}", count: 1
    assert_match(/camp_tent_purple/, css_select("turbo-stream[target='trail-camp-hero-#{@camp.id}']").to_s)
  end

  private

  def plant!(horizon, title, parent = nil)
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: parent&.id, horizon: horizon, title: title
    }.compact
    @user.strategy_goals.for_kind(horizon).order(:id).last
  end

  def open_mountain
    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)
    assert_response :success
    assert_no_match(/translation[_ ]missing/i, css_select(@hero).to_s)
  end

  def battle!(title, **more)
    @camp.children.create!(user: @user, life_area: @area, life_journey: @journey, horizon: "day",
                           title: title, scheduled_on: Date.current, position: @camp.children.count, **more)
  end
end
