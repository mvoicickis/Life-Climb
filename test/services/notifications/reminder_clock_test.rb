# frozen_string_literal: true

require "test_helper"

module Notifications
  class ReminderClockTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @user = users(:one)
      @user.notification_preference&.destroy
      @user.push_subscriptions.delete_all
      @user.native_push_tokens.delete_all
      @user.daily_todos.delete_all
      @user.native_push_tokens.create!(token: "reminder-clock", platform: "android")
      @user.create_notification_preference!(time_zone: "Europe/Berlin")
      @user.update_columns(last_opened_on: nil)
    end

    test "the morning reminder goes out at 7:15 on the climber's clock, once" do
      assert_equal 0, reminders_after_look_at(7, 10)
      assert_equal 1, reminders_after_look_at(7, 15)
      assert_equal 0, reminders_after_look_at(7, 20)
      assert_equal 0, reminders_after_look_at(9, 0)
    end

    test "the evening reminder goes out at 19:15 on the climber's clock, once" do
      assert_equal 0, reminders_after_look_at(19, 10)
      assert_equal 1, reminders_after_look_at(19, 15)
      assert_equal 0, reminders_after_look_at(19, 20)
    end

    test "no morning reminder for someone who already opened the app that day" do
      @user.update_columns(last_opened_on: Date.new(2026, 8, 6))

      assert_equal 0, reminders_after_look_at(7, 15)
    end

    test "a broken morning run doesn't stop the evening run or the clock" do
      original = MorningNudgeRun.method(:call)
      MorningNudgeRun.define_singleton_method(:call) { raise "broken" }

      assert_equal 1, reminders_after_look_at(19, 15)
    ensure
      MorningNudgeRun.define_singleton_method(:call, original)
    end

    test "it looks every five minutes, on the minute" do
      assert_equal 1, ReminderClock.seconds_to_next_look(Time.utc(2026, 8, 6, 5, 14, 59))
      assert_equal 300, ReminderClock.seconds_to_next_look(Time.utc(2026, 8, 6, 5, 15, 0))
      assert_equal 120, ReminderClock.seconds_to_next_look(Time.utc(2026, 8, 6, 5, 18, 0))
    end

    private

    # Only this climber's reminders: other fixtures may have a phone too.
    def reminders_after_look_at(hour, minute)
      travel_to Time.find_zone!("Europe/Berlin").local(2026, 8, 6, hour, minute, 0) do
        clear_enqueued_jobs
        ReminderClock.look
        enqueued_jobs.count { |job| job["job_class"] == "SendWebPushJob" && job["arguments"].first == @user.id }
      end
    end
  end
end
