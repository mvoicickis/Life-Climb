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
    assert_equal "[FILTERED]", filter.filter("goal" => "Get fit")["goal"]
    assert_equal "[FILTERED]", filter.filter("win" => "Do 10 squats")["win"]
    assert_equal "goal-window", filter.filter("window" => "goal-window")["window"]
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
      get start_clear_path
      get start_win_path
      get start_now_path
      get start_later_path
      get start_won_path
      get start_day_path
      get start_date_path
      get start_save_path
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
    assert_select "button[name=avatar_key][aria-pressed=true]", count: 0
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "animal cards work again when the internet drops" do
    source = Rails.root.join("app/javascript/controllers/start_animal_controller.js").read

    assert_includes source, "turbo:submit-end"
    assert_includes source, "turbo:fetch-request-error"
    assert_includes source, "pageshow"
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
    assert_match "Write your goal", response.body
    assert_match "Think big!", response.body
    assert_select "img[src*='mountain_trail_night_v2']"
    assert_select "img[src*='avatars/cut/fox']"
    assert_select "input[name=goal][required]", count: 0
    assert_select "input[name=goal][placeholder=?]", "Write your goal"
    assert_select "button.lp-start-goal__next[disabled]"
    assert_select "button[type=button][data-words=?]", "Get fit"
    assert_select "button[type=button][data-words=?]", "Save money"
    assert_select "button[type=button][data-words=?]", "Learn a language"
    assert_select "button[data-words=?] span[aria-hidden=true]", "Get fit", text: "💪"
    assert_select "button[data-words=?] span[aria-hidden=true]", "Save money", text: "💰"
    assert_select "button[data-words=?] span[aria-hidden=true]", "Learn a language", text: "💬"
    assert_select ".lp-start-frame.is-arrive"
    assert_select ".lp-start-frame__sign b", text: "?"
    assert_select ".lp-start-goal__sr", text: "Step 1 of 3"
    assert_select ".lp-start-frame__bars i.is-on", count: 1
    assert_select "button[type=button][data-words=?]", "Run a 10K", count: 0
    assert_select "button[type=button][data-words=?]", "Read 12 books", count: 0
    assert_select "button[type=button][data-words=?]", "Lose 5 kg", count: 0
    assert_select "button[type=button][data-words=?]", "Learn piano", count: 0
    assert_select "button[type=button][data-words=?]", "Learn English", count: 0
    assert_select "button[type=button][data-words=?]", "Save for a trip", count: 0
    assert_no_match "The top of your mountain.", response.body
    assert_no_match "Or start with one of these", response.body
  end

  test "picked animal stays marked after a bad pick" do
    guest_with_animal!("fox")

    post start_animal_path, params: { avatar_key: "dragon", time_zone: "Europe/Berlin" }

    assert_response :unprocessable_entity
    assert_select "button[name=avatar_key][value=fox][aria-pressed=true]"
    assert_select ".lp-start-animal__check", count: 1
  end

  test "changing the animal after a planted battle keeps the same guest and mountain" do
    guest = plant_first_battle!
    draft = guest.reload.start_draft
    journeys = guest.life_journeys.count
    goals = guest.strategy_goals.count
    todos = guest.daily_todos.count
    battle_title = guest.strategy_goals.for_kind("day").first.title

    post start_animal_path, params: { avatar_key: "wolf", time_zone: "Europe/Berlin" }

    assert_redirected_to start_goal_path
    guest.reload
    assert_equal "wolf", guest.avatar_key
    assert_equal "raven", guest.character
    assert_equal draft, guest.start_draft
    assert_equal 1, guest.life_journeys.count
    assert_equal 1, guest.strategy_goals.for_kind("day").count
    assert_equal journeys, guest.life_journeys.count
    assert_equal goals, guest.strategy_goals.count
    assert_equal todos, guest.daily_todos.count
    assert_equal battle_title, guest.strategy_goals.for_kind("day").first.title
    assert_equal 1, User.where(guest: true, id: guest.id).count

    get start_goal_path
    assert_select "img[src*='avatars/cut/wolf']"
  end

  test "animal mark uses a green border and a check on the top left" do
    css = Rails.root.join("app/assets/stylesheets/start.css").read

    assert_includes css, ".lp-start-animal__card.is-picked"
    assert_includes css, "border-color: var(--lp-green)"
    assert_includes css, ".lp-start-animal__check"
    picked = css[/\.lp-start-animal__check \{[\s\S]*?\}/]
    assert picked.present?
    assert_includes picked, "left:"
    assert_no_match(/right:/, picked)
    assert_includes picked, "var(--lp-start-cta)"
    assert_includes picked, "var(--lp-surface)"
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

  test "a later animal is start_animal_changed, the same animal is silent" do
    AppSetting.write("feature.new_start", "true")

    post start_animal_path, params: { avatar_key: "fox", time_zone: "Europe/Berlin" }
    guest = User.where(guest: true).order(:id).last

    assert_difference -> { UserEvent.named("start_animal_changed").count }, 1 do
      assert_no_difference -> { UserEvent.named("start_animal_picked").count } do
        post start_animal_path, params: { avatar_key: "wolf", time_zone: "Europe/Berlin" }
      end
    end

    assert_no_difference [
      -> { UserEvent.named("start_animal_changed").count },
      -> { UserEvent.named("start_animal_picked").count }
    ] do
      post start_animal_path, params: { avatar_key: "wolf", time_zone: "Europe/Berlin" }
    end

    guest.reload
    assert_equal "wolf", guest.avatar_key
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

    assert_no_difference -> { UserEvent.named("start_animal_viewed").count } do
      get start_animal_path
    end
    assert_response :success
    assert_select "button[name=avatar_key][value=bear][aria-pressed=true]"
    assert_select "button[name=avatar_key][value=fox][aria-pressed=false]"
    assert_select "button[name=avatar_key][aria-pressed=true]", count: 1
    assert_select ".lp-start-animal__card.is-picked", count: 1
    assert_select ".lp-start-animal__check", count: 1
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

  test "empty goal stays on 1.3 with our own message" do
    guest = guest_with_animal!

    post start_goal_path, params: { goal: "   " }

    assert_response :unprocessable_entity
    assert_match "Type your goal.", response.body
    assert_match "What is your big goal?", response.body
    assert_equal({}, guest.reload.start_draft)
    assert_nil session[:goal]

    post start_goal_path, params: { goal: "Get fit" }
    post start_goal_path, params: { goal: "" }
    assert_response :unprocessable_entity
    assert_equal "Get fit", guest.reload.start_draft["goal"]
  end

  test "clear goal skips 1.4 and saves the trimmed words" do
    guest = guest_with_animal!

    post start_goal_path, params: { goal: "  Run a 10K  " }

    assert_redirected_to start_win_path
    guest.reload
    assert_equal "Run a 10K", guest.start_draft["goal"]

    long = "1" + ("a" * 80)
    post start_goal_path, params: { goal: long }
    assert_redirected_to start_win_path
    clipped = "1" + ("a" * 49)
    assert_equal clipped, guest.reload.start_draft["goal"]
    assert_equal true, guest.start_draft["goal_ready"]
    assert_nil session[:goal]

    follow_redirect!
    assert_response :success
    assert_match "Your first small win", response.body
    assert_match "Pick an easy one.", response.body
    assert_match "Easy is good!", response.body
    assert_match "Or write your own", response.body
    assert_match "Start now", response.body
    assert_select "img[src*='avatars/cut/fox']"
    assert_select ".lp-start-frame__sign b", text: clipped
    assert_select ".lp-start-frame__sign.is-long"
    assert_select ".lp-start-goal__sr", text: "Step 3 of 3"
    assert_select ".lp-start-frame__bars i.is-on", count: 3
    assert_select "input[name=win][maxlength=?]", NewStart::WORDS_MAX.to_s
    assert_select "input[name=win][placeholder=?]", "Or write your own"
    assert_select "button.lp-start-goal__next[disabled]"
    assert_select "button[data-words=?]", "Write why you want it"
    assert_select "a.lp-start-frame__back[href=?]", start_goal_path
    assert_no_match(/🏃/, guest.reload.start_draft["goal"].to_s)
  end

  test "starter idea skips 1.4 even with no digit" do
    guest_with_animal!

    post start_goal_path, params: { goal: "learn english" }

    assert_redirected_to start_win_path
  end

  test "Learn a language goes to 1.4 and Learn Spanish skips it" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Learn a language" }
    assert_redirected_to start_clear_path

    post start_goal_path, params: { goal: "Learn Spanish" }
    assert_redirected_to start_win_path
  end

  test "the three new 1.3 ideas all go on to 1.4" do
    guest_with_animal!

    [ "Get fit", "Save money", "Learn a language" ].each do |idea|
      post start_goal_path, params: { goal: idea }
      assert_redirected_to start_clear_path, idea
    end
  end

  test "a goal over 12 letters gets the short bubble, so no word stands alone" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Save money" }
    follow_redirect!
    assert_select ".lp-start-frame__bubble", text: /Save money is/

    post start_goal_path, params: { goal: "Learn a language" }
    follow_redirect!
    assert_select ".lp-start-frame__bubble", text: /That is/
    assert_select ".lp-start-frame__bubble", text: /Learn a language/, count: 0
  end

  test "all six old starter ideas still skip 1.4" do
    guest_with_animal!

    [
      "Run a 10K",
      "Read 12 books",
      "Learn English",
      "Save for a trip",
      "Lose 5 kg",
      "Learn piano"
    ].each do |idea|
      post start_goal_path, params: { goal: idea }
      assert_redirected_to start_win_path, idea
    end
  end

  test "same goal words again skip 1.4 when the goal is already ready" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }
    post start_clear_path, params: { keep: "1" }
    assert_equal true, guest.reload.start_draft["goal_ready"]

    post start_goal_path, params: { goal: "Get fit" }

    assert_redirected_to start_win_path
    guest.reload
    assert_equal "Get fit", guest.start_draft["goal"]
    assert_equal true, guest.start_draft["goal_ready"]
  end

  test "changed words ask again after the goal was ready" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }
    post start_clear_path, params: { keep: "1" }

    post start_goal_path, params: { goal: "Be happy" }

    assert_redirected_to start_clear_path
    guest.reload
    assert_equal "Be happy", guest.start_draft["goal"]
    assert_equal false, guest.start_draft["goal_ready"]
  end

  test "each animal shows its own cut-out on the goal screen" do
    %w[bird bear fox wolf].each do |key|
      guest = User.create_guest!(avatar_key: key, character: StartsController::ANIMAL_CHARACTERS.fetch(key))
      guest.mark_companion_pick_done!
      sign_in_as guest

      get start_goal_path

      assert_response :success
      assert_select "img[src*='avatars/cut/#{key}']"
      assert_select ".lp-start-frame--#{key}"
    end
  end

  test "bird and wolf are mirrored and fox and bear are not" do
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    assert_includes css, ".lp-start-frame--flip .lp-start-frame__animal img"
    assert_includes css, "scaleX(-1)"

    %w[bird wolf].each do |key|
      guest = User.create_guest!(avatar_key: key, character: StartsController::ANIMAL_CHARACTERS.fetch(key))
      guest.mark_companion_pick_done!
      sign_in_as guest

      get start_goal_path

      assert_response :success
      assert_select ".lp-start-frame--flip"
    end

    %w[fox bear].each do |key|
      guest = User.create_guest!(avatar_key: key, character: StartsController::ANIMAL_CHARACTERS.fetch(key))
      guest.mark_companion_pick_done!
      sign_in_as guest

      get start_goal_path

      assert_response :success
      assert_select ".lp-start-frame--flip", count: 0
    end
  end

  test "unclear goal shows 1.4" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Get fit" }

    assert_redirected_to start_clear_path
    follow_redirect!
    assert_response :success
    assert_match "Get fit is", response.body
    assert_match "a good start!", response.body
    assert_match "What do you want most?", response.body
    assert_select "input[name=goal][placeholder=?]", "Write it here"
    assert_select "input[name=goal][value=?]", "Run a 10K", count: 0
    assert_select "input[name=goal][value=?]", "Get fit", count: 0
    assert_select "input[name=goal]" do |fields|
      assert fields.first["value"].to_s.strip.blank?
    end
    assert_select "button[data-words=?]", "Lose 5 kg"
    assert_select "button[data-words=?]", "Exercise 100 times"
    assert_select "button[data-words=?]", "Run a 10K"
    assert_select "button[data-words=?] span[aria-hidden=true]", "Run a 10K", text: "🏃"
    assert_select "button[data-words=?]", "Do 20 push-ups", count: 0
    assert_select "button.lp-start-goal__chip.is-picked", count: 0
    assert_select "button.lp-start-goal__next[disabled]"
    assert_match "Keep “Get fit”", response.body
    assert_select ".lp-start-frame__sign b", text: "Get fit"
    assert_select ".lp-start-goal__sr", text: "Step 2 of 3"
    assert_select ".lp-start-frame__bars i.is-on", count: 2
    assert_select "img[src*='avatars/cut/fox']"
    assert_select ".lp-start-frame.is-arrive", count: 0
  end

  test "other unclear goals show their words and the keep button, not the fit choices" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Get clean" }
    follow_redirect!

    assert_response :success
    assert_select "input[name=goal][placeholder=?]", "Write it here"
    assert_select "input[name=goal][value=?]", "Get clean", count: 0
    assert_select "input[name=goal]" do |fields|
      assert fields.first["value"].to_s.strip.blank?
    end
    assert_select "button[data-words=?]", "Do 20 push-ups", count: 0
    assert_select "button[data-words=?]", "Lose 5 kg", count: 0
    assert_select ".lp-start-goal__chip", count: 0
    assert_select "button.lp-start-goal__next[disabled]"
    assert_select ".lp-start-frame__sign b", text: "Get clean"
    assert_match "Keep “Get clean”", response.body
    assert_match "How will you know you made it?", response.body
  end

  test "each 1.4 group shows its question and ideas" do
    guest_with_animal!

    {
      "Save my marriage" => [ "What will you do together?", "Go on 12 dates", "Call Mom 20 times", "Meet friends 12 times" ],
      "Get out of debt" => [ "How much do you want to pay off?", "Pay off 500", "Pay off 1,000", "Pay off 5,000" ],
      "Save money" => [ "How much?", "Save 500", "Save 1,000", "Save 5,000" ],
      "Learn a language" => [ "Which one?", "Learn English", "Learn Spanish", "Learn German" ],
      "Get fit" => [ "What do you want most?", "Lose 5 kg", "Exercise 100 times", "Run a 10K" ],
      "Find a husband" => [ "What will you do to meet someone?", "Go on 12 first dates", "Meet 20 new people", "Join 3 new groups" ],
      "Write a book" => [ "How many pages?", "Write a book of 50 pages", "Write a book of 100 pages", "Write a book of 200 pages" ],
      "Make more money" => [ "How much more each month?", "Earn 200 more a month", "Earn 500 more a month", "Earn 1,000 more a month" ],
      "Be happy" => [ "What will help you?", "Go outside on 50 days", "Write down 100 good things", "Sleep 8 hours on 30 nights" ]
    }.each do |goal, expected|
      post start_goal_path, params: { goal: goal }
      follow_redirect!
      assert_response :success
      assert_match expected.first, response.body
      expected.drop(1).each { |idea| assert_select "button[data-words=?]", idea }
      assert_select "input[name=goal]" do |fields|
        assert fields.first["value"].to_s.strip.blank?
      end
      assert_match "Keep “#{goal}”", response.body
    end
  end

  test "Save my marriage is love on 1.4, not money" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Save my marriage" }
    follow_redirect!

    assert_match "What will you do together?", response.body
    assert_select "button[data-words=?]", "Go on 12 dates"
    assert_select "button[data-words=?]", "Save 500", count: 0
    assert_no_match "How much?", response.body
  end

  test "a long goal stays whole in the field and is cut in the bubble and Keep" do
    guest_with_animal!
    long = "B" + ("a" * 49)

    post start_goal_path, params: { goal: long }
    follow_redirect!

    assert_response :success
    assert_select "input[name=goal]" do |fields|
      assert fields.first["value"].to_s.strip.blank?
    end
    assert_select ".lp-start-frame__sign b", text: long
    assert_select ".lp-start-frame__sign.is-long"
    assert_match "That is", response.body
    assert_match "a good start!", response.body
    assert_no_match "#{NewStart.short_goal(long, limit: 18)} is", response.body
    assert_match "Keep “#{NewStart.short_goal(long, limit: 22)}”", response.body
    assert_no_match "Keep “#{long}”", response.body
  end

  test "new start fields stop at 50 letters" do
    guest_with_animal!

    get start_goal_path
    assert_select "input[name=goal][maxlength=?]", "50"
    assert_equal 200, TextLimits::TITLE_MAX

    fifty = "C" + ("d" * 49)
    post start_goal_path, params: { goal: fifty }
    follow_redirect!
    assert_select "input[name=goal][maxlength=?]", "50"

    post start_goal_path, params: { goal: "Get fit" }
    post start_clear_path, params: { keep: "1" }
    get start_win_path
    assert_select "input[name=win][maxlength=?]", "50"
  end

  test "empty 1.4 stays with our own message" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }

    post start_clear_path, params: { goal: "   " }

    assert_response :unprocessable_entity
    assert_match "Type your goal.", response.body
    assert_match "What do you want most?", response.body
    assert_select "input[name=goal][placeholder=?]", "Write it here"
    assert_select "button.lp-start-goal__next[disabled]"
    guest.reload
    assert_equal "Get fit", guest.start_draft["goal"]
    assert_equal false, guest.start_draft["goal_ready"]
  end

  test "the sign shows the saved goal and escapes HTML" do
    guest_with_animal!
    post start_goal_path, params: { goal: "<b>Hi</b>" }
    follow_redirect!

    assert_response :success
    assert_select ".lp-start-frame__sign b", text: "<b>Hi</b>"
    assert_includes response.body, "&lt;b&gt;Hi&lt;/b&gt;"
    assert_no_match(/<b>Hi<\/b>/, response.body)

    get start_goal_path
    assert_response :success
    assert_select ".lp-start-frame__sign b", text: "<b>Hi</b>"
    assert_select ".lp-start-frame.is-arrive", count: 0
    assert_select "input[name=goal][value=?]", "<b>Hi</b>"
  end

  test "keep my words marks the goal ready" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }

    post start_clear_path, params: { keep: "1" }

    assert_redirected_to start_win_path
    guest.reload
    assert_equal "Get fit", guest.start_draft["goal"]
    assert_equal true, guest.start_draft["goal_ready"]
  end

  test "a clearer goal replaces the old words" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }

    post start_clear_path, params: { goal: "Lose 5 kg" }

    assert_redirected_to start_win_path
    guest.reload
    assert_equal "Lose 5 kg", guest.start_draft["goal"]
    assert_equal true, guest.start_draft["goal_ready"]
  end

  test "short own answers become a whole goal" do
    guest = guest_with_animal!

    post start_goal_path, params: { goal: "Save money" }
    post start_clear_path, params: { goal: "800" }
    assert_redirected_to start_win_path
    assert_equal "Save 800", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Get out of debt" }
    post start_clear_path, params: { goal: "2000" }
    assert_equal "Pay off 2000", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Learn a language" }
    post start_clear_path, params: { goal: "italian" }
    assert_equal "Learn Italian", guest.reload.start_draft["goal"]
  end

  test "longer own answers stay as typed" do
    guest = guest_with_animal!

    post start_goal_path, params: { goal: "Save money" }
    post start_clear_path, params: { goal: "every payday" }
    assert_equal "every payday", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Learn a language" }
    post start_clear_path, params: { goal: "italian at work" }
    assert_equal "italian at work", guest.reload.start_draft["goal"]
  end

  test "Keep works in every group" do
    guest = guest_with_animal!

    [ "Save my marriage", "Get out of debt", "Save money", "Learn a language", "Get fit", "Be happy" ].each do |goal|
      post start_goal_path, params: { goal: goal }
      post start_clear_path, params: { keep: "1" }
      assert_redirected_to start_win_path, goal
      guest.reload
      assert_equal goal, guest.start_draft["goal"]
      assert_equal true, guest.start_draft["goal_ready"]
    end
  end

  test "Back from 1.4 and from win keeps the saved words on 1.3" do
    guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }

    get start_goal_path
    assert_response :success
    assert_select "input[name=goal][value=?]", "Get fit"
    assert_select ".lp-start-frame__sign b", text: "Get fit"
    assert_select ".lp-start-frame.is-arrive", count: 0
    assert_select "a.lp-start-frame__back[href=?][aria-label=?]", start_animal_path, "Back"

    get start_clear_path
    assert_select "a.lp-start-frame__back[href=?][aria-label=?]", start_goal_path, "Back"

    post start_clear_path, params: { keep: "1" }
    get start_win_path
    assert_select "a.lp-start-frame__back[href=?][aria-label=?]", start_goal_path, "Back"

    get start_goal_path
    assert_response :success
    assert_select "input[name=goal][value=?]", "Get fit"
  end

  test "changed words replace the old ones" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }

    post start_goal_path, params: { goal: "Learn piano" }

    assert_redirected_to start_win_path
    guest.reload
    assert_equal "Learn piano", guest.start_draft["goal"]
    assert_equal true, guest.start_draft["goal_ready"]
  end

  test "every resume step" do
    guest = User.create_guest!
    sign_in_as guest
    get dashboard_path
    assert_redirected_to start_path

    guest.update!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    get dashboard_path
    assert_redirected_to start_goal_path
    get start_path
    assert_redirected_to start_goal_path

    guest.update!(start_draft: { "goal" => "Get fit", "goal_ready" => false })
    get dashboard_path
    assert_redirected_to start_clear_path
    get start_win_path
    assert_redirected_to start_clear_path

    guest.update!(start_draft: { "goal" => "Get fit", "goal_ready" => true })
    get dashboard_path
    assert_redirected_to start_win_path
    get start_path
    assert_redirected_to start_win_path
    get start_clear_path
    assert_redirected_to start_win_path
    get start_now_path
    assert_redirected_to start_win_path
    get start_goal_path
    assert_response :success
    assert_select "input[name=goal][value=?]", "Get fit"

    guest.update!(start_draft: { "goal" => "Get fit", "goal_ready" => true, "win" => "Do 10 squats", "win_ready" => true })
    get dashboard_path
    assert_redirected_to start_win_path
    get start_now_path
    assert_redirected_to start_win_path

    NewStart::PlantFirstWin.call(user: guest, goal_words: "Get fit", win_words: "Do 10 squats")
    get dashboard_path
    assert_redirected_to start_now_path
    get start_path
    assert_redirected_to start_now_path
    get start_win_path
    assert_response :success
    get start_now_path
    assert_response :success
    assert_match "Your first win", response.body
    assert_match "Do 10 squats", response.body
    assert_select "a.lp-start-frame__back[href=?]", start_win_path
  end

  test "jumping ahead by address sends the guest to the right step" do
    guest_with_animal!

    get start_clear_path
    assert_redirected_to start_goal_path
    get start_win_path
    assert_redirected_to start_goal_path
    get start_now_path
    assert_redirected_to start_goal_path
    get start_later_path
    assert_redirected_to start_goal_path
    get start_won_path
    assert_redirected_to start_goal_path
    get start_day_path
    assert_redirected_to start_goal_path
    get start_date_path
    assert_redirected_to start_goal_path
    get start_save_path
    assert_redirected_to start_goal_path
    post start_win_path, params: { win: "Do 10 squats" }
    assert_redirected_to start_goal_path
    post start_now_path
    assert_redirected_to start_goal_path
    post start_later_path
    assert_redirected_to start_goal_path
  end

  test "blank time zone is saved from the goal form" do
    guest = guest_with_animal!
    assert_nil guest.notification_preference

    post start_goal_path, params: { goal: "Learn piano", time_zone: "Europe/Riga" }

    guest.reload
    assert_equal "Europe/Riga", guest.notification_preference.time_zone
    assert_equal 1, NotificationPreference.where(user_id: guest.id).count
  end

  test "saved zone stays and no second preference is made" do
    guest = guest_with_animal!
    guest.create_notification_preference!(time_zone: "Europe/Berlin")

    post start_goal_path, params: { goal: "Learn piano", time_zone: "America/New_York" }

    guest.reload
    assert_equal "Europe/Berlin", guest.notification_preference.time_zone
    assert_equal 1, NotificationPreference.where(user_id: guest.id).count
  end

  test "closed door stays closed" do
    get start_goal_path
    assert_redirected_to root_path

    get start_clear_path
    assert_redirected_to root_path

    get start_win_path
    assert_redirected_to root_path

    get start_now_path
    assert_redirected_to root_path

    get start_later_path
    assert_redirected_to root_path

    get start_won_path
    assert_redirected_to root_path

    get start_day_path
    assert_redirected_to root_path

    get start_date_path
    assert_redirected_to root_path

    get start_save_path
    assert_redirected_to root_path

    post start_goal_path, params: { goal: "Get fit" }
    assert_redirected_to root_path

    post start_win_path, params: { win: "Do 10 squats" }
    assert_redirected_to root_path

    post start_now_path
    assert_redirected_to root_path

    post start_later_path
    assert_redirected_to root_path

    post start_date_path, params: { choice: "year" }
    assert_redirected_to root_path
  end

  test "goal Next works again when the internet drops" do
    source = Rails.root.join("app/javascript/controllers/start_goal_controller.js").read

    assert_includes source, "turbo:submit-end"
    assert_includes source, "turbo:fetch-request-error"
    assert_includes source, "this.nextTarget.disabled"
    assert_includes source, "button.disabled = false"
  end

  test "a short screen hides the animal, bubble and ideas" do
    source = Rails.root.join("app/javascript/controllers/start_frame_controller.js").read
    css = Rails.root.join("app/assets/stylesheets/start.css").read

    assert_includes source, "visualViewport"
    assert_includes source, "is-short"
    assert_includes css, ".lp-start-frame.is-short .lp-start-frame__stage"
    assert_includes css, ".lp-start-frame.is-short .lp-start-goal__chips"
  end

  test "first save makes one mountain, one camp, one battle and one Today row" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }

    post start_win_path, params: { win: "  Put your shoes by the door  " }

    assert_redirected_to start_now_path
    guest.reload
    assert_equal 1, guest.life_journeys.count
    assert_equal 1, guest.strategy_goals.for_kind("goal").count
    assert_equal 1, guest.strategy_goals.for_kind("project").where(title: "First camp").count
    assert_equal 1, guest.strategy_goals.for_kind("day").count
    assert_equal 1, guest.daily_todos.count
    assert_equal "Run a 10K", guest.life_journeys.first.title
    assert_equal I18n.t("v2_onboarding.default_ideal", title: "Run a 10K"), guest.life_journeys.first.ideal_scene
    assert_equal "Run a 10K", guest.strategy_goals.for_kind("goal").first.title
    battle = guest.strategy_goals.for_kind("day").first
    assert_equal "Put your shoes by the door", battle.title
    assert_not battle.completed?
    todo = guest.daily_todos.first
    assert_equal "Put your shoes by the door", todo.title
    assert_not todo.completed?
    assert_equal "Put your shoes by the door", guest.start_draft["win"]
    assert_equal true, guest.start_draft["win_ready"]
    assert guest.needs_onboarding?
    assert_nil guest.onboarding_completed_at
    assert_equal 0, guest.completions.count

    follow_redirect!
    assert_response :success
    assert_match "Your first win", response.body
    assert_match "Put your shoes by the door", response.body
    assert_select "a.lp-start-frame__back[href=?]", start_win_path
  end

  test "the same win POST twice changes no count" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Learn piano" }
    post start_win_path, params: { win: "Pick one song to learn" }

    assert_no_difference [
      -> { guest.life_journeys.count },
      -> { guest.strategy_goals.count },
      -> { guest.daily_todos.count }
    ] do
      post start_win_path, params: { win: "Pick one song to learn" }
    end

    assert_redirected_to start_now_path
    guest.reload
    assert_equal 1, guest.life_journeys.count
    assert_equal 1, guest.strategy_goals.for_kind("day").count
    assert_equal 1, guest.daily_todos.count
  end

  test "Back, a new goal and a new win keep the same counts and rename every row" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }

    get start_goal_path
    assert_select "input[name=goal][value=?]", "Run a 10K"

    post start_goal_path, params: { goal: "Learn piano" }
    guest.reload
    assert_equal "Learn piano", guest.start_draft["goal"]
    assert_equal false, guest.start_draft["win_ready"]
    assert_equal "", guest.start_draft["win"].to_s

    get start_win_path
    assert_response :success
    assert_select "input[name=win]" do |fields|
      assert fields.first["value"].to_s.strip.blank?
    end
    assert_select ".lp-start-frame__sign b", text: "Learn piano"
    assert_select "button[data-words=?]", "Pick one song to learn"

    post start_win_path, params: { win: "Listen for one minute" }

    guest.reload
    assert_equal 1, guest.life_journeys.count
    assert_equal 1, guest.strategy_goals.for_kind("goal").count
    assert_equal 1, guest.strategy_goals.for_kind("project").where(title: "First camp").count
    assert_equal 1, guest.strategy_goals.for_kind("day").count
    assert_equal 1, guest.daily_todos.count
    assert_equal "Learn piano", guest.life_journeys.first.title
    assert_equal I18n.t("v2_onboarding.default_ideal", title: "Learn piano"), guest.life_journeys.first.ideal_scene
    assert_equal "Learn piano", guest.strategy_goals.for_kind("goal").first.title
    assert_equal "Listen for one minute", guest.strategy_goals.for_kind("day").first.title
    assert_equal "Listen for one minute", guest.daily_todos.first.title
  end

  test "own win words stay after a new goal" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Walk the dog" }

    post start_goal_path, params: { goal: "Learn piano" }
    guest.reload
    assert_equal "Walk the dog", guest.start_draft["win"]
    assert_equal false, guest.start_draft["win_ready"]

    get start_win_path
    assert_select "input[name=win][value=?]", "Walk the dog"
  end

  test "the same goal again changes nothing" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Learn piano" }
    post start_win_path, params: { win: "Pick one song to learn" }
    draft = guest.reload.start_draft

    post start_goal_path, params: { goal: "Learn piano" }

    assert_redirected_to start_now_path
    assert_equal draft, guest.reload.start_draft
  end

  test "a won battle keeps its words" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    post start_now_path

    battle = guest.strategy_goals.for_kind("day").first
    todo = guest.daily_todos.first
    draft = guest.reload.start_draft

    post start_goal_path, params: { goal: "Learn piano" }
    assert_redirected_to start_won_path
    post start_win_path, params: { win: "Listen for one minute" }
    assert_redirected_to start_won_path

    guest.reload
    assert_equal draft, guest.start_draft
    assert_equal "Run a 10K", guest.life_journeys.first.title
    assert_equal "Run a 10K", guest.strategy_goals.for_kind("goal").first.title
    assert_equal "Put your shoes by the door", battle.reload.title
    assert_equal "Put your shoes by the door", todo.reload.title
    assert_equal 1, guest.strategy_goals.for_kind("day").count
  end

  test "a failure in the middle saves nothing" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }

    original = Onboarding::PlantBattles.method(:call)
    begin
      Onboarding::PlantBattles.define_singleton_method(:call) { |**| raise "boom" }
      post start_win_path, params: { win: "Do 10 squats" }
    ensure
      Onboarding::PlantBattles.define_singleton_method(:call, original)
    end

    assert_response :unprocessable_entity
    assert_match "Not saved. Tap to try again.", response.body
    assert_match "Your first small win", response.body
    assert_select "input[name=win][value=?]", "Do 10 squats"
    guest.reload
    assert_equal 0, guest.life_journeys.count
    assert_equal 0, guest.strategy_goals.count
    assert_equal 0, guest.daily_todos.count
    assert_not_equal true, guest.start_draft["win_ready"]
    assert guest.needs_onboarding?
  end

  test "empty win stays on 1.6 with our own message" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }

    post start_win_path, params: { win: "   " }

    assert_response :unprocessable_entity
    assert_match "Type your first win.", response.body
    assert_equal 0, guest.reload.life_journeys.count
  end

  test "another person's mountain is never touched" do
    other = User.create_guest!(avatar_key: "bear", character: StartsController::ANIMAL_CHARACTERS.fetch("bear"))
    other.mark_companion_pick_done!
    other.update!(start_draft: { "goal" => "Save for a trip", "goal_ready" => true })
    NewStart::PlantFirstWin.call(user: other, goal_words: "Save for a trip", win_words: "Put 1 coin in a jar")

    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Learn piano" }
    post start_win_path, params: { win: "Pick one song to learn" }

    other.reload
    assert_equal 1, other.life_journeys.count
    assert_equal "Save for a trip", other.life_journeys.first.title
    assert_equal "Put 1 coin in a jar", other.strategy_goals.for_kind("day").first.title
    assert_equal "Learn piano", guest.reload.life_journeys.first.title
  end

  test "battle day follows the guest time zone near midnight" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Learn piano" }
    assert_nil guest.reload.notification_preference

    travel_to Time.utc(2027, 1, 1, 12, 0, 0) do
      post start_win_path, params: { win: "Pick one song to learn", time_zone: "Pacific/Auckland" }
    end

    guest.reload
    assert_equal "Pacific/Auckland", guest.notification_preference.time_zone
    assert_equal Date.new(2027, 1, 2), guest.strategy_goals.for_kind("day").first.scheduled_on
    assert_equal Date.new(2027, 1, 2), guest.daily_todos.first.scheduled_on
  end

  test "win ideas on 1.6 follow the goal" do
    guest_with_animal!
    post start_goal_path, params: { goal: "Learn English" }
    get start_win_path

    assert_select "button[data-words=?]", "Learn one new word"
    assert_select "button[data-words=?] span[aria-hidden=true]", "Learn one new word", text: "💬"
    assert_select "button[data-words=?]", "Put your shoes by the door", count: 0
  end

  test "Save 1,000, Pay off 500 and Learn Italian get the right ideas on 1.6" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Save 1,000" }
    get start_win_path
    assert_select "button[data-words=?]", "Put 1 coin in a jar"
    assert_select "button[data-words=?]", "See how much you have now"
    assert_select "button[data-words=?]", "Write down one thing you bought"
    assert_select "button[data-words=?]", "Write down the price", count: 0
    assert_select "button[data-words=?]", "Learn one new word", count: 0

    post start_goal_path, params: { goal: "Pay off 500" }
    get start_win_path
    assert_select "button[data-words=?]", "Put 1 coin in a jar"

    post start_goal_path, params: { goal: "Save for a trip" }
    get start_win_path
    assert_select "button[data-words=?]", "Put 1 coin in a jar"
    assert_select "button[data-words=?]", "Write down the price"
    assert_select "button[data-words=?]", "Find a photo of it"
    assert_select "button[data-words=?]", "See how much you have now", count: 0

    post start_goal_path, params: { goal: "Learn Italian" }
    get start_win_path
    assert_select "button[data-words=?]", "Learn one new word"
    assert_select "button[data-words=?]", "Put 1 coin in a jar", count: 0

    post start_goal_path, params: { goal: "Save money to buy a car" }
    post start_clear_path, params: { keep: "1" }
    get start_win_path
    assert_select "button[data-words=?]", "Write down the price"
    assert_select "button[data-words=?]", "Find a photo of it"
    assert_select "button[data-words=?]", "See how much you have now", count: 0
  end

  test "Learn guitar and Play the piano skip 1.4" do
    guest_with_animal!

    post start_goal_path, params: { goal: "Learn guitar" }
    assert_redirected_to start_win_path

    post start_goal_path, params: { goal: "Play the piano" }
    assert_redirected_to start_win_path
  end

  test "write books and earn numbers become a whole goal on 1.4" do
    guest = guest_with_animal!

    post start_goal_path, params: { goal: "Write a book" }
    post start_clear_path, params: { goal: "80" }
    assert_equal "Write a book of 80 pages", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Write a book" }
    post start_clear_path, params: { goal: "80 pages" }
    assert_equal "Write a book of 80 pages", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Read more books" }
    post start_clear_path, params: { goal: "10" }
    assert_equal "Read 10 books", guest.reload.start_draft["goal"]

    post start_goal_path, params: { goal: "Make more money" }
    post start_clear_path, params: { goal: "300" }
    assert_equal "Earn 300 more a month", guest.reload.start_draft["goal"]
  end

  test "1.7 shows the first win, the tent and both choices" do
    guest = plant_first_battle!
    long = "P" * 50
    guest.strategy_goals.for_kind("day").first.update!(title: long)
    guest.daily_todos.first.update!(title: long)
    guest.update!(start_draft: guest.reload.start_draft.merge("win" => long))

    get start_now_path

    assert_response :success
    assert_match "Do it now.", response.body
    assert_match "I’ll wait here.", response.body
    assert_match "Your first win", response.body
    assert_match long, response.body
    assert_match "First camp", response.body
    assert_match "I did it!", response.body
    assert_match "I will do it later today", response.body
    assert_select "img[src*='mountain_trail_night_v2']"
    assert_select "img[src*='avatars/cut/fox']"
    assert_select "img[src*='camp_tent_green']"
    assert_select ".lp-start-frame__sign"
    assert_select ".lp-start-frame__bubble"
    assert_select "button.lp-start-now__circle[type=submit]"
    assert_select "button.lp-start-goal__next", text: "I did it!"
    assert_select "form[action=?]", start_later_path
    assert_select "a.lp-start-frame__back[href=?]", start_win_path
    assert_select "[data-controller~='start-win']"
    assert_select "[data-controller~='start-goal']", count: 0
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    assert_includes css, ".lp-start-now__battle"
    assert_includes css, "overflow-wrap: anywhere"
  end

  test "winning the first battle marks Today done and gives points once" do
    guest = plant_first_battle!
    points = guest.reload.total_points

    post start_now_path

    assert_redirected_to start_won_path
    guest.reload
    battle = guest.strategy_goals.for_kind("day").first
    todo = guest.daily_todos.first
    assert battle.completed?
    assert todo.completed?
    assert_equal points + GameRules::BATTLE_TODO_LP, guest.total_points
    assert_equal 1, guest.daily_todos.where.not(completed_at: nil).count
    assert guest.needs_onboarding?
    assert_nil guest.onboarding_completed_at
    assert_nil session[:ap_gained]
    assert_nil flash[:ap_gained]

    get dashboard_path
    assert_redirected_to start_won_path
  end

  test "a changed goal asks for the first win again before it can be won" do
    guest = plant_first_battle!

    post start_goal_path, params: { goal: "Get fit" }
    get start_path
    assert_redirected_to start_clear_path

    post start_goal_path, params: { goal: "Learn piano" }
    get start_path
    assert_redirected_to start_win_path
    get start_now_path
    assert_redirected_to start_win_path
    post start_now_path
    assert_redirected_to start_win_path
    assert_not guest.strategy_goals.for_kind("day").first.completed?

    post start_win_path, params: { win: "Pick one song to learn" }
    assert_redirected_to start_now_path
    post start_now_path
    assert_redirected_to start_won_path
    assert_equal "Learn piano", guest.life_journeys.first.title
    assert_equal "Pick one song to learn", guest.strategy_goals.for_kind("day").first.title
    assert_equal 1, guest.life_journeys.count
    assert_equal 1, guest.daily_todos.where.not(completed_at: nil).count
  end

  test "a second win POST gives no error and no extra points" do
    guest = plant_first_battle!
    post start_now_path
    points = guest.reload.total_points
    wins = guest.daily_todos.where.not(completed_at: nil).count

    post start_now_path

    assert_redirected_to start_won_path
    assert_not_equal 500, response.status
    guest.reload
    assert_equal points, guest.total_points
    assert_equal wins, guest.daily_todos.where.not(completed_at: nil).count
    assert_equal 1, wins
  end

  test "a battle planted yesterday is won today in the climber time zone" do
    guest = guest_with_animal!
    guest.create_notification_preference!(time_zone: "Pacific/Auckland")
    post start_goal_path, params: { goal: "Learn piano" }

    travel_to Time.utc(2027, 1, 1, 10, 0, 0) do
      post start_win_path, params: { win: "Pick one song to learn" }
    end
    assert_equal Date.new(2027, 1, 1), guest.daily_todos.first.scheduled_on

    travel_to Time.utc(2027, 1, 2, 10, 0, 0) do
      post start_now_path
    end

    assert_redirected_to start_won_path
    todo = guest.daily_todos.where.not(completed_at: nil).first
    assert_equal Date.new(2027, 1, 2), todo.scheduled_on
    assert guest.strategy_goals.for_kind("day").first.reload.completed?
  end

  test "a failed first win shows the message and saves nothing" do
    guest = plant_first_battle!
    points = guest.reload.total_points
    original = Battles::WinFromMountain.method(:call)
    begin
      Battles::WinFromMountain.define_singleton_method(:call) { |**| raise "boom" }
      post start_now_path
    ensure
      Battles::WinFromMountain.define_singleton_method(:call, original)
    end

    assert_response :unprocessable_entity
    assert_match "Not saved. Tap to try again.", response.body
    assert_match "Your first win", response.body
    assert_match "I did it!", response.body
    guest.reload
    assert_not guest.strategy_goals.for_kind("day").first.completed?
    assert_not guest.daily_todos.first.completed?
    assert_equal points, guest.total_points
    assert guest.needs_onboarding?
  end

  test "1.9 shows the win and Continue opens Day 1" do
    guest = plant_first_battle!
    post start_now_path

    get start_won_path

    assert_response :success
    assert_match "Yes!", response.body
    assert_match "One step up!", response.body
    assert_match "Your first win", response.body
    assert_match "Put your shoes by the door", response.body
    assert_match "Continue", response.body
    assert_select ".lp-start-now__circle.is-won"
    assert_select "a.lp-start-goal__next[href=?]", start_day_path, text: "Continue"
    assert_no_match(/\bpoints?\b/i, response.body)
    assert_no_match(/\bAP\b/, response.body)
    assert_select "a.lp-start-frame__back", count: 0

    get start_day_path
    assert_response :success
    assert_select "h1", text: /Day 1 climbed!/
    assert_match "This day is yours forever.", response.body
    assert_select "a.lp-start-goal__next[href=?]", start_date_path, text: "Next"
    assert_select "a.lp-start-frame__back", count: 0
    assert_select ".lp-start-frame", count: 0
    assert guest.reload.needs_onboarding?
  end

  test "after the win every earlier page and POST goes to won and changes nothing" do
    guest = plant_first_battle!
    post start_now_path
    guest.reload
    draft = guest.start_draft
    animal = guest.avatar_key
    goal_title = guest.life_journeys.first.title
    battle_title = guest.strategy_goals.for_kind("day").first.title

    [
      [ :get, start_path ],
      [ :get, start_animal_path ],
      [ :post, start_animal_path, { avatar_key: "wolf" } ],
      [ :get, start_goal_path ],
      [ :post, start_goal_path, { goal: "Learn piano" } ],
      [ :get, start_clear_path ],
      [ :post, start_clear_path, { goal: "Run a 10K" } ],
      [ :get, start_win_path ],
      [ :post, start_win_path, { win: "Listen for one minute" } ],
      [ :get, start_now_path ],
      [ :post, start_now_path ],
      [ :get, start_later_path ],
      [ :post, start_later_path ]
    ].each do |verb, path, params|
      send(verb, path, params: params || {})
      assert_redirected_to start_won_path, "#{verb} #{path}"
    end

    guest.reload
    assert_equal draft, guest.start_draft
    assert_equal animal, guest.avatar_key
    assert_equal goal_title, guest.life_journeys.first.title
    assert_equal battle_title, guest.strategy_goals.for_kind("day").first.title
  end

  test "without a planted battle now won later and day stay closed" do
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    guest.reload
    guest.update!(start_draft: guest.start_draft.merge("win" => "Do 10 squats", "win_ready" => true))

    get start_now_path
    assert_redirected_to start_win_path
    get start_won_path
    assert_redirected_to start_win_path
    get start_later_path
    assert_redirected_to start_win_path
    get start_day_path
    assert_redirected_to start_win_path
    get start_date_path
    assert_redirected_to start_win_path
    get start_save_path
    assert_redirected_to start_win_path
    post start_now_path
    assert_redirected_to start_win_path
    post start_later_path
    assert_redirected_to start_win_path
    post start_date_path, params: { choice: "year" }
    assert_redirected_to start_win_path
    assert_equal 0, guest.reload.life_journeys.count
  end

  test "later then /start then the win" do
    guest = plant_first_battle!

    post start_later_path
    assert_redirected_to start_later_path
    follow_redirect!
    assert_response :success
    assert_match "No problem.", response.body
    assert_match "I’ll wait here.", response.body
    assert_match "Come back later today", response.body
    assert_match "Put your shoes by the door", response.body
    assert_match "I am ready", response.body
    assert_select "a.lp-start-goal__next[href=?]", start_now_path, text: "I am ready"
    assert_select ".lp-start-frame__sheet", text: /Come back later today/
    assert_select ".lp-start-frame__sheet", text: /remind/i, count: 0
    assert_equal true, guest.reload.start_draft["later"]

    get start_path
    assert_redirected_to start_now_path

    post start_now_path
    assert_redirected_to start_won_path
    assert guest.strategy_goals.for_kind("day").first.reload.completed?
  end

  test "the guest is still unfinished after the win" do
    guest = plant_first_battle!
    post start_now_path

    guest.reload
    assert guest.guest?
    assert guest.needs_onboarding?
    assert_nil guest.onboarding_completed_at

    get start_won_path
    assert_response :success
    get dashboard_path
    assert_redirected_to start_won_path
  end

  test "1.4 hides Keep while the field has words" do
    source = Rails.root.join("app/javascript/controllers/start_goal_controller.js").read
    css = Rails.root.join("app/assets/stylesheets/start.css").read

    assert_includes source, "is-away"
    assert_includes source, "aria-hidden"
    assert_includes source, "tabindex"
    assert_includes css, ".lp-start-goal__keep.is-away"
    assert_includes css, "visibility: hidden"

    guest_with_animal!
    post start_goal_path, params: { goal: "Get fit" }
    get start_clear_path
    assert_select "button.lp-start-goal__keep"
    assert_select "button.lp-start-goal__keep.is-away", count: 0

    post start_clear_path, params: { goal: "   " }
    assert_response :unprocessable_entity
    assert_select "button.lp-start-goal__keep.is-away", count: 0
  end

  test "win buttons wake after an error and when the page comes back" do
    source = Rails.root.join("app/javascript/controllers/start_win_controller.js").read

    assert_includes source, "turbo:submit-end"
    assert_includes source, "turbo:fetch-request-error"
    assert_includes source, "pageshow"
    assert_includes source, "disabled = true"
    assert_includes source, "disabled = false"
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

  private

  def guest_with_animal!(key = "fox")
    guest = User.create_guest!(avatar_key: key, character: StartsController::ANIMAL_CHARACTERS.fetch(key))
    guest.mark_companion_pick_done!
    sign_in_as guest
    guest
  end

  def plant_first_battle!
    guest = guest_with_animal!
    post start_goal_path, params: { goal: "Run a 10K" }
    post start_win_path, params: { win: "Put your shoes by the door" }
    guest
  end
end
