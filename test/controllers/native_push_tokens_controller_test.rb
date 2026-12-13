# frozen_string_literal: true

require "test_helper"

class NativePushTokensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "create saves token for current user" do
    assert_difference -> { @user.native_push_tokens.count }, 1 do
      post native_push_token_path, params: { token: "fcm-device-token-a" }, as: :json
    end

    assert_response :created
    body = JSON.parse(response.body)
    assert body["ok"]
    record = @user.native_push_tokens.find_by!(token: "fcm-device-token-a")
    assert_equal "android", record.platform
    assert record.last_seen_at.present?
  end

  test "create upserts same token without duplicating rows" do
    NativePushToken.create!(
      user: @user,
      token: "fcm-shared-token",
      last_seen_at: 3.days.ago
    )

    travel_to Time.zone.parse("2026-12-12 10:00:00 UTC") do
      assert_no_difference -> { NativePushToken.count } do
        post native_push_token_path, params: { token: "fcm-shared-token" }, as: :json
      end

      assert_response :ok
      record = @user.native_push_tokens.find_by!(token: "fcm-shared-token")
      assert_equal Time.zone.parse("2026-12-12 10:00:00 UTC"), record.last_seen_at
    end
  end

  test "create reassigns token from another user" do
    other = NativePushToken.create!(
      user: users(:two),
      token: "fcm-reassign-token",
      last_seen_at: 2.days.ago
    )

    travel_to Time.zone.parse("2026-12-12 11:00:00 UTC") do
      post native_push_token_path, params: { token: "fcm-reassign-token" }, as: :json

      assert_response :ok
      other.reload
      assert_equal @user.id, other.user_id
      assert_equal Time.zone.parse("2026-12-12 11:00:00 UTC"), other.last_seen_at
    end
  end

  test "destroy removes token for current user" do
    NativePushToken.create!(user: @user, token: "fcm-remove-me")

    assert_difference -> { @user.native_push_tokens.count }, -1 do
      delete native_push_token_path, params: { token: "fcm-remove-me" }, as: :json
    end

    assert_response :success
    assert JSON.parse(response.body)["ok"]
  end

  test "requires authentication" do
    sign_out
    post native_push_token_path, params: { token: "fcm-anon" }, as: :json
    assert_response :unauthorized
    assert_equal false, JSON.parse(response.body)["ok"]
    assert_nil session[:return_to_after_authenticating]
  end

  test "rejects blank token" do
    assert_no_difference -> { NativePushToken.count } do
      post native_push_token_path, params: { token: "  " }, as: :json
    end

    assert_response :unprocessable_entity
    body = JSON.parse(response.body)
    assert_not body["ok"]
  end
end
