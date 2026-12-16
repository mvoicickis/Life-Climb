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
    assert_select "#today-battlefield-header + #today-camp-done-preview[data-preview=camp_done]"
    assert_select "#today-battlefield-all-clear-line #today-camp-done-preview", count: 0
    assert_select "#today-camp-done-preview[data-preview=camp_done]" do |sections|
      labels = sections.first.css("p, button").map { |node| [ node["class"], node.text.squish ] }
      assert_equal [
        [ "lp-today-camp-done__camp", "Auth" ],
        [ "lp-today-camp-done__kicker", "Is this camp finished, or add more battles?" ],
        [ "lp-today-camp-done__finish", "Add more battles" ],
        [ "lp-today-camp-done__quiet", "Finish camp" ]
      ], labels
    end
    assert_select "#today-camp-done-preview button[type=button]", count: 2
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

  test "camp done preview shows struck battles and hides the add row" do
    Rails.env = ActiveSupport::EnvironmentInquirer.new("development")

    get dashboard_path, params: { preview: "camp_done" }
    assert_response :success
    assert_select "#today-battlefield-rows .lp-today-v2-row", count: 0
    assert_select ".lp-today-v2-row.is-struck", count: 1, text: /Ship auth/
    assert_select "#today-battlefield-won-group[open]", count: 1
    assert_select "#today-battlefield-add-host .lp-today-add-battle", count: 0

    get dashboard_path
    assert_response :success
    assert_select "#today-battlefield-add-host .lp-today-add-battle", count: 1
  end
end
