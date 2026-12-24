# frozen_string_literal: true

module Strategy
  module Quantity
    # Reverse a quantity log (battle via daily_todo, or objective via practice_task).
    class Unlog
      def self.call(daily_todo: nil, practice_task: nil)
        new(daily_todo: daily_todo, practice_task: practice_task).call
      end

      def initialize(daily_todo:, practice_task:)
        @daily_todo = daily_todo
        @practice_task = practice_task
      end

      def call
        entry =
          if @practice_task.present?
            StrategyQuantityLog.find_by(practice_task_id: @practice_task.id)
          elsif @daily_todo.present?
            # Plain day battles only — ignore objective-scoped rows tied to the same todo.
            StrategyQuantityLog.where(daily_todo_id: @daily_todo.id, practice_task_id: nil).first || untied_entry
          end
        return if entry.blank?

        project = entry.strategy_goal
        ActiveRecord::Base.transaction do
          amount = entry.amount.to_d
          entry.destroy!
          # The camp was deleted: its number is kept, but there is no total left to change.
          next if project.blank?

          new_total =
            if project.quantity_range?
              StrategyQuantityLog.latest_amount_for(project)
            else
              [ project.current_amount.to_d - amount, BigDecimal("0") ].max
            end
          project.update!(current_amount: new_total)

          # A battle opens again by its own undo. Only a camp was finished by its total.
          if project.quantified? && !project.day? && !project.quantity_range? && new_total < project.target_amount.to_d
            project.reopen!
            Strategy::SyncCompletion.call(project: project)
          end
        end
        true
      end

      private

      # Numbers typed on the Mountain before 24 Dec 2026 know their battle and day, but not the row on Today.
      def untied_entry
        return if @daily_todo.strategy_goal_id.blank?

        StrategyQuantityLog
          .where(source_day_id: @daily_todo.strategy_goal_id, logged_on: @daily_todo.scheduled_on)
          .where(daily_todo_id: nil, practice_task_id: nil)
          .order(:id).last
      end
    end
  end
end
