# frozen_string_literal: true

module Dashboard
  # The numbers for the "Camp finished!" party on Today.
  module CampFinishedMoment
    JUST_FINISHED = 10.minutes

    private

    # Needs assign_today_top_card! first, for the days climbed.
    def camp_finished_moment_for(camp, nodes:)
      {
        camp_name: camp.title,
        battles_won: battles_won_in(camp),
        days_climbed: @today_days_climbed.to_i,
        camps_done: nodes.count { |node| node.state == :done },
        camps_total: [ nodes.size, 1 ].max,
        summit: nodes.present? && nodes.all? { |node| node.state == :done }
      }
    end

    # The same number as on Stats: a daily battle counts once for every day it was won.
    def battles_won_in(camp)
      rows = Stats::BattleWins.call(user: current_user, journey: camp.life_journey).by_camp
      rows.find { |row| row[:project_id] == camp.id }&.fetch(:wins) || 0
    end

    # dashboard?camp_finished=ID, right after "Yes, I made it". An old link shows nothing.
    def assign_camp_finished_moment_from_link!
      return if params[:camp_finished].blank?

      camp = current_user.strategy_goals.for_kind("project").not_holding.find_by(id: params[:camp_finished])
      return unless camp&.parent&.plan? && camp.completed_at&.after?(JUST_FINISHED.ago)

      @camp_finished_moment = camp_finished_moment_for(camp, nodes: Strategy::Trail.for(plan: camp.parent).nodes)
    end
  end
end
