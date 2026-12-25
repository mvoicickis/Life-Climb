# frozen_string_literal: true

require "test_helper"

# The "Next" card on the Mountain always shows the battle that is really next, without a reload.
class NextCardTest < ActionDispatch::IntegrationTest
  setup do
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
    @first = plant!("project", "Get piano", @plan)
    @second = plant!("project", "Tent test", @plan)
    @first.update_columns(stage: 0, position: 0)
    @second.update_columns(stage: 1, position: 1)
  end

  test "a camp without a battle for today does not hide a battle in the next camp" do
    battle!(@first, "Find a piano", repeat: "weekly", repeat_weekdays: [ (Date.current.wday + 1) % 7 ])
    battle!(@second, "Put up the tent")

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)

    assert_response :success
    assert_select "#trail-dock", text: /Tent test\s+Put up the tent/
  end

  test "a camp with all battles won asks to be finished, then the next battle comes" do
    battle!(@first, "Put up the tent")
    battle!(@second, "Find a piano", completed_at: Time.current)

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)

    assert_select "#trail-dock [data-camp-id='#{@second.id}'] form[action='#{strategy_goal_manual_completion_path(@second)}'] button",
                  text: "Finish camp"
    assert_equal [ "trail-camp-#{@second.id}" ], css_select("#trail-camps .is-current").map { |tent| tent["id"] }

    post strategy_goal_manual_completion_path(@second), as: :turbo_stream

    film = css_select("turbo-stream[action=finish_trail_camp]").first
    assert_equal [ @second.id.to_s, "You did it! 🎉", "Camp finished ✓" ], film.to_h.values_at("camp_id", "words", "sign")
    assert_match "Put up the tent", card
    assert_match "“Tent test” is finished", response.body
    assert_no_match(/translation[_ ]missing/i, response.body)

    delete strategy_goal_manual_completion_path(@second), as: :turbo_stream

    assert_match "Finish camp", card
    assert_match %(action="update" target="trail-map-toast"), response.body
    assert_not @second.reload.completed?
  end

  test "winning the last battle on the card brings the finish button" do
    battle = battle!(@first, "Find a piano")

    post battle_win_path(battle), params: { source: "camp_sheet" }, as: :turbo_stream

    assert_match "Finish camp", card
  end

  test "the lower camp still comes first" do
    battle!(@first, "Find a piano")
    battle!(@second, "Put up the tent")

    get life_journey_path(@journey, goal_id: @goal.id, plan_id: @plan.id)

    assert_select "#trail-dock", text: /Get piano\s+Find a piano/
  end

  test "a new battle and a new name show on the card right away" do
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: @second.id,
      horizon: "day", scheduled_on: Date.current, repeat: "none", title: "Put up the tent"
    }, as: :turbo_stream
    assert_response :success
    assert_match "Put up the tent", card

    battle = @second.children.for_kind("day").find_by!(title: "Put up the tent")
    patch strategy_goal_path(battle), params: { title: "Light the fire" }, as: :turbo_stream
    assert_response :success
    assert_match "Light the fire", card
    assert_no_match "Put up the tent", card
  end

  test "a deleted battle leaves the card, the tent and the list" do
    battle!(@second, "Put up the tent")
    gone = battle!(@second, "Light the fire")
    gone.update_columns(position: 0)
    @second.children.where.not(id: gone.id).update_all(position: 1)

    delete strategy_goal_path(gone), as: :turbo_stream

    assert_response :success
    assert_match "Put up the tent", card
    assert_no_match "Light the fire", card
    assert_match "1 battle ready", css_select("turbo-stream[target='trail-battles-#{@second.id}']").to_s
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test "after the last battle is deleted, the camp asks for the first one again" do
    gone = battle!(@second, "Light the fire")

    delete strategy_goal_path(gone), as: :turbo_stream

    camp = css_select("turbo-stream[target='trail-battles-#{@second.id}']").to_s
    assert_match "Add your first battle", camp
    assert_no_match "is-lit", camp
    assert_match "trail-toast-host", response.body
  end

  private

  def card
    css_select("turbo-stream[target='trail-dock']").to_s
  end

  def plant!(horizon, title, parent = nil)
    post strategy_goals_path, params: {
      life_area_id: @area.id, life_journey_id: @journey.id, parent_id: parent&.id, horizon: horizon, title: title
    }.compact
    @user.strategy_goals.for_kind(horizon).order(:id).last
  end

  def battle!(camp, title, **more)
    camp.children.create!(user: @user, life_area: @area, life_journey: @journey, horizon: "day",
                          title: title, scheduled_on: Date.current, position: camp.children.count, **more)
  end
end
