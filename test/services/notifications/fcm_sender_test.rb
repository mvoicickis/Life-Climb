# frozen_string_literal: true

require "test_helper"

module Notifications
  class FcmSenderTest < ActiveSupport::TestCase
    test "reuses the access token until one minute before expiry" do
      fetches = 0
      sender = FcmSender
      original = sender.method(:request_access_token)
      sender.define_singleton_method(:request_access_token) do
        fetches += 1
        [ "cached-token", Time.current + 3600 ]
      end
      sender.reset_cache!

      travel_to Time.utc(2026, 12, 12, 12, 0, 0) do
        assert_equal "cached-token", sender.send(:access_token)
        assert_equal "cached-token", sender.send(:access_token)
        assert_equal 1, fetches

        travel 58.minutes
        assert_equal "cached-token", sender.send(:access_token)
        assert_equal 1, fetches

        travel 61.seconds
        sender.send(:access_token)
        assert_equal 2, fetches
      end
    ensure
      sender.define_singleton_method(:request_access_token, original)
      sender.reset_cache!
    end
  end
end
