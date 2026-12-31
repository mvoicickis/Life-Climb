# frozen_string_literal: true

require "test_helper"

class StartsControllerTest < ActionDispatch::IntegrationTest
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

  test "door closed sends /start to the landing page" do
    get start_path

    assert_redirected_to root_path
  end

  test "door open with the switch shows the welcome screen" do
    AppSetting.write("feature.new_start", "true")

    get start_path

    assert_response :success
    assert_select "h1", text: /The mountain is yours to climb/
    assert_match "One small win a day takes you up.", response.body
    assert_match "Start my climb", response.body
    assert_match "Free. No account needed.", response.body
    assert_select "a[href=?]", new_session_path, text: "I already have an account"
    assert_match "Your goal", response.body
    assert_match "Run a 10K", response.body
    assert_select "img[src*='mountain_trail_night_v2']"
    assert_select "img[src*='avatars/fox']"
    assert_select "img[src*='camp_tent_']", count: 2
    assert_select ".lp-start-welcome__flag", count: 1
    assert_select ".lp-start-welcome__path"
  end

  test "right key sets a signed cookie and opens /start" do
    get start_path, params: { key: "test-start-door" }

    assert_redirected_to start_path
    cookie = response.headers["Set-Cookie"].to_s
    assert_match(/lp_new_start/, cookie)
    assert_match(/httponly/i, cookie)
    expires = cookie[/expires=([^;]+)/i, 1]
    assert expires.present?
    assert_operator Time.httpdate(expires), :>, 29.days.from_now
    assert_operator Time.httpdate(expires), :<, 31.days.from_now

    follow_redirect!
    assert_response :success
    assert_match "The mountain is yours to climb", response.body
  end

  test "the secret key never lands in the log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    assert_equal "[FILTERED]", filter.filter("key" => "test-start-door")["key"]
    assert_equal "Europe/Berlin", filter.filter("time_zone" => "Europe/Berlin")["time_zone"]
  end

  test "wrong key keeps the door closed" do
    get start_path, params: { key: "not-the-key" }

    assert_redirected_to root_path
    assert_no_match(/lp_new_start/, response.headers["Set-Cookie"].to_s)

    get start_path
    assert_redirected_to root_path
  end

  test "a space around the key does not close the door" do
    ENV["NEW_START_KEY"] = "test-start-door\n"

    get start_path, params: { key: " test-start-door " }

    assert_redirected_to start_path
  end

  test "blank ENV lets no key through" do
    ENV["NEW_START_KEY"] = ""

    get start_path, params: { key: "test-start-door" }

    assert_redirected_to root_path
    get start_path
    assert_redirected_to root_path
  end

  test "GET /start makes no user" do
    AppSetting.write("feature.new_start", "true")

    assert_no_difference "User.count" do
      get start_path
      get start_animal_path
      get start_goal_path
    end
  end

  test "animal screen shows four cards and tracks the view" do
    AppSetting.write("feature.new_start", "true")

    assert_difference -> { UserEvent.named("start_animal_viewed").count }, 1 do
      get start_animal_path
    end

    assert_response :success
    assert_match "Pick who climbs with you", response.body
    assert_select "img[src*='mountain_trail_night_v2']"
    assert_select "button[name=avatar_key]", count: 4
    assert_select "button[name=avatar_key][value=bird]"
    assert_select "button[name=avatar_key][value=bear]"
    assert_select "button[name=avatar_key][value=fox]"
    assert_select "button[name=avatar_key][value=wolf]"
    assert_select "input[name=time_zone]", count: 1
    assert_select "input[name=company]", count: 1
    assert_select "form[data-controller~='start-animal']"
  end

  test "animal cards work again when the internet drops" do
    source = Rails.root.join("app/javascript/controllers/start_animal_controller.js").read

    assert_includes source, "turbo:submit-end"
    assert_includes source, "turbo:fetch-request-error"
    assert_includes source, "card.disabled = false"
  end

  test "bots do not count as animal views" do
    AppSetting.write("feature.new_start", "true")

    assert_no_difference -> { UserEvent.named("start_animal_viewed").count } do
      get start_animal_path, headers: { "HTTP_USER_AGENT" => "Googlebot/2.1" }
    end
  end

  test "one POST makes one guest with animal, time zone and session" do
    AppSetting.write("feature.new_start", "true")

    assert_difference "User.where(guest: true).count", 1 do
      assert_difference -> { UserEvent.named("start_animal_picked").count }, 1 do
        post start_animal_path, params: { avatar_key: "fox", time_zone: "Europe/Berlin" }
      end
    end

    guest = User.where(guest: true).order(:id).last
    assert_equal "fox", guest.avatar_key
    assert_equal "fox", guest.character
    assert guest.companion_pick_done?
    assert_equal "Europe/Berlin", guest.notification_preference.time_zone
    assert cookies[:session_id]
    assert_redirected_to start_goal_path

    follow_redirect!
    assert_response :success
    assert_match "What is your big goal?", response.body
    assert_select "img[src*='avatars/fox']"
  end

  test "second POST keeps the same guest and only changes the animal" do
    AppSetting.write("feature.new_start", "true")

    post start_animal_path, params: { avatar_key: "fox", time_zone: "Europe/Berlin" }
    guest = User.where(guest: true).order(:id).last

    assert_no_difference "User.where(guest: true).count" do
      post start_animal_path, params: { avatar_key: "wolf", time_zone: "Europe/Berlin" }
    end

    guest.reload
    assert_equal "wolf", guest.avatar_key
    assert_equal "raven", guest.character
    assert_redirected_to start_goal_path
  end

  test "hidden robot field makes no guest" do
    AppSetting.write("feature.new_start", "true")

    assert_no_difference "User.count" do
      post start_animal_path, params: { avatar_key: "fox", time_zone: "Europe/Berlin", company: "https://spam.example" }
    end

    assert_nil cookies[:session_id]
  end

  test "wrong animal shows the pick screen again" do
    AppSetting.write("feature.new_start", "true")

    assert_no_difference "User.count" do
      post start_animal_path, params: { avatar_key: "dragon", time_zone: "Europe/Berlin" }
    end

    assert_response :unprocessable_entity
    assert_match "Pick who climbs with you", response.body
  end

  test "guest at dashboard, root and v2 onboarding goes to start" do
    guest = User.create_guest!
    sign_in_as guest

    get dashboard_path
    assert_redirected_to start_path

    get root_path
    assert_redirected_to start_path

    get v2_onboarding_path
    assert_redirected_to start_path
  end

  test "guest who already picked an animal resumes on the goal step" do
    guest = User.create_guest!(avatar_key: "bear", character: "bear")
    guest.mark_companion_pick_done!
    sign_in_as guest

    get dashboard_path
    assert_redirected_to start_goal_path

    get start_path
    assert_redirected_to start_goal_path
  end

  test "unfinished email person still goes to v2 onboarding" do
    user = User.create!(
      name: "New Player",
      email_address: "new-start-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345",
      planning_version: 2,
      onboarding_completed_at: nil
    )
    sign_in_as user

    get start_path
    assert_redirected_to v2_onboarding_path

    get root_path
    assert_redirected_to v2_onboarding_path
  end

  test "finished person opening /start goes to Today" do
    sign_in_as users(:one)

    get start_path
    assert_redirected_to dashboard_path
  end

  test "robots.txt disallows /start" do
    get "/robots.txt"

    assert_response :success
    assert_match(%r{Disallow:\s*/start}, response.body)
  end

  test "admin ops page can turn the new start switch on" do
    sign_in_as users(:admin)

    get admin_ops_path
    assert_response :success
    assert_select "input[name=feature_new_start]"

    patch admin_ops_path, params: {
      maintenance_mode: "0",
      announcement_banner: "",
      feature_feedback_inbox: "0",
      feature_export_stats: "0",
      feature_new_start: "1"
    }

    assert_redirected_to admin_ops_path
    assert AppSetting.truthy?("feature.new_start")
  end
end
