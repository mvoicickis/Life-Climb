# frozen_string_literal: true

require "test_helper"
require "jwt"
require "openssl"

class GoogleNativeSignInTest < ActionDispatch::IntegrationTest
  CLIENT_ID = "test-google-native-client-id"
  KID = "test-google-native-kid"
  NATIVE_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android;"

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

    assert_redirected_to v2_onboarding_path(step: "pick_animal")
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

  test "matching nonce signs in and clears the key" do
    nonce = plant_native_nonce
    token = id_token(sub: "sub-nonce-#{SecureRandom.hex(4)}", email: @user.email_address, name: @user.name, nonce: nonce)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to dashboard_url
    assert cookies[:session_id].present?
    assert_nil session["google_native_nonce"]
  end

  test "matching nonce is cleared before the two factor challenge" do
    enable_otp!(@admin)
    nonce = plant_native_nonce
    token = id_token(sub: "sub-nonce-2fa-#{SecureRandom.hex(4)}", email: @admin.email_address, name: @admin.name, nonce: nonce)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_two_factor_session_path
    assert_empty cookies[:session_id].to_s
    assert_nil session["google_native_nonce"]
    assert session["pending_2fa_user_id"].present?
  end

  test "mismatched nonce redirects to login and keeps the key" do
    nonce = plant_native_nonce
    token = id_token(
      sub: "sub-nonce-mismatch-#{SecureRandom.hex(4)}",
      email: @user.email_address,
      name: @user.name,
      nonce: "other-nonce-#{SecureRandom.hex(4)}"
    )

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
    assert_equal nonce, session["google_native_nonce"]["v"]
  end

  test "missing nonce claim still signs in and keeps the key through two factor" do
    enable_otp!(@admin)
    nonce = plant_native_nonce
    token = id_token(sub: "sub-nonce-missing-#{SecureRandom.hex(4)}", email: @admin.email_address, name: @admin.name)

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to new_two_factor_session_path
    assert_empty cookies[:session_id].to_s
    assert_equal nonce, session["google_native_nonce"]["v"]
  end

  test "native google save keeps the guest climb on the same row" do
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    sign_in_as guest
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    post start_now_path
    post start_date_path, params: { choice: "year" }
    guest.reload
    guest_id = guest.id
    points = guest.total_points
    streak = guest.climb_streak_days
    due_on = guest.strategy_goals.for_kind("goal").first.due_on
    old_session_id = guest.sessions.order(:id).last.id
    email = "google-native-save-#{SecureRandom.hex(4)}@example.com"
    token = id_token(sub: "sub-native-save-#{SecureRandom.hex(4)}", email: email, name: "Native Climber")

    post "/auth/google_native", params: { id_token: token }

    assert_redirected_to start_reminders_path
    guest.reload
    assert_equal guest_id, guest.id
    refute guest.guest?
    assert_equal email, guest.email_address
    assert_equal "google", guest.start_draft["saved"]
    assert_equal 1, guest.life_journeys.count
    assert guest.strategy_goals.for_kind("day").first.completed?
    assert_equal 1, guest.daily_todos.where.not(completed_at: nil).count
    assert_equal points, guest.total_points
    assert_equal streak, guest.climb_streak_days
    assert_equal due_on, guest.strategy_goals.for_kind("goal").first.due_on
    refute Session.exists?(old_session_id)
    assert_equal 1, guest.sessions.count
  end

  test "expired nonce redirects to login" do
    nonce = plant_native_nonce
    token = id_token(sub: "sub-nonce-expired-#{SecureRandom.hex(4)}", email: @user.email_address, name: @user.name, nonce: nonce)

    travel 11.minutes do
      post "/auth/google_native", params: { id_token: token }
    end

    assert_redirected_to new_session_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert_empty cookies[:session_id].to_s
  end

  private

  def id_token(sub:, email:, name: "Google User", email_verified: true, iss: "https://accounts.google.com", aud: CLIENT_ID, exp: 1.hour.from_now.to_i, signing_key: nil, nonce: nil)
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
    payload["nonce"] = nonce if nonce.present?

    JWT.encode(payload, signing_key || @rsa, "RS256", { kid: KID })
  end

  def plant_native_nonce
    previous_secret = ENV["GOOGLE_CLIENT_SECRET"]
    ENV["GOOGLE_CLIENT_SECRET"] = "test-client-secret"
    get new_session_path, headers: { "HTTP_USER_AGENT" => NATIVE_UA }
    assert_response :success
    session["google_native_nonce"].fetch("v")
  ensure
    if previous_secret.nil?
      ENV.delete("GOOGLE_CLIENT_SECRET")
    else
      ENV["GOOGLE_CLIENT_SECRET"] = previous_secret
    end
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
