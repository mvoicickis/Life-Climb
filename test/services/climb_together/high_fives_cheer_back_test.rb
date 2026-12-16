# frozen_string_literal: true

require "test_helper"

module ClimbTogether
  module HighFives
    class CheerBackTest < ActiveJob::TestCase
      setup do
        @from = users(:one)
        @to = users(:two)
        ClimbPartnership.delete_all
        HighFive.delete_all

        @zone = "Europe/Berlin"
        @to.create_notification_preference!(time_zone: @zone) unless @to.notification_preference
        @to.notification_preference.update!(time_zone: @zone)
        @from.update!(name: "Alex", avatar_key: nil)

        travel_to Time.find_zone!(@zone).local(2026, 11, 17, 12, 0, 0) do
          seed_climb!(@to, today_mission: "Partner battle")
        end
        @battle = @to.strategy_goals.find_by!(horizon: "day", title: "Partner battle")
        @todo = @to.daily_todos.find_by!(strategy_goal_id: @battle.id)

        invite = Invite.call(user: @from)
        Accept.call(user: @to, token: invite.token)
      end

      test "sent inserts one cheer with no battle and one push with no goal text" do
        travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
          battles_before = completion_snapshot

          result = nil
          assert_difference -> { HighFive.count }, 1 do
            assert_enqueued_jobs 1, only: SendWebPushJob do
              result = CheerBack.call(from: @from)
            end
          end

          assert_equal :sent, result
          high_five = HighFive.order(:id).last
          assert_equal @from, high_five.from_user
          assert_equal @to, high_five.to_user
          assert_nil high_five.strategy_goal_id
          assert_nil high_five.strategy_goal
          assert_nil high_five.daily_todo_id
          assert_nil high_five.daily_todo
          assert_equal battles_before, completion_snapshot

          job = enqueued_jobs.find { |enqueued| enqueued["job_class"] == "SendWebPushJob" }
          assert job
          user_id, payload = ActiveJob::Arguments.deserialize(job["arguments"])
          assert_equal @to.id, user_id
          assert_equal "Alex 🙌", payload["title"]
          assert_equal "High-fived you back.", payload["body"]
          assert_equal "/dashboard", payload["url"]
          assert_equal "high_five", payload["kind"]
          assert_equal "high_five", payload["tag"]
          refute_includes payload["title"], @battle.title
          refute_includes payload["body"], @battle.title
          refute_match(/battle|goal/i, payload["body"])
          payload.each_value do |value|
            next unless value.is_a?(String)

            refute_includes value, @battle.title
          end
        end
      end

      test "already returns without a second cheer or a second push" do
        travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
          assert_equal :sent, CheerBack.call(from: @from)
          clear_enqueued_jobs

          assert_no_difference -> { HighFive.count } do
            assert_no_enqueued_jobs only: SendWebPushJob do
              assert_equal :already, CheerBack.call(from: @from)
            end
          end
        end
      end

      test "already when a battle cheer exists today" do
        travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
          HighFive.create!(from_user: @from, to_user: @to, strategy_goal: @battle)
          clear_enqueued_jobs

          assert_no_difference -> { HighFive.count } do
            assert_no_enqueued_jobs only: SendWebPushJob do
              assert_equal :already, CheerBack.call(from: @from)
            end
          end
          assert_nil @battle.reload.completed_at
        end
      end

      test "no_partner returns without a cheer or a push" do
        End.call(user: @from)

        travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
          assert_no_difference -> { HighFive.count } do
            assert_no_enqueued_jobs only: SendWebPushJob do
              assert_equal :no_partner, CheerBack.call(from: @from)
            end
          end
        end
      end

      private

      def completion_snapshot
        user_ids = [ @from.id, @to.id ]
        {
          battles: StrategyGoal.where(user_id: user_ids, horizon: "day").order(:id).pluck(:id, :completed_at),
          todos: DailyTodo.where(user_id: user_ids).order(:id).pluck(:id, :completed_at)
        }
      end
    end
  end
end
