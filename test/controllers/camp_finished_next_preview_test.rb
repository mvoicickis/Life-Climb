# frozen_string_literal: true

require "test_helper"

class CampFinishedNextPreviewTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
    @camp = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
  end

  test "?preview=camp_finished_next renders in development only and is ignored in test" do
    get dashboard_path, params: { preview: "camp_finished_next" }

    assert_response :success
    assert_select "#today-camp-done-host .lp-today-camp-done", count: 0
    refute_includes response.body, I18n.t("dash.camp_done_preview.finished_kicker", camp: @camp.title)

    previous = Rails.env
    Rails.env = ActiveSupport::EnvironmentInquirer.new("development")
    get dashboard_path, params: { preview: "camp_finished_next" }

    assert_response :success
    assert_select "#today-battlefield-header + #today-camp-done-host" do
      assert_select "#today-camp-done-card.lp-today-camp-done:not([hidden])" do
        assert_select ".lp-today-camp-done__kicker",
                      text: I18n.t("dash.camp_done_preview.finished_kicker", camp: @camp.title)
        assert_select ".lp-today-camp-done__camp",
                      text: I18n.t("dash.camp_done_preview.next_line",
                                   camp: I18n.t("dash.camp_done_preview.next_placeholder"))
        assert_select "button.lp-today-camp-done__finish[type=button][data-action='today-camp-done#addMore']",
                      text: I18n.t("dash.camp_done_preview.plan_next",
                                   camp: I18n.t("dash.camp_done_preview.next_placeholder"))
        assert_select "button.lp-today-camp-done__quiet[type=button]",
                      text: I18n.t("dash.battlefield.undo")
        assert_select "[data-today-camp-done-review-value=true]", count: 1
      end
    end
    refute @camp.reload.completed?
  ensure
    Rails.env = previous
  end
end
