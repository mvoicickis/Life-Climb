# frozen_string_literal: true

module Notifications
  # Morning nudge, started by ReminderClock: subscribed users from 7:15 to 11:59 local, once per local day.
  class MorningNudgeRun
    MORNING_HOURS = (7..11).freeze
    KIND = "morning"
    PUSH_IMAGE_PATH = "/images/push_mountain.webp"
    SENT_ON_COLUMN = :last_morning_nudge_sent_on

    Result = Struct.new(:considered, :sent, :skipped, keyword_init: true)

    def self.call
      new.call
    end

    def call
      considered = 0
      sent = 0
      skipped = 0

      NudgeCandidateScope.users(kind: :morning, hours: MORNING_HOURS).find_each do |user|
        considered += 1
        if enqueue!(user)
          sent += 1
        else
          skipped += 1
        end
      end

      Result.new(considered: considered, sent: sent, skipped: skipped)
    end

    private

    def enqueue!(user)
      pref = user.notification_preference
      return false if pref.blank? || pref.time_zone.blank?

      local_time = Time.current.in_time_zone(pref.time_zone)
      return false unless MORNING_HOURS.cover?(local_time.hour)

      local_date = local_time.to_date

      return false if user.last_opened_on == local_date

      gate = NotificationGate.allow?(user: user, kind: KIND)
      return false unless gate.allowed?

      locale = :en
      open_battle = OpenBattle.for(user: user, on: local_date)
      EnsureFocusForOpenBattle.call(user: user, open_battle: open_battle)
      copy = camp_day_copy(user, local_date, locale) ||
             MorningNudgeCopy.for(user: user, date: local_date, locale: locale, open_battle: open_battle)
      badge = Today::BattleOpenCount.for(user: user, on: local_date)

      return false unless claim_send_date!(pref, local_date)

      Today::DayShield.reconcile!(user: user)

      SendWebPushJob.perform_later(
        user.id,
        {
          "title" => copy.title,
          "body" => copy.body,
          "url" => copy.url,
          "kind" => KIND,
          "badge" => badge,
          "tag" => "daily-nudge",
          "image" => PushAssetUrl.call(PUSH_IMAGE_PATH)
        }
      )
      true
    rescue ArgumentError, TZInfo::InvalidTimezoneIdentifier => e
      Rails.logger.warn("[MorningNudgeRun] skip user=#{user.id} #{e.class}: #{e.message}")
      false
    rescue StandardError => e
      Rails.logger.warn("[MorningNudgeRun] fail user=#{user.id} #{e.class}: #{e.message}")
      false
    end

    # "Your day is here!" takes the place of the normal text, only on the day itself, so it never nags.
    # No camp name: other people can see the phone. The app then opens with the window.
    def camp_day_copy(user, local_date, locale)
      return unless Strategy::CampDay.waiting(user).exists?(aim_on: local_date)

      MorningNudgeCopy::Result.new(
        title: I18n.t("notifications.camp_day_push.title", locale: locale),
        body: I18n.t("notifications.camp_day_push.body", locale: locale),
        url: "/dashboard"
      )
    end

    def claim_send_date!(pref, local_date)
      column = SENT_ON_COLUMN.to_s
      NotificationPreference.where(id: pref.id)
                            .where("#{column} IS NULL OR #{column} != ?", local_date)
                            .update_all(column => local_date, updated_at: Time.current) == 1
    end
  end
end
