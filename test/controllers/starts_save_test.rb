# frozen_string_literal: true

require "test_helper"

class StartsSaveTest < ActionDispatch::IntegrationTest
  setup do
    @previous_key = ENV["NEW_START_KEY"]
    ENV["NEW_START_KEY"] = "test-start-door"
    AppSetting.write("feature.new_start", "false")
  end

  teardown do
    if @previous_key.nil?
      ENV.delete("NEW_START_KEY")
    else
      ENV["NEW_START_KEY"] = @previous_key
    end
    AppSetting.write("feature.new_start", "false")
  end

  test "save page shows the mountain scene and the save sheet" do
    guest = ready_guest!
    goal = guest.strategy_goals.for_kind("goal").first

    get start_save_path

    assert_response :success
    assert_select "h1", text: "Your mountain is ready. Save it."
    assert_match "Then your wins are never lost. Free and private.", response.body
    assert_select "a.lp-start-frame__back[href=?]", start_date_path
    assert_select "a[href=?]", start_save_email_path, text: "Continue with email"
    assert_select "form[action=?]", start_save_later_path
    assert_select "a[href=?]", privacy_path
    assert_select "a[href=?]", terms_path
    assert_select ".lp-start-save__scene"
    assert_select "img[src*='avatars/fox']"
    assert_select "img[src*='camp_tent_green']"
    assert_select ".lp-start-frame__camp", text: "First camp"
    assert_select ".lp-start-frame__sign b", text: "Run a 10K"
    assert_match NewStart.day_name(goal.due_on), response.body
    assert_select ".lp-start-welcome__flag", count: 0
    assert_select ".lp-start-frame__animal", count: 0
    assert_select ".lp-start-frame__bubble", count: 0
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    assert_includes css, ".lp-start-save__scene"
    assert_includes css, "aspect-ratio: 390 / 661"
    refute_includes css[/\.lp-start-save__scene \{[\s\S]*?\}/], "height: 100%"
    assert_equal 1, UserEvent.named("start_save_viewed").where(user_id: guest.id).count
  end

  test "no date line when the climber picked no date" do
    ready_guest!(choice: "none")

    get start_save_path

    assert_response :success
    assert_select ".lp-start-save__date", count: 0
  end

  test "google button follows the sign-in rules" do
    ready_guest!

    with_google_oauth_configured do
      get start_save_path
      assert_select "form[action=?][data-turbo=?]", "/auth/google_oauth2", "false"
      assert_select ".lp-auth-google-btn", count: 1
    end

    with_google_oauth_configured do
      get start_save_path, headers: { "HTTP_USER_AGENT" => "Mozilla/5.0 [FBAN/MessengerForiOS]" }
      assert_select ".lp-auth-google-hint", text: I18n.t("auth.google_open_in_browser")
      assert_select "form[action=?]", "/auth/google_oauth2", count: 0
    end

    with_google_oauth_configured do
      get start_save_path, headers: { "HTTP_USER_AGENT" => "Hotwire Native Android" }
      assert_select "a.lp-auth-google-btn[href=?]", "/auth/google_native/start"
      nonce = css_select("meta[name=google-native-nonce]").first["content"]
      assert nonce.present?
    end
  end

  test "email window asks for email and a new password" do
    ready_guest!

    get start_save_email_path

    assert_response :success
    assert_select "h1", text: "Save with email"
    assert_select "a[href=?]", start_save_path
    assert_select "input[type=email][name=email][autocomplete=username], input[type=email][name=email][autocomplete=email]"
    assert_select "input[type=password][name=password][autocomplete=new-password]"
    assert_select "[data-password-visibility-target=text]", text: "Show"
    assert_match "8 letters or numbers", response.body
    assert_select "button[type=submit]", text: "Save my climb"
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    field = css[/\.lp-start-save-email__field input \{[\s\S]*?\}/]
    assert field
    assert_match(/font-size:\s*(16px|1rem|var\(--lp-type-1[6-9]\))/, field)
  end

  test "email save keeps the climb and starts a new session" do
    guest = ready_guest!
    snapshot = climb_snapshot(guest)
    old_session_id = guest.sessions.order(:id).last.id
    email = "save-ui-#{SecureRandom.hex(4)}@example.com"

    post start_save_email_path, params: { email: email, password: "password12345" }

    assert_redirected_to start_reminders_path
    guest.reload
    refute guest.guest?
    assert_equal email, guest.email_address
    assert_equal "email", guest.start_draft["saved"]
    assert_nil guest.onboarding_completed_at
    assert_climb_kept(guest, snapshot)
    refute Session.exists?(old_session_id)
    assert_equal 1, guest.sessions.count
    assert_equal 1, UserEvent.named("start_saved").where(user_id: guest.id).count
    event = UserEvent.named("start_saved").find_by(user_id: guest.id)
    assert_equal "email", event.properties["method"]
    refute_includes event.properties.to_s, email

    get dashboard_path
    assert_redirected_to start_reminders_path
    get v2_onboarding_path
    assert_redirected_to start_reminders_path
    get start_save_path
    assert_redirected_to start_reminders_path
    get start_save_email_path
    assert_redirected_to start_reminders_path
  end

  test "email errors stay in the window and keep the typed email" do
    ready_guest!

    post start_save_email_path, params: { email: "bad", password: "password12345" }
    assert_response :unprocessable_entity
    assert_match "Check your email.", response.body
    assert_select "input[name=email][value=bad]"

    post start_save_email_path, params: { email: "ok-#{SecureRandom.hex(4)}@example.com", password: "short" }
    assert_response :unprocessable_entity
    assert_match "Use 8 letters or numbers, or more.", response.body

    other = User.create!(email_address: "held-#{SecureRandom.hex(4)}@example.com", password: "password12345")
    post start_save_email_path, params: { email: other.email_address, password: "password12345" }
    assert_response :unprocessable_entity
    assert_match "This email has a climb already.", response.body
  end

  test "a failed email save shows not saved" do
    guest = ready_guest!
    original = NewStart::SaveClimb.method(:call)
    begin
      NewStart::SaveClimb.define_singleton_method(:call) { |**| raise "boom" }
      post start_save_email_path, params: { email: "fail-#{SecureRandom.hex(4)}@example.com", password: "password12345" }
    ensure
      NewStart::SaveClimb.define_singleton_method(:call, original)
    end

    assert_response :unprocessable_entity
    assert_match "Not saved. Tap to try again.", response.body
    assert guest.reload.guest?
  end

  test "a saved climber who sends the window again changes nothing" do
    guest = ready_guest!
    email = "stays-#{SecureRandom.hex(4)}@example.com"
    post start_save_email_path, params: { email: email, password: "password12345" }

    post start_save_email_path, params: { email: "new-#{SecureRandom.hex(4)}@example.com", password: "another12345" }

    assert_redirected_to start_reminders_path
    assert_equal email, guest.reload.email_address
    assert guest.authenticate("password12345")
    assert_equal 1, UserEvent.named("start_saved").where(user_id: guest.id).count
  end

  test "signing out and in again comes back to the new start" do
    ready_guest!
    email = "again-#{SecureRandom.hex(4)}@example.com"
    post start_save_email_path, params: { email: email, password: "password12345" }
    delete session_path

    post session_path, params: { email_address: email, password: "password12345" }

    assert_redirected_to start_reminders_path
  end

  test "saving after later works" do
    guest = ready_guest!
    post start_save_later_path

    get start_save_path
    assert_response :success
    post start_save_email_path, params: { email: "after-later-#{SecureRandom.hex(4)}@example.com", password: "password12345" }

    assert_redirected_to start_reminders_path
    refute guest.reload.guest?
    assert_equal 1, guest.life_journeys.count
  end

  test "later remembers save_later and opens reminders" do
    guest = ready_guest!

    post start_save_later_path

    assert_redirected_to start_reminders_path
    guest.reload
    assert guest.guest?
    assert_equal true, guest.start_draft["save_later"]
    assert_nil guest.start_draft["later"]
    assert_equal 1, UserEvent.named("start_save_later").where(user_id: guest.id).count

    get start_reminders_path
    assert_response :success
    assert_match "Your climb is on this phone.", response.body
    assert_select "a[href=?]", start_save_path, text: "Save my climb"
  end

  test "reminders after save say the wins are safe" do
    guest = ready_guest!
    post start_save_email_path, params: { email: "safe-#{SecureRandom.hex(4)}@example.com", password: "password12345" }

    get start_reminders_path

    assert_response :success
    assert_match "Saved! Your wins are safe.", response.body
    assert_select ".lp-start-frame"
    refute guest.reload.guest?
  end

  test "a saved climber picking an animal again keeps the same row" do
    guest = ready_guest!
    post start_save_email_path, params: { email: "animal-#{SecureRandom.hex(4)}@example.com", password: "password12345" }
    guest.reload

    assert_no_difference "User.count" do
      post start_animal_path, params: { avatar_key: "wolf" }
    end

    guest.reload
    assert_redirected_to start_reminders_path
    refute guest.guest?
    assert_equal 1, guest.life_journeys.count
  end

  test "a saved climber who has not won yet keeps the same row when picking again" do
    guest = guest_with_animal!
    saved_id = guest.id
    guest.update!(
      guest: false,
      email_address: "saved-pick-#{SecureRandom.hex(4)}@example.com",
      start_draft: { "saved" => "email" }
    )

    assert_no_difference "User.count" do
      post start_animal_path, params: { avatar_key: "wolf" }
    end

    guest.reload
    assert_equal saved_id, guest.id
    assert_equal "wolf", guest.avatar_key
    refute guest.guest?
  end

  test "save stays closed before a date" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    post start_now_path

    get start_save_path
    assert_redirected_to start_date_path
    get start_save_email_path
    assert_redirected_to start_date_path
    get start_reminders_path
    assert_redirected_to start_won_path
    assert guest.reload.guest?
  end

  private

  def guest_with_animal!(key = "fox")
    guest = User.create_guest!(avatar_key: key, character: StartsController::ANIMAL_CHARACTERS.fetch(key))
    guest.mark_companion_pick_done!
    sign_in_as guest
    guest
  end

  def ready_guest!(choice: "year")
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    post start_now_path
    post start_date_path, params: { choice: choice }
    guest.reload
  end

  def climb_snapshot(user)
    {
      id: user.id,
      journeys: user.life_journeys.count,
      battle_won: user.strategy_goals.for_kind("day").first.completed?,
      todos: user.daily_todos.count,
      todo_done: user.daily_todos.first.completed?,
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
    assert_equal snapshot[:battle_won], user.strategy_goals.for_kind("day").first.completed?
    assert_equal 1, user.daily_todos.count
    assert_equal snapshot[:todos], user.daily_todos.count
    assert user.daily_todos.first.completed?
    assert_equal snapshot[:points], user.total_points
    assert_equal snapshot[:streak], user.climb_streak_days
    assert_equal snapshot[:due_on], user.strategy_goals.for_kind("goal").first.due_on
  end

  def with_google_oauth_configured
    previous_id = ENV["GOOGLE_CLIENT_ID"]
    previous_secret = ENV["GOOGLE_CLIENT_SECRET"]
    ENV["GOOGLE_CLIENT_ID"] = "test-client-id"
    ENV["GOOGLE_CLIENT_SECRET"] = "test-client-secret"
    yield
  ensure
    previous_id.nil? ? ENV.delete("GOOGLE_CLIENT_ID") : ENV["GOOGLE_CLIENT_ID"] = previous_id
    previous_secret.nil? ? ENV.delete("GOOGLE_CLIENT_SECRET") : ENV["GOOGLE_CLIENT_SECRET"] = previous_secret
  end
end
