# frozen_string_literal: true

# What a camp needs to show right after a win: the "Won" bar, the finish card and the party.
# The same for a tapped battle (BattleWinsController) and a counted one (StrategyQuantityLogsController).
# Needs MountainSheetRefresh and PushOfferEndpoint. Answer with battle_wins/create.
module CampSheetWin
  private

  def assign_camp_sheet_win!(battle, journey:, awarded:, win_number:, first_win:)
    assign_mountain_sheet_for!(battle)
    @journey = journey || @journey
    @awarded = awarded
    @battle = battle.reload
    @quiet_win = true
    @win_number = win_number
    @first_win_celebration = first_win
    @stream_push_offer_eligible = false
    return if @project.blank?

    days = @project.children.select { |child| child.day? && !child.holding? }
    @won_battles = days.select { |day| helpers.mountain_trail_done_today?(day) }
                       .sort_by { |d| [ d.scheduled_on || Date.new(9999), d.position.to_i, d.id ] }
    open_remaining = days.count do |day|
      helpers.mountain_trail_camp_due?(day) && !helpers.mountain_trail_done_today?(day)
    end
    won_today_count = days.count { |day| helpers.mountain_trail_won_today?(day) }
    # An old camp that counts can be finished by its number while battles are still open.
    @replace_camp_battles = (open_remaining.zero? && won_today_count.positive?) || @project.completed?
    @show_finish_camp_card = helpers.mountain_trail_finish_camp_card?(@project)
    @camp_push_offer_eligible = first_win && push_offer_eligible_for_win(win_number: win_number)
  end

  # The answer shows the win itself, so the next page must not celebrate it again.
  def discard_win_flash!
    %i[ap_gained battle_celebrate climb_boss climb_reward win_number push_offer_eligible].each { |key| flash.discard(key) }
  end
end
