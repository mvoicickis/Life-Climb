# frozen_string_literal: true

require "test_helper"

class CampFinishedMomentPreviewTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
  end

  test "?preview=camp_finished is development-only and ignored in test" do
    get dashboard_path, params: { preview: "camp_finished" }

    assert_response :success
    assert_select "#today-camp-finished-host", count: 1
    assert_select "#today-camp-finished-host #today-camp-finished-moment", count: 0
  end
end
