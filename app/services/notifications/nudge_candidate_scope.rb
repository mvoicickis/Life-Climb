# frozen_string_literal: true

module Notifications
  # Push subscribers in a local-time window who have not been nudged yet today (local date).
  module NudgeCandidateScope
    KINDS = %i[morning evening].freeze
    # The first reminder goes out a quarter past the first hour: 7:15 and 19:15, never at 7:00 sharp.
    START_MINUTE = 15

    PLUCK_COLUMNS = {
      morning: [
        "users.id",
        "notification_preferences.time_zone",
        "notification_preferences.last_morning_nudge_sent_on"
      ],
      evening: [
        "users.id",
        "notification_preferences.time_zone",
        "notification_preferences.last_evening_nudge_sent_on"
      ]
    }.freeze

    module_function

    def users(kind:, hours:)
      kind = kind.to_sym
      raise ArgumentError, "unsupported nudge kind: #{kind.inspect}" unless KINDS.include?(kind)

      scope = subscribed_with_preferences
      scope = apply_gate_sql_filters(scope)
      apply_local_window(scope, hours: hours, kind: kind)
    end

    def subscribed_with_preferences
      User.with_push_channel
          .joins(:notification_preference)
          .where.not(notification_preferences: { time_zone: [ nil, "" ] })
    end

    def apply_gate_sql_filters(scope)
      scope.where.not(notification_preferences: { frequency: "off", vacation_paused: true })
           .where(
             "notification_preferences.vacation_until IS NULL OR notification_preferences.vacation_until < ?",
             Date.current
           )
           .where(
             "notification_preferences.snoozed_until IS NULL OR notification_preferences.snoozed_until <= ?",
             Time.current
           )
    end

    def apply_local_window(scope, hours:, kind:)
      pluck_columns = PLUCK_COLUMNS.fetch(kind) do
        raise ArgumentError, "unsupported nudge kind: #{kind.inspect}"
      end

      rows = scope.pluck(*pluck_columns)
      eligible_ids = rows.filter_map do |user_id, time_zone, sent_on|
        next if time_zone.blank?

        local = Time.current.in_time_zone(time_zone)
        next unless hours.cover?(local.hour)
        next if local.hour == hours.first && local.min < START_MINUTE

        local_date = local.to_date
        next if sent_on == local_date

        user_id
      rescue ArgumentError, TZInfo::InvalidTimezoneIdentifier
        nil
      end

      User.where(id: eligible_ids)
    end
  end
end
