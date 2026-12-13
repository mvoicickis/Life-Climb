# frozen_string_literal: true

require "test_helper"

class NativeSafeTopPreviewTest < ActionDispatch::IntegrationTest
  test "safe top token is the max of the browser inset and the native inset" do
    css = Rails.root.join("app/assets/tailwind/application.css").read

    assert_match(
      /--lp-safe-top:\s*max\(env\(safe-area-inset-top,\s*0px\),\s*var\(--lp-native-safe-top,\s*0px\)\)/,
      css
    )
  end

  test "production ignores the safe top preview param" do
    previous = Rails.env
    get new_session_path, params: { preview: "safe_top_24" }

    assert_response :success
    refute_includes response.body, "--lp-native-safe-top: 24px"

    Rails.env = ActiveSupport::EnvironmentInquirer.new("production")
    get new_session_path, params: { preview: "safe_top_24" }

    assert_response :success
    refute_includes response.body, "--lp-native-safe-top: 24px"
  ensure
    Rails.env = previous
  end
end
