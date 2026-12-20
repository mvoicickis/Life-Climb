# frozen_string_literal: true

require "test_helper"

class TodayGoalCardTest < ActionDispatch::IntegrationTest
  include ClimbTestHelper

  setup do
    @user = users(:one)
    sign_in_as @user
    @journey = seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
    @goal = @user.strategy_goals.for_kind("goal").roots.find_by!(life_journey_id: @journey.id)
    @camp = Strategy::PathProject.resolve(user: @user, journey: @journey)
    assert @camp.present?
  end

  test "top card shows goal title and camp line" do
    clear_camp_battles!
    first = add_camp_battle!("Fight one", position: 0, on: Date.current)
    add_camp_battle!("Fight two", position: 1, on: Date.current)
    first.update!(completed_at: Time.current)
    @user.daily_todos.for_day(Date.current).where(strategy_goal_id: first.id).update_all(completed_at: Time.current)

    get dashboard_path
    assert_response :success

    assert_select "#today-top-card .lp-today-top-card__title", text: @goal.title, count: 1
    assert_select "#today-top-card .lp-today-top-card__status",
                  text: I18n.t("dash.today_top_card.camp_climbing",
                               current: 1, total: 1, next: I18n.t("dash.today_top_card.the_top")),
                  count: 1
    assert_select "#today-top-card .lp-today-top-card__tiles", count: 1
    assert_select "#today-battlefield-header", count: 0
    assert_select "#today-battlefield-count", count: 1
  end

  test "open camp with zero wins hides the tiles" do
    clear_camp_battles!
    add_camp_battle!("Open fight", position: 0)

    get dashboard_path
    assert_response :success

    assert_select "#today-top-card .lp-today-top-card__title", text: @goal.title, count: 1
    assert_select "#today-top-card .lp-today-top-card__status", count: 1
    assert_select "#today-top-card .lp-today-top-card__tiles", count: 0
  end

  test "top card links to the mountain and keeps the scroll pad" do
    get dashboard_path
    assert_response :success

    assert_select "#today-top-card a.lp-today-top-card__goal[href=?][aria-label=?]",
                  life_journey_path(@journey),
                  I18n.t("dash.today_top_card.open_mountain"),
                  count: 1
    assert_select ".lp-today-scroll__pad", count: 1
  end

  test "summit shows You reached the top" do
    @user.strategy_goals.where(horizon: "project", life_journey_id: @journey.id).find_each do |camp|
      camp.update_columns(completed_at: Time.current)
    end
    assert_nil Strategy::PathProject.resolve(user: @user, journey: @journey.reload)

    get dashboard_path
    assert_response :success

    assert_select "#today-top-card .lp-today-top-card__title", text: @goal.title, count: 1
    assert_select "#today-top-card .lp-today-top-card__goal.is-summit", count: 1
    assert_select "#today-top-card .lp-today-top-card__status",
                  text: I18n.t("dash.today_top_card.reached_top"),
                  count: 1
  end

  test "long goal title stays on the card" do
    long_goal = "Build a calm software studio that helps families every week"
    @goal.update!(title: long_goal)

    get dashboard_path
    assert_response :success

    assert_select "#today-top-card .lp-today-top-card__title[title=?]", long_goal
  end

  test "win and undo streams replace the top card" do
    clear_camp_battles!
    first = add_camp_battle!("Fight one", position: 0, on: Date.current)
    add_camp_battle!("Fight two", position: 1, on: Date.current)
    todo = @user.daily_todos.for_day(Date.current).find_by!(strategy_goal_id: first.id)

    get dashboard_path
    assert_response :success
    assert_select "#today-top-card .lp-today-top-card__tiles", count: 0

    post complete_daily_todo_path(todo), as: :turbo_stream
    assert_response :ok
    assert_match %(target="today-top-card"), response.body
    assert_select "#today-top-card .lp-today-top-card__tile b", text: "1"
    assert first.reload.completed_at.present?

    delete complete_daily_todo_path(todo), as: :turbo_stream
    assert_response :ok
    assert_match %(target="today-top-card"), response.body
    assert_select "#today-top-card .lp-today-top-card__tiles", count: 0
    assert_nil first.reload.completed_at
  end

  private

  def clear_camp_battles!
    battle_ids = @camp.children.where(horizon: "day").pluck(:id)
    @user.daily_todos.where(strategy_goal_id: battle_ids).delete_all if battle_ids.any?
    @camp.children.where(horizon: "day").delete_all
  end

  def add_camp_battle!(title, position:, on: nil)
    battle = @camp.children.create!(
      user: @user,
      life_area: @journey.life_area,
      life_journey: @journey,
      horizon: "day",
      title: title,
      scheduled_on: on || Date.current + position.days,
      position: position
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @journey.life_area)
    battle
  end
end
