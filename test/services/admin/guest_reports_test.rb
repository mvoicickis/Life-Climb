# frozen_string_literal: true

require "test_helper"

module Admin
  class GuestReportsTest < ActiveSupport::TestCase
    ANDROID_UA =
      "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) " \
      "Chrome/120.0.0.0 Mobile Safari/537.36"

    test "each report keeps the same numbers after a guest is added" do
      before = report_snapshot

      guest = User.create_guest!
      guest.sessions.create!(user_agent: ANDROID_UA, ip_address: "127.0.0.1")
      Analytics::Track.call(user: guest, name: "onboarding_step_viewed", properties: { step: "goal" })
      Analytics::Track.call(user: guest, name: "onboarding_step_completed", properties: { step: "goal" })

      after = report_snapshot

      assert_equal before, after
    end

    private

    def report_snapshot
      funnel = UserFunnel.call
      testers = Testers.call(filter: Testers::FILTER_EVERYONE)
      tester_stats = Testers.new.device_dashboard_stats(berlin_today: Testers.berlin_today)
      roster = BetaTestersRoster.call
      metrics = Metrics.call
      steps = OnboardingStepFunnel.call[:rows]
      weekly = BetaTestersWeeklyStats.call

      {
        user_funnel_rows: funnel[:rows].size,
        user_funnel_signed_up: funnel[:stage_counts][:signed_up],
        testers_rows: testers.size,
        testers_play: tester_stats[:play_app_testers],
        testers_android_today: tester_stats[:android_climbed_today],
        roster_not_testers: roster[:not_testers].size,
        roster_testers: roster[:testers].size,
        roster_no_account: roster[:no_account].size,
        metrics_users_total: metrics[:cards][:users_total],
        metrics_users_week: metrics[:cards][:users_week],
        metrics_users_month: metrics[:cards][:users_month],
        onboarding_steps: steps.map { |row| [ row.key, row.viewed, row.completed, row.skipped ] },
        weekly_invites_this: weekly[:karen].this_week.invites_sent,
        weekly_invites_last: weekly[:karen].last_week.invites_sent,
        weekly_funnel: weekly[:funnel].map { |step| [ step.key, step.count ] }
      }
    end
  end
end
