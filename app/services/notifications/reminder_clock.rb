# frozen_string_literal: true

module Notifications
  # Our own clock for the morning and evening reminders. It runs inside the web server
  # (started in config/puma.rb), because GitHub starts its hourly job only a few times a day.
  # Looking often is safe: each reminder is claimed once per local day in the database,
  # also when two servers run side by side during a deploy.
  class ReminderClock
    EVERY_SECONDS = 5 * 60

    class << self
      def start
        return if @thread&.alive?

        Rails.logger.info("[ReminderClock] started")
        @thread = Thread.new do
          Thread.current.name = "reminder-clock"
          loop do
            sleep seconds_to_next_look
            look
          end
        end
      end

      # Always on :00, :05, :10 and so on, so a reminder for 7:15 goes out at 7:15.
      def seconds_to_next_look(now = Time.now)
        EVERY_SECONDS - (now.to_i % EVERY_SECONDS)
      end

      # Never raises: one bad look must not stop the clock.
      def look
        Rails.application.executor.wrap do
          run(MorningNudgeRun)
          run(EveningNudgeRun)
        end
      rescue StandardError => e
        Rails.logger.error("[ReminderClock] #{e.class}: #{e.message}")
      end

      private

      def run(reminder)
        result = reminder.call
        Rails.logger.info("[ReminderClock] #{reminder::KIND} sent=#{result.sent}") if result.sent.positive?
      rescue StandardError => e
        Rails.logger.error("[ReminderClock] #{reminder::KIND} #{e.class}: #{e.message}")
      end
    end
  end
end
