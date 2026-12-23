# frozen_string_literal: true

class KeepQuantityLogsWhenGoalIsDeleted < ActiveRecord::Migration[8.1]
  def change
    change_column_null :strategy_quantity_logs, :strategy_goal_id, true
    add_column :strategy_quantity_logs, :goal_snapshot, :json
  end
end
