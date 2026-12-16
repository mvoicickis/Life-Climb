# frozen_string_literal: true

require "test_helper"

class TodayCampDonePreviewTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
    @previous_env = Rails.env
  end

  teardown do
    Rails.env = @previous_env
  end

  test "development preview renders the camp card and production ignores it" do
    Rails.env = ActiveSupport::EnvironmentInquirer.new("development")

    get dashboard_path, params: { preview: "camp_done" }
    assert_response :success
    assert_select "#today-battlefield-all-clear-line #today-camp-done-preview[data-preview=camp_done]"
    assert_select ".lp-today-camp-done__kicker", text: "Camp done? 🎉"
    assert_select ".lp-today-camp-done__camp", text: "Auth"
    assert_select ".lp-today-camp-done__finish", text: "Finish camp"
    assert_select ".lp-today-camp-done__quiet", text: "Add next battle"
    assert_select "#today-camp-done-preview form", count: 0
    assert_select "#today-camp-done-preview button[type=submit]", count: 0

    get dashboard_path, params: { preview: "camp_summit" }
    assert_response :success
    assert_select "#today-camp-done-preview[data-preview=camp_summit]"
    assert_select ".lp-today-camp-done__kicker", text: "You reached the top 🏔"
    assert_select ".lp-today-camp-done__finish", text: "Choose your next goal"
    assert_select "#today-camp-done-preview form", count: 0

    get dashboard_path
    assert_response :success
    assert_select "#today-camp-done-preview", count: 0

    Rails.env = ActiveSupport::EnvironmentInquirer.new("production")
    get dashboard_path, params: { preview: "camp_done" }
    assert_response :success
    assert_select "#today-camp-done-preview", count: 0
  end
end
