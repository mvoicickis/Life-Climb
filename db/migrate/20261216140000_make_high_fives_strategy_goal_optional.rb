# frozen_string_literal: true

class MakeHighFivesStrategyGoalOptional < ActiveRecord::Migration[8.1]
  def change
    change_column_null :high_fives, :strategy_goal_id, true
  end
end
