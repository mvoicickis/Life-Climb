# frozen_string_literal: true

# The date (aim_on) we already asked about in the window "Your day is here!".
# A new date is a new question, so the window comes again without any cleaning up.
class AddAimAskedForToStrategyGoals < ActiveRecord::Migration[8.1]
  def change
    add_column :strategy_goals, :aim_asked_for, :date
  end
end
