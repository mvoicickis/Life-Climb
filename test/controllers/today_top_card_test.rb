# frozen_string_literal: true

require "test_helper"

class TodayTopCardTest < ActionDispatch::IntegrationTest
  include ClimbTestHelper

  RING_RADIUS = 17.0

  setup do
    @user = users(:one)
    sign_in_as @user
    @journey = seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
    @goal = @user.strategy_goals.for_kind("goal").roots.find_by!(life_journey_id: @journey.id)
    @plan = @goal.children.for_kind("plan").not_holding.ordered.first
    @camp = Strategy::PathProject.resolve(user: @user, journey: @journey)
    @todo = @user.daily_todos.for_day(Date.current).find_by!(title: "Ship auth")
    assert @camp.present?
    assert @plan.present?
  end

  test "camp line matches Strategy Trail current total and next" do
    later = @plan.children.create!(
      user: @user,
      life_area: @journey.life_area,
      life_journey: @journey,
      horizon: "project",
      title: "Race day",
      position: 1
    )
    trail = Strategy::Trail.for(plan: @plan.reload)
    current_index = trail.nodes.index { |node| node.id == trail.current_node.id }
    next_title = trail.next_node&.title.presence || I18n.t("dash.today_top_card.the_top")

    get dashboard_path
    assert_response :success

    assert_equal @camp.id, trail.current_node.id
    assert_equal later.title, next_title
    assert_select "#today-top-card .lp-today-top-card__status",
                  text: I18n.t("dash.today_top_card.camp_climbing",
                               current: current_index + 1,
                               total: trail.nodes.size,
                               next: next_title),
                  count: 1
    assert_select "#today-top-card a.lp-today-top-card__goal[href=?]", life_journey_path(@journey)
  end

  test "camp ready to finish shows the camp done line" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    get dashboard_path
    assert_response :success

    trail = Strategy::Trail.for(plan: @plan.reload)
    current_index = trail.nodes.index { |node| node.id == trail.current_node.id }
    assert_select "#today-top-card[data-today-top-card-state=camp_done]", count: 1
    assert_select "#today-top-card .lp-today-top-card__status",
                  text: I18n.t("dash.today_top_card.camp_done", current: current_index + 1),
                  count: 1
  end

  test "summit line shows and summit finish stream replaces the top card" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    post strategy_goal_manual_completion_path(@camp, from: "today"), as: :turbo_stream
    assert_response :ok
    assert @camp.reload.completed?
    assert_select "turbo-stream[action=replace][target=today-top-card]" do
      assert_select "#today-top-card[data-today-top-card-state=summit]", count: 1
      assert_select "#today-top-card .lp-today-top-card__goal.is-summit", count: 1
      assert_select "#today-top-card .lp-today-top-card__status",
                    text: I18n.t("dash.today_top_card.reached_top"),
                    count: 1
    end

    get dashboard_path
    assert_response :success
    assert_select "#today-top-card .lp-today-top-card__status",
                  text: I18n.t("dash.today_top_card.reached_top"),
                  count: 1
  end

  test "zero wins hides the three tiles" do
    get dashboard_path
    assert_response :success

    assert_equal 0, Stats::BattleWins.call(user: @user).all_time_total
    assert_select "#today-top-card .lp-today-top-card__tiles", count: 0
    assert_select "#today-top-card .lp-today-top-card__tile", count: 0
  end

  test "win stream updates battles won" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    wins = Stats::BattleWins.call(user: @user.reload)
    assert_equal 1, wins.all_time_total
    assert_select "turbo-stream[action=replace][target=today-top-card]" do
      assert_select "#today-top-card .lp-today-top-card__tiles", count: 1
      tiles = css_select("#today-top-card .lp-today-top-card__tile")
      assert_equal wins.days_won_total.to_s, tiles[0].at_css("b").text
      assert_equal wins.all_time_total.to_s, tiles[1].at_css("b").text
    end
  end

  test "tiles show days climbed battles won and camps finished" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok
    @camp.update_columns(completed_at: Time.current)

    wins = Stats::BattleWins.call(user: @user.reload)
    camps = Stats::FinishedPathCamps.total_count(user: @user)

    get dashboard_path
    assert_response :success

    assert_operator wins.days_won_total, :>=, 1
    assert_operator camps, :>=, 1
    assert_select "#today-top-card .lp-today-top-card__tile", count: 3
    tiles = css_select("#today-top-card .lp-today-top-card__tile")
    assert_equal wins.days_won_total.to_s, tiles[0].at_css("b").text
    assert_equal wins.all_time_total.to_s, tiles[1].at_css("b").text
    assert_equal camps.to_s, tiles[2].at_css("b").text
    assert_select "#today-top-card .lp-today-top-card__tile span",
                  text: I18n.t("dash.today_top_card.days_climbed", count: wins.days_won_total)
    assert_select "#today-top-card .lp-today-top-card__tile span",
                  text: I18n.t("dash.today_top_card.battles_won", count: wins.all_time_total)
    assert_select "#today-top-card .lp-today-top-card__tile span",
                  text: I18n.t("dash.today_top_card.camps_finished", count: camps)
  end

  test "camp ring shows three of six finished with screen reader progress" do
    5.times do |index|
      @plan.children.create!(
        user: @user,
        life_area: @journey.life_area,
        life_journey: @journey,
        horizon: "project",
        title: "Camp #{index + 2}",
        position: index + 1
      )
    end
    camps = @plan.reload.children.for_kind("project").not_holding.ordered.to_a
    assert_equal 6, camps.size
    camps.first(3).each { |camp| camp.update_columns(completed_at: Time.current) }

    trail = Strategy::Trail.for(plan: @plan)
    assert_equal 3, trail.nodes.count { |node| node.state == :done }
    assert_equal 6, trail.nodes.size

    circumference = ring_circumference
    arc = ring_arc(finished: 3, total: 6)

    get dashboard_path
    assert_response :success

    assert_select ".lp-today-top-card__ring-progress[stroke-dasharray='#{arc} #{circumference}']", count: 1
    assert_select "#today-top-card .sr-only",
                  text: I18n.t("dash.today_top_card.camps_progress",
                               count: 6,
                               finished: 3,
                               total: 6),
                  count: 1
  end

  test "summit shows a full camp ring and is-summit row" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    post strategy_goal_manual_completion_path(@camp, from: "today"), as: :turbo_stream
    assert_response :ok

    circumference = ring_circumference
    arc = ring_arc(finished: 1, total: 1)

    get dashboard_path
    assert_response :success

    assert_select "#today-top-card .lp-today-top-card__goal.is-summit", count: 1
    assert_select ".lp-today-top-card__ring-progress.is-full[stroke-dasharray='#{arc} #{circumference}']", count: 1
  end

  test "no camp ring when the plan has no path camps" do
    @plan.children.for_kind("project").destroy_all

    get dashboard_path
    assert_response :success

    assert_select ".lp-today-top-card__ring", count: 0
    assert_select "#today-top-card .lp-today-top-card__icon.has-ring", count: 0
  end

  test "lifetime tiles render sun sword and tent icons" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    get dashboard_path
    assert_response :success

    assert_select ".lp-today-top-card__tile-icon--days .lp-icon", count: 1
    assert_select ".lp-today-top-card__tile-icon--battles .lp-icon", count: 1
    assert_select ".lp-today-top-card__tile-icon--camps .lp-icon", count: 1
  end

  private

  def ring_circumference
    (2 * Math::PI * RING_RADIUS).round(3)
  end

  def ring_arc(finished:, total:)
    (finished.to_f / total * ring_circumference).round(3)
  end
end
