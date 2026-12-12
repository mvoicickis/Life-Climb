# frozen_string_literal: true

require "test_helper"

class SettingsNativeRemindersTest < ActionDispatch::IntegrationTest
  NATIVE_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android;"

  setup do
    @user = users(:one)
    @user.native_push_tokens.delete_all
    @user.update!(push_offer_accepted_at: nil)
    sign_in_as @user
  end

  test "web reminders switch stays a browser control" do
    @user.update!(push_offer_accepted_at: Time.current)
    @user.native_push_tokens.create!(token: "web-ignores-native-token", platform: "android")

    get settings_path
    assert_response :success
    assert_select "#you-reminders button.lp-you-switch[aria-checked=false]"
    assert_select "#you-reminders button.lp-you-switch.is-on", count: 0
    assert_select "#you-reminders a.lp-you-switch", count: 0
    assert_select "#you-reminders .lp-you-reminders-hint[hidden]"
    assert_select "#you-reminders [data-push-reminders-target=message].lp-you-sr"
    host = css_select("#you-reminders").first
    assert_equal "false", host["data-push-reminders-native-android-value"]
    assert_equal "true", host["data-push-reminders-native-on-value"]
  end

  test "native reminders stay off until a yes and a device token are both saved" do
    get settings_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }
    assert_native_off

    @user.update!(push_offer_accepted_at: Time.current)
    get settings_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }
    assert_native_off

    @user.update!(push_offer_accepted_at: nil)
    @user.native_push_tokens.create!(token: "token-without-yes", platform: "android")
    get settings_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }
    assert_native_off
  end

  test "native reminders switch is on when the yes and a device token are saved" do
    @user.update!(push_offer_accepted_at: Time.current)
    @user.native_push_tokens.create!(token: "token-with-yes", platform: "android")

    get settings_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }
    assert_response :success
    assert_select "#you-reminders button.lp-you-switch.is-on[aria-checked=true]"
    assert_select "#you-reminders a[href=?]", native_notifications_enable_path, count: 0
    assert_select "#you-reminders .lp-you-reminders-hint:not([hidden])"
    assert_select "#you-reminders [data-push-reminders-target=hintText]",
                  text: I18n.t("settings.reminders_native_phone_settings")
    assert_select "#you-reminders [data-push-reminders-target=message].lp-you-sr", count: 0
    assert_select "#you-reminders [data-push-reminders-target=message].lp-you-reminders-status"
    host = css_select("#you-reminders").first
    assert_equal "true", host["data-push-reminders-native-android-value"]
    assert_equal "true", host["data-push-reminders-native-on-value"]
    assert_equal native_notifications_enable_path, host["data-push-reminders-native-enable-url-value"]
    assert_equal accept_push_offer_path, host["data-push-reminders-accept-url-value"]
  end

  private

  def assert_native_off
    assert_response :success
    assert_select "#you-reminders a.lp-you-switch[aria-checked=false][href=?]", native_notifications_enable_path
    assert_select "#you-reminders .lp-you-switch.is-on", count: 0
    assert_select "#you-reminders .lp-you-reminders-hint[hidden]"
    assert_select "#you-reminders [data-push-reminders-target=hintText]", text: ""
    assert_select "#you-reminders [data-push-reminders-target=message].lp-you-sr", count: 0
    assert_select "#you-reminders [data-push-reminders-target=message].lp-you-reminders-status"
    host = css_select("#you-reminders").first
    assert_equal "true", host["data-push-reminders-native-android-value"]
    assert_equal "false", host["data-push-reminders-native-on-value"]
    assert_equal accept_push_offer_path, host["data-push-reminders-accept-url-value"]
  end
end
