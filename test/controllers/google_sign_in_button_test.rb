# frozen_string_literal: true

require "test_helper"

class GoogleSignInButtonTest < ActionDispatch::IntegrationTest
  MESSENGER_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 [FBAN/MessengerForiOS;FBAV/450.0.0.0.0;]"
  HOTWIRE_NATIVE_ANDROID_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android;"

  test "shows continue with google when oauth is configured" do
    with_google_oauth_configured do
      get new_session_path

      assert_response :success
      assert_select "form[action=?][data-turbo=?]", "/auth/google_oauth2", "false"
      assert_select ".lp-auth-google-btn", count: 1
      assert_match I18n.t("auth.continue_with_google"), response.body
      assert_select ".lp-auth-or", count: 1
      assert_select "meta[name=google-native-nonce]", count: 0
    end
  end

  test "hides google sign in when client id is missing" do
    without_google_oauth_configured do
      get new_session_path

      assert_response :success
      assert_select "form[action=?]", "/auth/google_oauth2", count: 0
      assert_select ".lp-auth-google-btn", count: 0
      assert_select ".lp-auth-or", count: 0
    end
  end

  test "in app browser shows hint instead of google button" do
    with_google_oauth_configured do
      get new_session_path, headers: { "HTTP_USER_AGENT" => MESSENGER_UA }

      assert_response :success
      assert_select "form[action=?]", "/auth/google_oauth2", count: 0
      assert_select ".lp-auth-google-hint", text: I18n.t("auth.google_open_in_browser")
      assert_select ".lp-auth-or", count: 0
      assert_select "form[action=?]", session_path
      assert_select "meta[name=google-native-nonce]", count: 0
    end
  end

  test "hotwire native android shows link instead of google post form" do
    with_google_oauth_configured do
      get new_session_path, headers: { "HTTP_USER_AGENT" => HOTWIRE_NATIVE_ANDROID_UA }

      assert_response :success
      assert_select "a.lp-auth-google-btn[href=?]", "/auth/google_native/start"
      assert_select "form[action=?]", "/auth/google_oauth2", count: 0
      assert_select ".lp-auth-or", count: 1
      assert_select ".lp-auth-google-hint", count: 0
      assert_match I18n.t("auth.continue_with_google"), response.body
      nonce = css_select("meta[name=google-native-nonce]").first["content"]
      assert nonce.present?
      assert_equal nonce, session["google_native_nonce"]["v"]

      get new_session_path, headers: { "HTTP_USER_AGENT" => HOTWIRE_NATIVE_ANDROID_UA }

      assert_equal nonce, css_select("meta[name=google-native-nonce]").first["content"]
    end
  end

  test "hotwire native android signup shows the google nonce" do
    with_google_oauth_configured do
      get new_registration_path, headers: { "HTTP_USER_AGENT" => HOTWIRE_NATIVE_ANDROID_UA }

      assert_response :success
      nonce = css_select("meta[name=google-native-nonce]").first["content"]
      assert nonce.present?
      assert_equal nonce, session["google_native_nonce"]["v"]
    end
  end

  test "google native start redirects to login without a session cookie" do
    get "/auth/google_native/start"

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id].to_s
    assert_nil session["google_native_nonce"]
  end

  private

  def with_google_oauth_configured
    with_env("GOOGLE_CLIENT_ID" => "test-client-id", "GOOGLE_CLIENT_SECRET" => "test-client-secret") { yield }
  end

  def without_google_oauth_configured
    with_env("GOOGLE_CLIENT_ID" => nil, "GOOGLE_CLIENT_SECRET" => nil) { yield }
  end

  def with_env(overrides)
    previous = overrides.keys.index_with { |key| ENV[key] }
    overrides.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end
end
