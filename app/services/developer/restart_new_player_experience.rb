# frozen_string_literal: true

module Developer
  # Full New Player Experience restart for the developer account.
  # Wipes Strategy / journey data and habits (plus their logs/check-offs),
  # clears push / install-offer / tour state, resets Action Points to zero,
  # and resets the companion to fox (same as signup). Never deletes the User account.
  class RestartNewPlayerExperience
    class Error < StandardError; end

    def self.call(user:)
      new(user:).call
    end

    def self.allowed_environment?
      Rails.env.local? || ENV["ENABLE_DEVELOPER_TOOLS"] == "true"
    end

    def initialize(user:)
      @user = user
    end

    def call
      guard!

      ActiveRecord::Base.transaction do
        # Quantity logs FK to daily_todos — must go first (delete_all skips nullify callbacks).
        @user.strategy_quantity_logs.delete_all
        # Cheers that point at a battle or todo. delete_all skips dependent: :nullify.
        # A cheer with no battle already has nil ids and is left alone.
        HighFive.where(daily_todo_id: @user.daily_todos.select(:id)).update_all(daily_todo_id: nil)
        HighFive.where(strategy_goal_id: @user.strategy_goals.select(:id)).update_all(strategy_goal_id: nil)
        @user.daily_todos.delete_all
        StrategyGoal.with_holding_destroy(forget_wins: true) { @user.strategy_goals.destroy_all }
        @user.life_journeys.destroy_all
        # Journeys first: LifeArea has_many :life_journeys, dependent: :restrict_with_error
        @user.life_areas.destroy_all
        @user.strategy_point_ledgers.delete_all
        @user.life_point_ledgers.delete_all
        # Cascades daily_logs + completions via Habit dependent: :destroy.
        @user.habits.destroy_all
        @user.day_overshoot_bonuses.for_day(Date.current).delete_all
        @user.push_subscriptions.delete_all

        shown = Array(@user.support_milestones_shown).map(&:to_s)
        shown.delete(User::ADVENTURE_GUIDE_KEY)
        shown.delete(User::COMPANION_PICK_KEY)
        shown.reject! { |key| key.start_with?("first_tip_") }

        @user.update!(
          onboarding_completed_at: nil,
          planning_version: 2,
          strategy_points: 0,
          total_points: 0,
          best_day_ap: 0,
          character: "fox",
          climb_streak_days: 0,
          climb_streak_on: nil,
          climb_streak_freezes: 0,
          climb_streak_frozen_on: nil,
          day_shields_available: 1,
          day_shield_on: nil,
          support_milestones_shown: shown,
          first_tips_daily: {},
          push_offer_dismiss_count: 0,
          push_offer_dismissed_at: nil,
          push_offer_permission_denied_at: nil,
          push_offer_last_shown_on: nil,
          push_offer_show_days: 0,
          last_streak_moment_on: nil,
          streak_commitment_target_days: nil,
          streak_commitment_started_on: nil,
          streak_commit_declines: 0,
          install_offer_dismiss_count: 0,
          install_offer_dismissed_at: nil,
          install_offer_installed_at: nil,
          mountain_trail_tour_ack: 0
        )
      end

      @user.mark_companion_pick_done!

      @user
    end

    private

    def guard!
      return if self.class.allowed_environment?

      raise Error, "RestartNewPlayerExperience is disabled outside local environments"
    end
  end
end
