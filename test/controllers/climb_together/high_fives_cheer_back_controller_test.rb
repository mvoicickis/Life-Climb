# frozen_string_literal: true

require "test_helper"

module ClimbTogether
  class HighFivesCheerBackControllerTest < ActionDispatch::IntegrationTest
    setup do
      @viewer = users(:one)
      @partner = users(:two)
      @stranger = users(:admin)
      ClimbPartnership.delete_all
      HighFive.delete_all
      @zone = "Europe/Berlin"
      @partner.create_notification_preference!(time_zone: @zone) unless @partner.notification_preference
      @partner.notification_preference.update!(time_zone: @zone)

      travel_to Time.find_zone!(@zone).local(2026, 11, 17, 12, 0, 0) do
        seed_climb!(@viewer)
        seed_climb!(@partner, area_key: "self", today_mission: "Partner win")
      end
      @battle = @partner.strategy_goals.find_by!(horizon: "day", title: "Partner win")
      invite = Invite.call(user: @viewer)
      Accept.call(user: @partner, token: invite.token)
      sign_in_as @viewer
    end

    test "session is required" do
      sign_out

      travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
        assert_no_difference -> { HighFive.count } do
          post climb_together_high_five_back_path, as: :json
        end
        assert_response :unauthorized
      end
    end

    test "sent ignores any partner param and does not complete a battle" do
      travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
        assert_nil @battle.completed_at

        assert_difference -> { HighFive.count }, 1 do
          post climb_together_high_five_back_path,
               params: { partner_id: @stranger.id, to_user_id: @stranger.id, strategy_goal_id: @battle.id },
               as: :json
        end

        assert_response :success
        assert_equal "sent", JSON.parse(response.body)["status"]
        high_five = HighFive.order(:id).last
        assert_equal @viewer.id, high_five.from_user_id
        assert_equal @partner.id, high_five.to_user_id
        assert_not_equal @stranger.id, high_five.to_user_id
        assert_nil high_five.strategy_goal_id
        assert_nil high_five.daily_todo_id
        assert_nil @battle.reload.completed_at
      end
    end

    test "already and no_partner" do
      travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
        post climb_together_high_five_back_path, as: :json
        assert_equal "sent", JSON.parse(response.body)["status"]

        assert_no_difference -> { HighFive.count } do
          post climb_together_high_five_back_path, params: { partner_id: @stranger.id }, as: :json
        end
        assert_equal "already", JSON.parse(response.body)["status"]

        End.call(user: @viewer)
        assert_no_difference -> { HighFive.count } do
          post climb_together_high_five_back_path, as: :json
        end
        assert_equal "no_partner", JSON.parse(response.body)["status"]
      end
    end

    test "turbo stream carries the sent line" do
      travel_to Time.find_zone!(@zone).local(2026, 11, 17, 14, 0, 0) do
        post climb_together_high_five_back_path, as: :turbo_stream

        assert_response :success
        assert_match(/today-cheer-back/, response.body)
        assert_match(/High-five sent/, response.body)
      end
    end
  end
end
