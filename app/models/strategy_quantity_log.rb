# frozen_string_literal: true

# One amount logged toward a quantified path-level project (battle or objective).
# Numbers outlive their camp: when it is deleted, strategy_goal_id is cleared and
# goal_snapshot keeps what the number was about (see StrategyGoal#keep_quantity_logs).
class StrategyQuantityLog < ApplicationRecord
  belongs_to :user
  belongs_to :strategy_goal, optional: true
  belongs_to :source_day, class_name: "StrategyGoal", optional: true
  belongs_to :daily_todo, optional: true
  belongs_to :practice_task, optional: true

  validates :amount, numericality: { greater_than: 0 }
  validates :unit, presence: true, length: { maximum: 40 }
  validates :logged_on, presence: true
  validates :strategy_goal, presence: true, on: :create

  # Newest number of a camp or battle, 0 when there is none.
  def self.latest_amount_for(goal)
    where(strategy_goal_id: goal.id).order(logged_on: :desc, id: :desc).pick(:amount) || BigDecimal("0")
  end
end
