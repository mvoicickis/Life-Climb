# frozen_string_literal: true

require "test_helper"

class DailyTodosCompleteStreamTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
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
    goal = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, horizon: "goal", title: "Goal", position: 0
    )
    plan = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: goal, horizon: "plan", title: "Plan", position: 0
    )
    project = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: plan, horizon: "project", title: "Project", position: 0
    )
    project_leaf = practice_leaf_for!(project)
    battle = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: project_leaf, horizon: "day",
      title: "Stream Battle", scheduled_on: Date.current, position: 0
    )
    Strategy::CascadeToDaily.call(user: @user, life_area: @area)
    dismiss_onboarding_missions!(@user)
    @user.update!(
      push_offer_dismiss_count: 0,
      push_offer_dismissed_at: nil,
      push_offer_permission_denied_at: nil,
      push_offer_last_shown_on: nil
    )
    @user.push_subscriptions.delete_all
    @todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: battle.id)
  end

  test "completing a battle as turbo stream replaces battlefield body with pending won without redirecting" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_includes @response.media_type, "turbo-stream"
    assert_match %(action="replace" target="today-battlefield-body"), response.body
    assert_no_match %(action="remove" target="#{dom_id(@todo, :battlefield_row)}"), response.body
    assert_no_match %(action="replace" target="#{dom_id(@todo, :battlefield_row)}"), response.body
    assert_match "today-battlefield-won-shell", response.body
    assert_match "today-battlefield-count", response.body
    assert_match "battle-day-stream-bridge", response.body
    assert_match %(action="update" target="today-battlefield-end-day-host"), response.body
    assert_match %(action="replace" target="today-battlefield-add-host"), response.body
    assert_match "lp-today-add-battle", response.body
    assert_no_match %(action="replace" target="today-dash-nav"), response.body
    assert @todo.reload.completed?

    row_id = dom_id(@todo, :battlefield_row)
    assert_select "turbo-stream[action=replace][target=today-battlefield-body]" do
      assert_select "#today-battlefield-rows ##{row_id}.is-pending-won", count: 1
      assert_select "#today-battlefield-won-list ##{row_id}", count: 0
    end
    assert_select "##{row_id}", count: 1
  end

  test "POST complete twice stays completed" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok
    assert @todo.reload.completed?

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert @todo.reload.completed?
    assert_match "battle-day-stream-bridge", response.body
  end

  test "uncomplete turbo stream does not append celebrate bridge" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    delete complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_match "battle-day-stream-bridge", response.body
    assert_match %(action="replace" target="today-battlefield-body"), response.body
    assert_match %(action="update" target="today-battlefield-end-day-host"), response.body
    assert_match %(action="replace" target="today-battlefield-add-host"), response.body
    refute @todo.reload.completed?

    row_id = dom_id(@todo, :battlefield_row)
    assert_select "turbo-stream[action=replace][target=today-battlefield-body]" do
      assert_select "#today-battlefield-rows ##{row_id}", count: 1
      assert_select "#today-battlefield-rows ##{row_id}.is-pending-won", count: 0
      assert_select "#today-battlefield-won-list ##{row_id}", count: 0
    end
    assert_select "##{row_id}", count: 1
  end

  test "Today turbo win still renders celebrate bridge independently of camp sheet wins" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-celebrate-value=\"true\"", response.body
    assert_match %(turbo-stream action="append" target="today-dash-root"), response.body
    assert_no_match "trail-toast-host", response.body
  end

  test "turbo stream response includes celebrate bridge payload in stream body" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-celebrate-value=\"true\"", response.body
    assert_match "data-battle-day-stream-bridge-ap-gained-value=\"#{GameRules::BATTLE_TODO_LP}\"", response.body
    assert_match "data-battle-day-stream-bridge-win-number-value=\"#{@user.daily_todos.where.not(completed_at: nil).count}\"", response.body
    assert_match "data-battle-day-stream-bridge-push-offer-eligible-value=\"true\"", response.body
    assert_match %(turbo-stream action="append" target="today-dash-root"), response.body
    assert_no_match "data-battle-day-celebrate-value", response.body
  end

  test "push offer bridge is false after permission denied" do
    @user.update!(push_offer_permission_denied_at: Time.current)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-push-offer-eligible-value=\"false\"", response.body
  end

  test "push offer bridge is false after already shown today" do
    @user.update!(push_offer_last_shown_on: Date.current)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-push-offer-eligible-value=\"false\"", response.body
  end

  test "push offer bridge is false when push_endpoint matches stored subscription" do
    endpoint = "https://fcm.googleapis.com/fcm/send/device-a"
    PushSubscription.create!(
      user: @user,
      endpoint: endpoint,
      p256dh: "BNcRdreALRFXTkOOUHK1EtK2wtaz5Ry4YfYCA_0QTsHJQDSiUC_nNAw0QQxmlYjXz12WA0NedmzVoY_o0U0K2pU",
      auth: "tBHItJI5svbpez7KI4CCXg"
    )

    post complete_daily_todo_path(@todo), params: { push_endpoint: endpoint }, as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-push-offer-eligible-value=\"false\"", response.body
  end

  test "push offer bridge is true when stored subscription is for another endpoint" do
    PushSubscription.create!(
      user: @user,
      endpoint: "https://fcm.googleapis.com/fcm/send/browser-tab",
      p256dh: "BNcRdreALRFXTkOOUHK1EtK2wtaz5Ry4YfYCA_0QTsHJQDSiUC_nNAw0QQxmlYjXz12WA0NedmzVoY_o0U0K2pU",
      auth: "tBHItJI5svbpez7KI4CCXg"
    )

    post complete_daily_todo_path(@todo),
         params: { push_endpoint: "https://fcm.googleapis.com/fcm/send/installed-app" },
         as: :turbo_stream

    assert_response :ok
    assert_match "data-battle-day-stream-bridge-push-offer-eligible-value=\"true\"", response.body
  end

  test "complete form includes push_endpoint hidden field" do
    get dashboard_path

    assert_response :success
    assert_select "form.lp-today-v2-row__check-form input.js-push-endpoint-field[name=push_endpoint]"
  end

  test "turbo stream personal best milestone keeps celebrate but hides climb reward modal" do
    @user.update!(best_day_ap: 5)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    refute Climb::Reward.modal_enabled?
    assert_match "data-battle-day-stream-bridge-boss-value=\"true\"", response.body
    assert_match "data-battle-day-stream-bridge-celebrate-value=\"true\"", response.body
    assert_match "data-battle-day-stream-bridge-ap-gained-value=\"#{GameRules::BATTLE_TODO_LP}\"", response.body
    # Modal gated off — host update may be empty; dialog must not appear.
    assert_no_match 'id="climb-reward"', response.body
    assert_no_match "lp-climb-reward is-boss", response.body
    assert_no_match "data-climb-reward-auto-value=\"true\"", response.body
  end

  test "win form requests turbo stream" do
    get dashboard_path
    assert_response :success

    assert_select "form.lp-today-v2-row__check-form[action=?][data-turbo-stream='true']",
                  complete_daily_todo_path(@todo)
  end

  test "turbo stream end of day host stays empty until end day" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_match "today-end-of-day-host", response.body
    assert_no_match "lp-today-v2-eod-step--day-won", response.body
  end
end
