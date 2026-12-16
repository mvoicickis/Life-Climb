# frozen_string_literal: true

require "test_helper"

class TodayCampDoneLiveTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
    @camp = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
    @battle = @camp.children.find_by!(horizon: "day", title: "Ship auth")
    @todo = @user.daily_todos.for_day.find_by!(strategy_goal_id: @battle.id)
  end

  test "today page has an empty camp done host after the battlefield header" do
    get dashboard_path

    assert_response :success
    assert_select "#today-battlefield-header + #today-camp-done-host", count: 1
    assert_select "#today-camp-done-host .lp-today-camp-done", count: 0
  end

  test "won battle on a qualifying camp fills the host with a hidden card" do
    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_select "turbo-stream[action=update][target=today-camp-done-host]" do
      assert_select "#today-camp-done-card.lp-today-camp-done[hidden][data-controller=today-camp-done]", count: 1
      assert_select ".lp-today-camp-done__camp", text: "Auth"
      assert_select ".lp-today-camp-done__kicker", text: "Is this camp finished, or add more battles?"
      assert_select "button.lp-today-camp-done__finish[type=button]", text: "Add more battles"
      assert_select "form[action=?]", strategy_goal_manual_completion_path(@camp, from: "today") do
        assert_select "button.lp-today-camp-done__quiet[type=submit]", text: "Finish camp"
      end
    end
  end

  test "open battle on the same camp does not show the card" do
    @camp.children.create!(
      user: @user, life_area: @camp.life_area, life_journey: @camp.life_journey,
      horizon: "day", title: "Still open", scheduled_on: Date.current, position: 1
    )

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_camp_done_card
  end

  test "daily camp does not show the card" do
    @battle.update!(repeat: "daily")

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_camp_done_card
  end

  test "weekly camp does not show the card" do
    @battle.update!(repeat: "weekly", repeat_weekdays: [ Date.current.wday ])

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_camp_done_card
  end

  test "pages camp does not show the card" do
    @camp.update!(camp_mode: "pages")

    post complete_daily_todo_path(@todo), params: { amount: "2" }, as: :turbo_stream

    assert_response :ok
    assert @todo.reload.completed?
    assert_no_camp_done_card
  end

  test "quantified camp does not show the card" do
    @camp.update!(quantity_kind: "up", unit: "pages", target_amount: 10)

    post complete_daily_todo_path(@todo), params: { amount: "2" }, as: :turbo_stream

    assert_response :ok
    assert @todo.reload.completed?
    assert_no_camp_done_card
  end

  test "completed camp does not show the card" do
    @camp.update!(completed_at: Time.current, manually_completed_at: Time.current)

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    assert_no_camp_done_card
  end

  test "finish from today stays on today and undo puts the card back" do
    sibling = @user.strategy_goals.create!(
      user: @user, life_area: @camp.life_area, life_journey: @camp.life_journey,
      parent: @camp.parent, horizon: "project", title: "Later", position: 1
    )

    post strategy_goal_manual_completion_path(@camp, from: "today")
    assert_redirected_to dashboard_path
    assert @camp.reload.manually_completed?

    delete strategy_goal_manual_completion_path(@camp, from: "today")
    assert_redirected_to dashboard_path
    assert_nil @camp.reload.manually_completed_at
    assert_nil @camp.completed_at

    post strategy_goal_manual_completion_path(@camp, from: "today"), as: :turbo_stream
    assert_response :ok
    assert @camp.reload.manually_completed?
    assert_today_undo_card
    refute_match "trail-camp-finish-", response.body
    refute_match I18n.t("dash.camp_done_preview.summit_title"), response.body

    delete strategy_goal_manual_completion_path(@camp, from: "today"), as: :turbo_stream
    assert_response :ok
    assert_nil @camp.reload.manually_completed_at
    assert_select "turbo-stream[action=replace][target=today-camp-done-card]" do
      assert_select "#today-camp-done-card:not([hidden])" do
        assert_select "button.lp-today-camp-done__finish", text: "Add more battles"
        assert_select "button.lp-today-camp-done__quiet", text: "Finish camp"
      end
    end
    refute_match "trail-camp-finish-", response.body

    post strategy_goal_manual_completion_path(@camp), as: :turbo_stream
    assert_response :ok
    assert_match %(target="trail-camp-finish-#{@camp.id}"), response.body
    refute_match "today-camp-done-card", response.body

    post strategy_goal_manual_completion_path(sibling, from: "today"), as: :turbo_stream
    assert_response :ok
    assert sibling.reload.completed?
    assert_select "turbo-stream[action=replace][target=today-camp-done-card]" do
      assert_select ".lp-today-camp-done__kicker", text: I18n.t("dash.camp_done_preview.summit_title")
      assert_select "a[href=?]", summit_next_goal_path, text: I18n.t("dash.camp_done_preview.choose_next")
      assert_select "[data-today-camp-done-review-value=true]", count: 1
    end
    refute_match "trail-camp-finish-", response.body
  end

  test "last camp finish keeps the summit lines and the undo button" do
    post strategy_goal_manual_completion_path(@camp, from: "today"), as: :turbo_stream

    assert_response :ok
    assert @camp.reload.manually_completed?
    assert_select "turbo-stream[action=replace][target=today-camp-done-card]" do
      assert_select "#today-camp-done-card[data-today-camp-done-review-value=true]" do
        assert_select ".lp-today-camp-done__kicker", text: I18n.t("dash.camp_done_preview.summit_title")
        assert_select "a[href=?]", summit_next_goal_path, text: I18n.t("dash.camp_done_preview.choose_next")
        assert_select "form[action=?]", strategy_goal_manual_completion_path(@camp, from: "today") do
          assert_select "input[name=_method][value=delete]"
          assert_select "button.lp-today-camp-done__quiet", text: "Undo"
        end
        assert_select ".lp-today-camp-done__kicker", text: I18n.t("strategy.rpg.trail.finish_camp_card.finished"), count: 0
      end
    end
  end

  test "uncomplete empties the camp done host" do
    post complete_daily_todo_path(@todo), as: :turbo_stream
    assert_response :ok

    post complete_daily_todo_path(@todo), as: :turbo_stream

    assert_response :ok
    refute @todo.reload.completed?
    assert_select "turbo-stream[action=update][target=today-camp-done-host]", count: 1
    assert_select ".lp-today-camp-done", count: 0
  end

  private

  def assert_today_undo_card
    assert_select "turbo-stream[action=replace][target=today-camp-done-card]" do
      assert_select "#today-camp-done-card[data-today-camp-done-review-value=true]" do
        assert_select ".lp-today-camp-done__kicker", text: I18n.t("strategy.rpg.trail.finish_camp_card.finished")
        assert_select "form[action=?]", strategy_goal_manual_completion_path(@camp, from: "today") do
          assert_select "input[name=_method][value=delete]"
          assert_select "button.lp-today-camp-done__quiet", text: "Undo"
        end
      end
    end
  end

  def assert_no_camp_done_card
    assert_select "turbo-stream[action=update][target=today-camp-done-host]", count: 1
    assert_select ".lp-today-camp-done", count: 0
  end
end
