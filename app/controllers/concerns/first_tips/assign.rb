# frozen_string_literal: true

module FirstTips
  module Assign
    extend ActiveSupport::Concern

    private

    def assign_first_tip_for_today!
      assign_first_tip!(
        page: :today,
        open_battle_count: @battle_open_count.to_i,
        streak_moment: @streak_moment.present?,
        climb_reward: flash[:climb_reward].present?,
        plan_route: @show_plan_route == true,
        all_clear: @battlefield_health.all_clear?
      )
    end

    def assign_first_tip_for_mountain!
      if params[:open_base].present?
        @first_tip = nil
        return
      end

      journey = @journey || current_user.primary_focused_journey
      assign_first_tip!(
        page: :mountain,
        first_camp_reveal: journey&.first_camp_reveal_pending? == true
      )
    end

    def assign_first_tip_for_you!
      assign_first_tip!(page: :you)
    end

    def assign_first_tip!(page:, open_battle_count: 0, streak_moment: false,
                          climb_reward: false, plan_route: false,
                          first_camp_reveal: false, all_clear: false)
      if read_only_impersonation?
        @first_tip = nil
        return
      end

      context = FirstTips::Context.new(
        page: page,
        open_battle_count: open_battle_count,
        read_only_impersonation: false,
        streak_moment: streak_moment,
        climb_reward: climb_reward,
        plan_route: plan_route,
        first_camp_reveal: first_camp_reveal,
        all_clear: all_clear
      )
      @first_tip = FirstTips.next_tip_for(user: current_user, page: page, context: context)
    end
  end
end
