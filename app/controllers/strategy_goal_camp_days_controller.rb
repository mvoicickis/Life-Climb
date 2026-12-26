# frozen_string_literal: true

# The answers to "Your day is here!". "Yes, I made it" is the normal finish of a camp
# (StrategyGoalCompletionsController), so it is not here.
class StrategyGoalCampDaysController < ApplicationController
  before_action :set_camp

  # The climber closed the window. It doesn't come again for this date, whatever else is wrong with an old camp.
  def create
    @camp.update_columns(aim_asked_for: @camp.aim_on)
    head :no_content
  end

  # "Give me more time": a new day, later than today.
  def update
    day = Date.iso8601(params[:aim_on].to_s)
    return head :unprocessable_entity unless day > current_user.local_today

    @camp.update!(aim_on: day)
    head :no_content
  rescue ArgumentError, ActiveRecord::RecordInvalid
    head :unprocessable_entity
  end

  private

  def set_camp
    @camp = current_user.strategy_goals.for_kind("project").not_holding.incomplete.find(params[:strategy_goal_id])
  end
end
