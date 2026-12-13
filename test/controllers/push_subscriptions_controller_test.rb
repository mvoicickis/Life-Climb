# frozen_string_literal: true

require "test_helper"

class PushSubscriptionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "create saves time zone when preference missing" do
    @user.notification_preference&.destroy

    post push_subscription_path,
         params: {
           time_zone: "Europe/Berlin",
           subscription: {
             endpoint: "https://push.example/tz-device",
             p256dh: "p256dh-key",
             auth: "auth-key"
           }
         },
         as: :json

    assert_response :created
    assert_equal "Europe/Berlin", @user.reload.notification_preference.time_zone
  end

  test "create does not overwrite existing time zone" do
    @user.create_notification_preference!(time_zone: "America/New_York")

    post push_subscription_path,
         params: {
           time_zone: "Europe/Berlin",
           subscription: {
             endpoint: "https://push.example/tz-keep",
             p256dh: "p256dh-key",
             auth: "auth-key"
           }
         },
         as: :json

    assert_response :created
    assert_equal "America/New_York", @user.reload.notification_preference.time_zone
  end

  test "create saves subscription for current user" do
    assert_difference -> { @user.push_subscriptions.count }, 1 do
      post push_subscription_path,
           params: {
             subscription: {
               endpoint: "https://push.example/device-a",
               p256dh: "p256dh-key",
               auth: "auth-key"
             }
           },
           as: :json
    end

    assert_response :created
    body = JSON.parse(response.body)
    assert body["ok"]
    sub = @user.push_subscriptions.find_by!(endpoint: "https://push.example/device-a")
    assert_equal "p256dh-key", sub.p256dh
    assert_equal "auth-key", sub.auth
  end

  test "create reassigns endpoint from another user and refreshes last_seen_at" do
    other = PushSubscription.create!(
      user: users(:two),
      endpoint: "https://push.example/shared-device",
      p256dh: "old",
      auth: "old",
      last_seen_at: 2.days.ago
    )

    travel_to Time.zone.parse("2026-11-19 15:00:00 UTC") do
      post push_subscription_path,
           params: {
             subscription: {
               endpoint: "https://push.example/shared-device",
               p256dh: "new-pk",
               auth: "new-auth"
             }
           },
           as: :json

      assert_response :ok
      other.reload
      assert_equal @user.id, other.user_id
      assert_equal "new-pk", other.p256dh
      assert_equal "new-auth", other.auth
      assert_equal Time.zone.parse("2026-11-19 15:00:00 UTC"), other.last_seen_at
    end
  end

  test "create upsert refreshes last_seen_at for the same user" do
    sub = PushSubscription.create!(
      user: @user,
      endpoint: "https://push.example/same-device",
      p256dh: "old-pk",
      auth: "old-auth",
      last_seen_at: 3.days.ago
    )

    travel_to Time.zone.parse("2026-11-19 16:00:00 UTC") do
      assert_no_difference -> { PushSubscription.count } do
        post push_subscription_path,
             params: {
               subscription: {
                 endpoint: "https://push.example/same-device",
                 p256dh: "fresh-pk",
                 auth: "fresh-auth"
               }
             },
             as: :json
      end

      assert_response :ok
      sub.reload
      assert_equal "fresh-pk", sub.p256dh
      assert_equal Time.zone.parse("2026-11-19 16:00:00 UTC"), sub.last_seen_at
    end
  end

  test "destroy removes subscription by endpoint" do
    PushSubscription.create!(
      user: @user,
      endpoint: "https://push.example/to-remove",
      p256dh: "pk",
      auth: "auth"
    )

    assert_difference -> { @user.push_subscriptions.count }, -1 do
      delete push_subscription_path, params: { endpoint: "https://push.example/to-remove" }, as: :json
    end

    assert_response :success
    assert JSON.parse(response.body)["ok"]
  end

  test "test enqueues SendWebPushJob when subscribed" do
    PushSubscription.create!(
      user: @user,
      endpoint: "https://push.example/test-device",
      p256dh: "pk",
      auth: "auth"
    )

    assert_enqueued_with(job: SendWebPushJob) do
      post test_push_subscription_path, as: :json
    end

    assert_response :success
  end

  test "test enqueues when only a native token exists" do
    @user.native_push_tokens.create!(token: "settings-native-token", platform: "android")

    assert_enqueued_with(job: SendWebPushJob) do
      post test_push_subscription_path, as: :json
    end

    assert_response :success
  end

  test "test fails without subscription" do
    post test_push_subscription_path, as: :json
    assert_response :unprocessable_entity
  end

  test "requires authentication" do
    sign_out
    post push_subscription_path,
         params: {
           subscription: {
             endpoint: "https://push.example/anon",
             p256dh: "pk",
             auth: "auth"
           }
         },
         as: :json
    assert_response :unauthorized
  end
end
