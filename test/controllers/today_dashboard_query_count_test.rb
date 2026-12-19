# frozen_string_literal: true

require "test_helper"

class TodayDashboardQueryCountTest < ActionDispatch::IntegrationTest
  include ClimbTestHelper
  include TodayV2TestHelper

  # Guard: GET Today must not creep up in database lookups (CACHE ignored).
  # Counted on a user with 1 goal, 2 camps, ~7 battles, 0 habits.
  # Measured 81 on 19 Dec 2026; 90 leaves a small margin.
  QUERY_CEILING = 90

  setup do
    @user = users(:one)
    sign_in_as @user
    @journey = seed_climb!(@user, today_mission: "Battle 1")
    dismiss_onboarding_missions!(@user)
    @user.habits.destroy_all

    goal = @user.strategy_goals.for_kind("goal").roots.where(life_journey_id: @journey.id).ordered.first
    plan = goal.children.for_kind("plan").not_holding.ordered.first
    camp_a = plan.children.for_kind("project").not_holding.ordered.first
    camp_b = plan.children.create!(
      user: @user,
      life_area: @journey.life_area,
      life_journey: @journey,
      horizon: "project",
      title: "Camp 2",
      position: 1
    )

    add_todays_battle!(user: @user, project: camp_a, journey: @journey, title: "Battle 2")
    add_todays_battle!(user: @user, project: camp_a, journey: @journey, title: "Battle 3")
    add_todays_battle!(user: @user, project: camp_a, journey: @journey, title: "Battle 4")
    add_todays_battle!(user: @user, project: camp_b, journey: @journey, title: "Battle 5")
    add_todays_battle!(user: @user, project: camp_b, journey: @journey, title: "Battle 6")
    add_todays_battle!(user: @user, project: camp_b, journey: @journey, title: "Battle 7")
  end

  test "GET Today query count stays under the ceiling" do
    get dashboard_path
    assert_response :success

    queries = count_dashboard_queries { get dashboard_path }
    assert_response :success

    puts "GET dashboard query count: #{queries}"
    assert_operator queries, :<=, QUERY_CEILING,
                    "GET Today ran #{queries} queries (ceiling #{QUERY_CEILING})"
  end

  private

  def count_dashboard_queries
    queries = 0
    callback = lambda do |_name, _start, _finish, _id, payload|
      next if payload[:cached]
      next if payload[:name] == "SCHEMA" || payload[:name] == "TRANSACTION"
      next if payload[:sql].blank?

      queries += 1
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      yield
    end
    queries
  end
end
