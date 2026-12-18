# frozen_string_literal: true

require "test_helper"

class FirstTipsMountainVisitTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(
      name: "Alex",
      email_address: "first-tip-mtn-visit-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345",
      onboarding_completed_at: Time.current
    )
    @result = Onboarding::Bootstrap.call(
      user: @user,
      goal_title: "Ship",
      camp_titles: [ "Launch" ],
      complete_onboarding: true,
      first_camp_reveal_status: "done"
    )
    @journey = @result.journey
    mark_onboarding_v3!(@journey)
    Onboarding::PlantBattles.call(
      user: @user,
      journey: @journey,
      battle_titles: [ "Battle one" ]
    )
    @user.daily_todos.where(completed_at: nil).find_each do |todo|
      todo.update!(completed_at: Time.current)
    end
    sign_in_as(@user)
  end

  test "GET Mountain marks first_tip_mountain so Today hides the mountain tip" do
    refute @user.first_tip_seen?("mountain")

    get life_journey_path(@journey)

    assert_response :success
    assert @user.reload.first_tip_seen?("mountain")
    assert_select "[data-first-tip-key-value=?]", "camp"

    get dashboard_path

    assert_response :success
    assert_select "[data-first-tip-key-value=?]", "mountain", count: 0
  end

  test "GET Mountain with open_base assigns no first tip and still marks mountain seen" do
    refute @user.first_tip_seen?("mountain")

    get life_journey_path(@journey, open_base: 1)

    assert_response :success
    assert @user.reload.first_tip_seen?("mountain")
    assert_select "[data-controller='first-tip']", count: 0
  end

  test "impersonated GET Mountain does not mark first_tip_mountain" do
    admin = users(:admin)
    sign_in_as admin
    post admin_impersonations_path, params: { user_id: @user.id }
    follow_redirect!

    get life_journey_path(@journey)

    assert_response :success
    refute @user.reload.first_tip_seen?("mountain")
  end

  private

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password12345" }
  end

  def mark_onboarding_v3!(journey)
    flags = (journey.setup_flags.presence || {}).stringify_keys.merge(
      Onboarding::Bootstrap::ONBOARDING_V3_FLAG => "true"
    )
    journey.update_columns(setup_flags: flags, updated_at: Time.current)
  end
end
