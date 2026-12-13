# frozen_string_literal: true

require "test_helper"

class HotwireNativeAndroidLayoutTest < ActionDispatch::IntegrationTest
  NATIVE_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android;"

  test "native android user agent marks html so the safe area is counted once" do
    get new_session_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }

    assert_response :success
    assert_select "html.is-hotwire-native-android"
    assert_match(
      /navigator\.userAgent[\s\S]*Hotwire Native Android[\s\S]*is-hotwire-native-android/,
      response.body
    )
  end

  test "browser user agent leaves the safe area inset in place" do
    get new_session_path, headers: { "HTTP_USER_AGENT" => "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)" }

    assert_response :success
    assert_select "html.is-hotwire-native-android", count: 0
    assert_match(/Hotwire Native Android/, response.body)
  end
end
