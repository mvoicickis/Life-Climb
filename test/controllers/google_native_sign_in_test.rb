# frozen_string_literal: true

require "test_helper"
require "jwt"
require "openssl"

class GoogleNativeSignInTest < ActionDispatch::IntegrationTest
  CLIENT_ID = "test-google-native-client-id"
  KID = "test-google-native-kid"

  setup do
    @user = users(:one)
    @admin = users(:admin)
    @rsa = OpenSSL::PKey::RSA.generate(2048)
    @jwks = JWT::JWK::Set.new(
      JWT::JWK.new(@rsa, { kid: KID, use: "sig", alg: "RS256" })
    ).export
    @original_fetch_jwks_json = Auth::GoogleIdToken.method(:fetch_jwks_json)

    Rails.cache.delete(Auth::GoogleIdToken::CACHE_KEY)
    stub_jwks!(@jwks)
    ENV["GOOGLE_CLIENT_ID"] = CLIENT_ID
  end

  teardown do
    restore_jwks_fetch!
    ENV.delete("GOOGLE_CLIENT_ID")
    Rails.cache.delete(Auth::GoogleIdToken::CACHE_KEY)
    AppSetting.write(AppSetting::KEYS[:maintenance_mode], "false")
  end

  test "valid token for existing user signs in to today" do
    token = id_token(sub: "sub-existing-#{SecureRandom.hex(4)}", email: @user.email_address, name: @user.name)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to dashboard_url
    assert cookies[:session_id].present?
  end

  test "valid token for new email signs in to onboarding" do
    email = "google-native-new-#{SecureRandom.hex(4)}@example.com"
    token = id_token(sub: "sub-new-#{SecureRandom.hex(4)}", email: email, name: "Native New")

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to v2_onboarding_path(step: "intro_big_goals")
    assert cookies[:session_id].present?
    assert User.exists?(email_address: email)
  end

  test "admin with otp enabled is challenged before session starts" do
    enable_otp!(@admin)
    token = id_token(sub: "sub-admin-#{SecureRandom.hex(4)}", email: @admin.email_address, name: @admin.name)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_two_factor_session_path
    assert_empty cookies[:session_id].to_s
  end

  test "bad signature redirects to login with alert and no session" do
    other_rsa = OpenSSL::PKey::RSA.generate(2048)
    token = id_token(
      sub: "sub-bad-sig-#{SecureRandom.hex(4)}",
      email: "bad-sig-#{SecureRandom.hex(4)}@example.com",
      signing_key: other_rsa
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
  end

  test "wrong audience redirects to login with alert and no session" do
    token = id_token(
      sub: "sub-wrong-aud-#{SecureRandom.hex(4)}",
      email: "wrong-aud-#{SecureRandom.hex(4)}@example.com",
      aud: "other-client-id"
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
  end

  test "expired token redirects to login with alert and no session" do
    token = id_token(
      sub: "sub-expired-#{SecureRandom.hex(4)}",
      email: "expired-#{SecureRandom.hex(4)}@example.com",
      exp: 1.hour.ago.to_i
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
  end

  test "unverified email redirects to login with alert and no session" do
    token = id_token(
      sub: "sub-unverified-#{SecureRandom.hex(4)}",
      email: "unverified-#{SecureRandom.hex(4)}@example.com",
      email_verified: false
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
  end

  test "accepts accounts.google.com issuer" do
    token = id_token(
      sub: "sub-iss-#{SecureRandom.hex(4)}",
      email: @user.email_address,
      name: @user.name,
      iss: "accounts.google.com"
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to dashboard_url
    assert cookies[:session_id].present?
  end

  test "available during maintenance mode" do
    AppSetting.write(AppSetting::KEYS[:maintenance_mode], "true")
    token = id_token(sub: "sub-maint-#{SecureRandom.hex(4)}", email: @user.email_address, name: @user.name)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to dashboard_url
    assert_not_equal 503, response.status
    assert cookies[:session_id].present?
  ensure
    AppSetting.write(AppSetting::KEYS[:maintenance_mode], "false")
  end

  test "stale csrf redirects to login without creating a user" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    email = "csrf-native-#{SecureRandom.hex(4)}@example.com"
    token = id_token(sub: "sub-csrf-#{SecureRandom.hex(4)}", email: email)

    get new_session_path
    assert_response :success

    assert_no_difference("User.count") do
      post "/auth/google_native", params: {
        authenticity_token: "stale",
        id_token: token
      }
    end

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id].to_s
    assert_equal I18n.t("auth.csrf_retry"), flash[:alert]
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  private

  def id_token(sub:, email:, name: "Google User", email_verified: true, iss: "https://accounts.google.com", aud: CLIENT_ID, exp: 1.hour.from_now.to_i, signing_key: nil)
    payload = {
      "sub" => sub,
      "email" => email,
      "email_verified" => email_verified,
      "name" => name,
      "iss" => iss,
      "aud" => aud,
      "exp" => exp,
      "iat" => Time.now.to_i
    }

    JWT.encode(payload, signing_key || @rsa, "RS256", { kid: KID })
  end

  def stub_jwks!(jwks)
    json = jwks.to_json
    Auth::GoogleIdToken.define_singleton_method(:fetch_jwks_json) { json }
  end

  def restore_jwks_fetch!
    original = @original_fetch_jwks_json
    return unless original

    Auth::GoogleIdToken.define_singleton_method(:fetch_jwks_json) { original.call }
  end

  def enable_otp!(user)
    user.begin_otp_setup!
    user.confirm_otp_setup!(user.totp.now)
  end
end
