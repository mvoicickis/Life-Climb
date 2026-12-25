# frozen_string_literal: true

require "test_helper"

class StrategyGoalRestoresControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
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
  end

  test "restores stashed project within ttl" do
    project = @user.strategy_goals.create!(
      title: "Undo me", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 99, color_key: "teal",
      trail_x: 0.5, trail_y: 0.6
    )
    delete strategy_goal_path(project)
    assert_nil StrategyGoal.find_by(id: project.id)

    assert_difference -> { @user.strategy_goals.where(title: "Undo me").count }, 1 do
      post strategy_goal_restores_path
    end
    assert_response :redirect
  end

  test "undo brings back the camp with its own date" do
    project = @user.strategy_goals.create!(
      title: "Undo my date", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 99, aim_on: Date.new(2027, 1, 8)
    )
    delete strategy_goal_path(project)
    post strategy_goal_restores_path

    assert_equal Date.new(2027, 1, 8), @user.strategy_goals.find_by!(title: "Undo my date").aim_on
  end

  test "restoring deleted project reparents battles from holding" do
    holding = Strategy::HoldingProject.ensure!(user: @user, journey: @journey)
    loose = holding.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Always loose", scheduled_on: Date.current, position: 0
    )
    project = @user.strategy_goals.create!(
      title: "Camp with fight", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 1, stage: 1
    )
    battle = project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Move back", scheduled_on: Date.current, position: 0
    )

    delete strategy_goal_path(project)
    assert_equal holding.id, battle.reload.parent_id

    post strategy_goal_restores_path
    restored = @user.strategy_goals.find_by!(title: "Camp with fight")
    assert_not_equal project.id, restored.id
    assert_equal restored.id, battle.reload.parent_id
    assert_equal holding.id, loose.reload.parent_id
  end

  test "undo gives a deleted battle its numbers back" do
    camp = @user.strategy_goals.create!(
      title: "Read more", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 1, stage: 1
    )
    battle = camp.children.create!(
      user: @user, life_area: @area, life_journey: @journey, horizon: "day", title: "Read pages",
      scheduled_on: Date.current, position: 0, quantity_kind: "up", unit: "pages"
    )
    log = Strategy::Quantity::Log.call(project: battle, amount: 20, user: @user)

    delete strategy_goal_path(battle)
    assert_nil log.reload.strategy_goal_id
    assert_equal "Read pages", log.goal_snapshot["title"]

    post strategy_goal_restores_path
    restored = @user.strategy_goals.find_by!(title: "Read pages")
    assert_equal restored.id, log.reload.strategy_goal_id
    assert_nil log.goal_snapshot
    assert_equal 20, restored.current_amount.to_i
  end

  test "undo gives a deleted battle its wins back and counts them once" do
    camp = @user.strategy_goals.create!(
      title: "Read more", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 1, stage: 1
    )
    battle = camp.children.create!(
      user: @user, life_area: @area, life_journey: @journey, horizon: "day", title: "Buy a book",
      scheduled_on: Date.current, position: 0, completed_at: Time.current
    )
    won = -> { Stats::BattleWins.call(user: @user.reload).all_time_total }
    before = won.call

    delete strategy_goal_path(battle)
    assert_equal before, won.call

    post strategy_goal_restores_path
    assert_equal before, won.call
    assert_equal 0, @user.daily_todos.where.not(kept_goal_id: nil).count
  end

  test "restored project keeps stage position and completed state" do
    project = @user.strategy_goals.create!(
      title: "Placed camp", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 2, stage: 1,
      completed_at: 1.hour.ago
    )
    delete strategy_goal_path(project)

    post strategy_goal_restores_path
    restored = @user.strategy_goals.find_by!(title: "Placed camp")
    assert_equal 1, restored.stage
    assert_equal 2, restored.position
    assert restored.completed?
  end

  test "restore does not duplicate today todos for reparented battles" do
    project = @user.strategy_goals.create!(
      title: "Todo camp", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 0, stage: 0
    )
    battle = project.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: "Today fight", scheduled_on: Date.current, position: 0
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    count_before = @user.daily_todos.where(strategy_goal_id: battle.id, scheduled_on: Date.current).count

    delete strategy_goal_path(project)
    post strategy_goal_restores_path

    count_after = @user.daily_todos.where(strategy_goal_id: battle.id, scheduled_on: Date.current).count
    assert_equal count_before, count_after
    assert_equal 1, count_after
  end

  test "deleting a camp packs its tent up and undo lets it fall again, without a reload" do
    camp_with_battle!("Read more", "Read 5 pages")
    camp, battle = camp_with_battle!("Get strong", "Train")

    delete strategy_goal_path(camp), as: :turbo_stream
    assert_response :success
    pack = css_select("turbo-stream[action='pack_trail_camp']").first
    assert_equal camp.id.to_s, pack["camp_id"]
    assert_equal "mountain-trail", pack["target"]
    # Everything that changes the mountain waits inside, behind the film.
    assert_equal 1, css_select("turbo-stream[target='trail-map-camps']").size
    assert_match %r{action="pack_trail_camp".*trail-map-camps.*trail-sheet-camp-#{camp.id}.*“Get strong” is deleted}m, response.body
    assert_no_match "trail-toast-host", response.body
    assert_select "form[action='#{strategy_goal_restores_path}'][data-turbo='true']", count: 1

    travel 15.seconds
    post strategy_goal_restores_path, as: :turbo_stream
    assert_response :success
    restored = @user.strategy_goals.find_by!(title: "Get strong")
    assert_equal restored.id, battle.reload.parent_id
    assert_select "turbo-stream[action='land_trail_camp'][camp-id='#{restored.id}']", count: 1
    assert_match %(id="trail-sheet-camp-#{restored.id}"), response.body
    assert_match %(id="trail-battle-#{battle.id}"), response.body
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test "undo that comes too late says so" do
    camp, = camp_with_battle!("Get strong", "Train")
    delete strategy_goal_path(camp), as: :turbo_stream

    travel 1.minute
    post strategy_goal_restores_path, as: :turbo_stream
    assert_response :unprocessable_entity
    assert_select "turbo-stream[target='trail-map-toast']", count: 1
    assert_match "Too late to undo.", response.body
    assert_nil @user.strategy_goals.find_by(title: "Get strong")
  end

  test "undo of a battle goes back to its open camp" do
    camp, battle = camp_with_battle!("Get strong", "Train")
    delete strategy_goal_path(battle), as: :turbo_stream
    post strategy_goal_restores_path

    assert_match "open_camp=#{camp.id}", response.location
    assert_nil flash[:notice]
  end

  test "missing stash redirects with alert" do
    post strategy_goal_restores_path
    assert_response :redirect
  end

  test "restores stashed weekly day battle with weekdays" do
    project = @user.strategy_goals.create!(
      title: "Camp", horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 0
    )
    battle = @user.strategy_goals.create!(
      title: "Guitar", horizon: "day", parent: project,
      life_area: @area, life_journey: @journey, position: 0,
      scheduled_on: Date.current, repeat: "weekly", repeat_weekdays: [ 1, 3, 5 ]
    )
    delete strategy_goal_path(battle)
    assert_nil StrategyGoal.find_by(id: battle.id)

    post strategy_goal_restores_path
    assert_response :redirect
    restored = @user.strategy_goals.find_by!(title: "Guitar")
    assert restored.repeat_weekly?
    assert_equal [ 1, 3, 5 ], restored.repeat_weekdays_array
  end

  private

  def camp_with_battle!(title, battle_title)
    camp = @user.strategy_goals.create!(
      title: title, horizon: "project", parent: @plan,
      life_area: @area, life_journey: @journey, position: 0
    )
    battle = camp.children.create!(
      user: @user, life_area: @area, life_journey: @journey,
      horizon: "day", title: battle_title, scheduled_on: Date.current, position: 0
    )
    [ camp, battle ]
  end
end
