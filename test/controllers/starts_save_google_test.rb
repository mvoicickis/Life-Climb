# frozen_string_literal: true

require "test_helper"

class StartsSaveGoogleTest < ActionDispatch::IntegrationTest
  setup do
    OmniAuth.config.test_mode = true
    @previous_key = ENV["NEW_START_KEY"]
    ENV["NEW_START_KEY"] = "test-start-door"
    AppSetting.write("feature.new_start", "false")
  end

  teardown do
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:google_oauth2] = nil
    if @previous_key.nil?
      ENV.delete("NEW_START_KEY")
    else
      ENV["NEW_START_KEY"] = @previous_key
    end
    AppSetting.write("feature.new_start", "false")
  end

  test "web google save keeps the same climb and starts a new session" do
    guest = ready_guest!
    snapshot = climb_snapshot(guest)
    old_session_id = guest.sessions.order(:id).last.id
    email = "google-web-#{SecureRandom.hex(4)}@example.com"
    stub_google_auth(sub: "sub-web-#{SecureRandom.hex(4)}", email: email, name: "Web Climber")

    get "/auth/google_oauth2/callback"

    assert_redirected_to start_reminders_path
    guest.reload
    refute guest.guest?
    assert_equal email, guest.email_address
    assert_equal "Web Climber", guest.name
    assert_equal "google", guest.start_draft["saved"]
    assert_nil guest.onboarding_completed_at
    assert_climb_kept(guest, snapshot)
    refute Session.exists?(old_session_id)
    assert_equal 1, guest.sessions.count
    event = UserEvent.named("start_saved").find_by(user_id: guest.id)
    assert_equal "google", event.properties["method"]
    refute_includes event.properties.to_s, email
  end

  test "taken google account goes back to save and changes nothing" do
    owner = User.create!(email_address: "owner-#{SecureRandom.hex(4)}@example.com", password: "password12345")
    guest = ready_guest!
    stub_google_auth(sub: "sub-owner-#{SecureRandom.hex(4)}", email: owner.email_address, name: "Owner")

    get "/auth/google_oauth2/callback"

    assert_redirected_to start_save_path
    assert_equal I18n.t("start.save_taken"), flash[:alert]
    assert guest.reload.guest?
    assert_nil guest.email_address
    assert owner.reload.email_address.present?
  end

  test "google error for a guest returns to save" do
    guest = ready_guest!
    OmniAuth.config.mock_auth[:google_oauth2] = :invalid_credentials

    get "/auth/google_oauth2/callback"
    follow_redirect! if response.redirect? && response.location.to_s.include?("/auth/failure")

    assert_redirected_to start_save_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert guest.reload.guest?
  end

  test "google failure and native start for a guest return to save" do
    guest = ready_guest!

    get "/auth/failure"
    assert_redirected_to start_save_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]

    get "/auth/google_native/start"
    assert_redirected_to start_save_path
    assert guest.reload.guest?
  end

  test "native start for a visitor goes to sign in without an error" do
    get "/auth/google_native/start"

    assert_redirected_to new_session_path
    assert_nil flash[:alert]
  end

  test "impersonating a guest never converts the climb" do
    guest = ready_guest!
    admin = users(:admin)
    sign_in_as admin
    post admin_impersonations_path, params: { user_id: guest.id }
    follow_redirect!
    stub_google_auth(sub: "sub-imp-#{SecureRandom.hex(4)}", email: "imp-#{SecureRandom.hex(4)}@example.com", name: "Imp")

    get "/auth/google_oauth2/callback"

    assert_redirected_to start_save_path
    assert_equal I18n.t("auth.google_sign_in_failed"), flash[:alert]
    assert guest.reload.guest?
    assert_nil guest.email_address
  end

  test "a signed-out google visitor still makes a new account" do
    email = "google-new-#{SecureRandom.hex(4)}@example.com"
    stub_google_auth(sub: "sub-new-#{SecureRandom.hex(4)}", email: email, name: "Google New")

    get "/auth/google_oauth2/callback"

    assert_redirected_to v2_onboarding_path(step: "pick_animal")
    assert User.exists?(email_address: email)
  end

  private

  def ready_guest!
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    sign_in_as guest
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    post start_now_path
    post start_date_path, params: { choice: "year" }
    guest.reload
  end

  def climb_snapshot(user)
    {
      id: user.id,
      journeys: user.life_journeys.count,
      points: user.total_points,
      streak: user.climb_streak_days,
      due_on: user.strategy_goals.for_kind("goal").first.due_on
    }
  end

  def assert_climb_kept(user, snapshot)
    assert_equal snapshot[:id], user.id
    assert_equal 1, user.life_journeys.count
    assert_equal snapshot[:journeys], user.life_journeys.count
    assert user.strategy_goals.for_kind("day").first.completed?
    assert_equal 1, user.daily_todos.where.not(completed_at: nil).count
    assert_equal snapshot[:points], user.total_points
    assert_equal snapshot[:streak], user.climb_streak_days
    assert_equal snapshot[:due_on], user.strategy_goals.for_kind("goal").first.due_on
  end

  def stub_google_auth(sub:, email:, name: "Google User", email_verified: true)
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: sub,
      info: { email: email, name: name, email_verified: email_verified },
      extra: { raw_info: { sub: sub, email: email, name: name, email_verified: email_verified } }
    )
  end
end
