# frozen_string_literal: true

# A battle that counts can have a goal "in total" (300 pages) or "each day" (8 hours).
# Empty means no goal, or a number from before this choice existed.
class AddQuantityGoalToStrategyGoals < ActiveRecord::Migration[8.1]
  def change
    add_column :strategy_goals, :quantity_goal, :string
  end
end
