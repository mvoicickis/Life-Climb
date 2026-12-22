# frozen_string_literal: true

require "test_helper"

class StreakMomentTodayTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @user.daily_todos.delete_all
    sign_in_as @user
    @zone = "Europe/Berlin"
    @user.create_notification_preference!(time_zone: @zone) unless @user.notification_preference
    @user.notification_preference.update!(time_zone: @zone)
    @user.update!(last_streak_moment_on: nil) if @user.has_attribute?(:last_streak_moment_on)
    @today = Date.new(2026, 8, 6)
  end

  test "streak moment picture values expose share assets and never goal title" do
    travel_to Time.find_zone!(@zone).local(2026, 8, 6, 12, 0, 0) do
      secret = "SECRET GOAL XYZ"
      seed_climb!(@user, today_mission: "Today win")
      goal = @user.strategy_goals.find_by!(horizon: "goal")
      goal.update!(title: secret)
      journey = @user.primary_focused_journey
      project = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
      project.children.create!(
        user: @user,
        life_area: journey.life_area,
        life_journey: journey,
        horizon: "day",
        title: "Yesterday win",
        scheduled_on: @today - 1,
        position: 1,
        completed_at: Time.find_zone!(@zone).local(2026, 8, 5, 9, 0, 0)
      )
      project.children.find_by!(horizon: "day", title: "Today win")
        .update!(completed_at: Time.find_zone!(@zone).local(2026, 8, 6, 9, 0, 0))

      get dashboard_path
      assert_response :success
      node = css_select(".lp-streak-moment").first
      assert node, "expected streak moment overlay"
      html = node.to_s
      refute_includes html, secret

      assert_equal "2", node["data-streak-moment-days-value"]
      assert_includes node["data-streak-moment-mountain-src-value"].to_s, "mountain_trail_day"
      assert_equal "/icon-192.png", node["data-streak-moment-logo-src-value"]
      assert node["data-streak-moment-copied-note-value"].present?
      assert node["data-streak-moment-share-failed-note-value"].present?

      [
        node["data-streak-moment-days-value"],
        node["data-streak-moment-mountain-src-value"],
        node["data-streak-moment-logo-src-value"],
        node["data-streak-moment-picture-brand-value"],
        node["data-streak-moment-picture-words-value"],
        node["data-streak-moment-picture-line-value"],
        node["data-streak-moment-copied-note-value"],
        node["data-streak-moment-share-failed-note-value"]
      ].each do |attr|
        refute_includes attr.to_s, secret
      end
    end
  end

  test "streak moment share data never exposes goal title" do
    travel_to Time.find_zone!(@zone).local(2026, 8, 6, 12, 0, 0) do
      secret = "SECRET GOAL XYZ"
      seed_climb!(@user, today_mission: "Today win")
      journey = @user.primary_focused_journey
      goal = @user.strategy_goals.find_by!(horizon: "goal")
      goal.update!(title: secret)
      project = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
      project.children.create!(
        user: @user,
        life_area: journey.life_area,
        life_journey: journey,
        horizon: "day",
        title: "Yesterday win",
        scheduled_on: @today - 1,
        position: 1,
        completed_at: Time.find_zone!(@zone).local(2026, 8, 5, 9, 0, 0)
      )
      project.children.find_by!(horizon: "day", title: "Today win")
        .update!(completed_at: Time.find_zone!(@zone).local(2026, 8, 6, 9, 0, 0))

      get dashboard_path
      assert_response :success
      node = css_select(".lp-streak-moment").first
      assert node, "expected streak moment overlay"
      html = node.to_s
      refute_includes html, secret
      share_attr = node["data-streak-moment-share-text-value"]
      refute_includes share_attr.to_s, secret
      assert_includes share_attr.to_s, "?r=#{@user.referral_code}"
    end
  end

  test "today visit after mountain win shows streak moment once" do
    travel_to Time.find_zone!(@zone).local(2026, 8, 6, 12, 0, 0) do
      seed_climb!(@user, today_mission: "Today win")
      project = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
      journey = @user.primary_focused_journey
      yesterday = project.children.create!(
        user: @user,
        life_area: journey.life_area,
        life_journey: journey,
        horizon: "day",
        title: "Yesterday win",
        scheduled_on: @today - 1,
        position: 1,
        completed_at: Time.find_zone!(@zone).local(2026, 8, 5, 9, 0, 0)
      )
      assert yesterday.completed_at?

      today_battle = project.children.find_by!(horizon: "day", title: "Today win")
      today_battle.update!(completed_at: Time.find_zone!(@zone).local(2026, 8, 6, 9, 0, 0))

      get dashboard_path
      assert_response :success
      assert_select ".lp-streak-moment"
      assert_select ".lp-streak-moment__digit.is-new", text: "2"
      assert_equal @today, @user.reload.last_streak_moment_on

      get dashboard_path
      assert_response :success
      assert_select ".lp-streak-moment", count: 0
    end
  end

  test "Monday streak strip shows run pill past and future markers" do
    monday = Date.new(2026, 8, 10)
    sunday = monday - 1
    travel_to Time.find_zone!(@zone).local(2026, 8, 10, 12, 0, 0) do
      @user.update!(last_streak_moment_on: nil) if @user.has_attribute?(:last_streak_moment_on)
      seed_climb!(@user, today_mission: "Monday win")
      project = @user.strategy_goals.find_by!(horizon: "project", title: "Auth")
      journey = @user.primary_focused_journey
      project.children.create!(
        user: @user,
        life_area: journey.life_area,
        life_journey: journey,
        horizon: "day",
        title: "Sunday win",
        scheduled_on: sunday,
        position: 1,
        completed_at: Time.find_zone!(@zone).local(2026, 8, 9, 9, 0, 0)
      )
      project.children.find_by!(horizon: "day", title: "Monday win")
        .update!(completed_at: Time.find_zone!(@zone).local(2026, 8, 10, 9, 0, 0))

      get dashboard_path
      assert_response :success
      assert_select ".lp-streak-moment__week-labels span", count: 7
      assert_select ".lp-streak-moment__pill", count: 1
      assert_select ".lp-streak-moment__today", text: "✓"
      assert_select ".lp-streak-moment__past", count: 0
      assert_select ".lp-streak-moment__future", count: 6
      assert_select ".lp-streak-moment__day-mark", count: 0
    end
  end
end
