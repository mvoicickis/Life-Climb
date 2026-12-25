# frozen_string_literal: true

module Strategy
  # "Your day is here!": the one camp to ask about right now, on the climber's own clock.
  # Each date is asked about once. Days that passed while the app was closed still count.
  class CampDay
    def self.for(user)
      waiting(user).first
    end

    # All camps whose day has come and that were not asked about yet, the oldest day first.
    def self.waiting(user)
      user.strategy_goals.for_kind("project").not_holding.incomplete
          .where(life_journey_id: user.life_journeys.active.select(:id))
          .where(aim_on: ..user.local_today)
          .where("aim_asked_for IS NULL OR aim_asked_for <> aim_on")
          .order(:aim_on, :id)
    end
  end
end
