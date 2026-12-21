# frozen_string_literal: true

require "test_helper"

class FinaleMomentPreviewTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    seed_climb!(@user, today_mission: "Ship auth")
    dismiss_onboarding_missions!(@user)
  end

  test "?preview=finale is development-only and ignored in test" do
    get dashboard_path, params: { preview: "finale" }

    assert_response :success
    assert_select "#today-finale-host", count: 1
    assert_select "#today-finale-host .lp-today-finale", count: 0
  end
end
