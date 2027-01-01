# frozen_string_literal: true

class NewStart
  # Plants the guest's one mountain and first battle, or renames them in place.
  # One lock and one transaction: never two mountains, never half saved.
  class PlantFirstWin
    class Error < StandardError; end

    CAMP_TITLES = [ "First camp" ].freeze

    def self.call(user:, goal_words:, win_words:)
      new(user:, goal_words:, win_words:).call
    end

    def initialize(user:, goal_words:, win_words:)
      @user = user
      @goal_words = NewStart.clip_words(goal_words)
      @win_words = NewStart.clip_words(win_words)
    end

    def call
      raise Error, "goal" if @goal_words.blank?
      raise Error, "win" if @win_words.blank?

      @user.with_lock do
        @user.reload
        journey = existing_journey
        if journey
          rename!(journey)
        else
          plant!
        end

        @user.update!(
          start_draft: NewStart.draft_for(@user).merge(
            "win" => @win_words,
            "win_ready" => true
          )
        )
      end
    end

    private

    def existing_journey
      @user.life_journeys.active.order(id: :desc).find do |journey|
        journey.setup_flag(Onboarding::Bootstrap::BOOTSTRAP_FLAG) == "true"
      end
    end

    def plant!
      result = Onboarding::Bootstrap.call(
        user: @user,
        goal_title: @goal_words,
        camp_titles: CAMP_TITLES,
        complete_onboarding: false,
        first_camp_reveal_status: "done"
      )
      Onboarding::PlantBattles.call(
        user: @user,
        journey: result.journey,
        battle_titles: [ @win_words ]
      )
    end

    def rename!(journey)
      journey.update!(
        title: @goal_words,
        ideal_scene: I18n.t("v2_onboarding.default_ideal", title: @goal_words)
      )

      goal = @user.strategy_goals.where(life_journey_id: journey.id).for_kind("goal").first
      raise Error, "goal missing" if goal.blank?

      goal.update!(title: @goal_words)

      battle = first_battle(journey)
      raise Error, "battle missing" if battle.blank?
      return if battle.completed?

      battle.update!(title: @win_words)
      Strategy::CascadeToDaily.sync_goal!(user: @user, goal: battle)
    end

    def first_battle(journey)
      camp_id = journey.setup_flag(Onboarding::Bootstrap::FIRST_CAMP_ID_FLAG).to_i
      return if camp_id.zero?

      camp = @user.strategy_goals
        .where(life_journey_id: journey.id)
        .for_kind("project")
        .not_holding
        .find_by(id: camp_id)
      return if camp.blank?

      @user.strategy_goals
        .where(life_journey_id: journey.id, parent_id: camp.id)
        .for_kind("day")
        .not_holding
        .order(:id)
        .first
    end
  end
end
