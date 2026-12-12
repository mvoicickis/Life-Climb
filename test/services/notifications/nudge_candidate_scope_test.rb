# frozen_string_literal: true

require "test_helper"

module Notifications
  class NudgeCandidateScopeTest < ActiveSupport::TestCase
    test "rejects unknown kind" do
      assert_raises(ArgumentError) do
        NudgeCandidateScope.users(kind: :midnight, hours: (7..11))
      end
    end

    test "includes native-only users and web subscribers" do
      web_user = users(:one)
      native_user = users(:two)
      outsider = users(:admin)
      [ web_user, native_user, outsider ].each do |user|
        user.push_subscriptions.delete_all
        user.native_push_tokens.delete_all
        user.notification_preference&.destroy
        user.create_notification_preference!(time_zone: "UTC")
      end

      PushSubscription.create!(
        user: web_user,
        endpoint: "https://push.example/nudge-web-only",
        p256dh: "p256dh-key",
        auth: "auth-key"
      )
      native_user.native_push_tokens.create!(token: "nudge-native-only", platform: "android")

      travel_to Time.utc(2026, 12, 12, 8, 0, 0) do
        ids = NudgeCandidateScope.users(kind: :morning, hours: (7..11)).pluck(:id)
        assert_includes ids, web_user.id
        assert_includes ids, native_user.id
        refute_includes ids, outsider.id
      end
    end
  end
end
