# frozen_string_literal: true

# The day the climber wants to finish a camp. Empty means no date.
# Not `due_on`: every camp has that one, copied from its goal, and no battle may come after it.
class AddAimOnToStrategyGoals < ActiveRecord::Migration[8.1]
  def change
    add_column :strategy_goals, :aim_on, :date
  end
end
