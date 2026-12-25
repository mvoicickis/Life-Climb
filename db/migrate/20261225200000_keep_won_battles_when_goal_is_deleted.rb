# frozen_string_literal: true

# A won battle stays won when the battle or its goal is deleted. The win lives on in its
# daily todo: kept_goal_id is the id of the deleted battle, kept_journey_id its mountain.
class KeepWonBattlesWhenGoalIsDeleted < ActiveRecord::Migration[8.1]
  def up
    add_column :daily_todos, :kept_goal_id, :integer
    add_column :daily_todos, :kept_journey_id, :integer

    # Give back wins that were lost before this change. The old id is unknown, so 0.
    # A won battle with the same name still exists: that one was brought back with Undo and counts already.
    execute <<~SQL.squish
      UPDATE daily_todos SET kept_goal_id = 0
      WHERE strategy_goal_id IS NULL
        AND tag = 'strategy'
        AND completed_at IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM strategy_goals
          WHERE strategy_goals.user_id = daily_todos.user_id
            AND strategy_goals.title = daily_todos.title
            AND strategy_goals.completed_at IS NOT NULL
        )
    SQL
  end

  def down
    remove_column :daily_todos, :kept_journey_id
    remove_column :daily_todos, :kept_goal_id
  end
end
