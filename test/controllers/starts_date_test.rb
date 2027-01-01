# frozen_string_literal: true

require "test_helper"

class StartsDateTest < ActionDispatch::IntegrationTest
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

  test "1.10 is a party page with Next to the date" do
    won_guest!

    get start_day_path

    assert_response :success
    assert_select "h1", text: /Day 1 climbed!/
    assert_match "This day is yours forever.", response.body
    assert_match "Every day with a win counts.", response.body
    assert_match "It never goes back to zero.", response.body
    assert_select "img[src*='avatars/cut/fox']"
    assert_select "a.lp-start-goal__next[href=?]", start_date_path, text: "Next"
    assert_select "a.lp-start-frame__back", count: 0
    assert_select ".lp-start-frame", count: 0
    assert_select ".lp-start-day"
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    assert_includes css, ".lp-start-day {"
    day_css = css[/\.lp-start-day \{[\s\S]*?(?=\.lp-start-date \{)/]
    assert_no_match(/animation:/, day_css)
  end

  test "1.5 asks when to reach the top and keeps Next off" do
    won_guest!

    get start_date_path

    assert_response :success
    assert_match "Run a 10K", response.body
    assert_select "h1", text: "When do you want to reach the top?"
    assert_select "button[data-choice=three_months]", text: "In 3 months"
    assert_select "button[data-choice=day], label[data-choice=day]", text: /Pick a day/
    assert_select "button[data-choice=year]", text: "In 1 year"
    assert_select "button[data-choice=none]", text: "No date"
    assert_select "input[type=date]"
    assert_select "input[name=day]"
    assert_select "input[name=time_zone]"
    assert_select "input[name=choice]"
    assert_select "button[type=submit][disabled]", text: "Next"
    assert_select "[data-controller~='start-date']"
    assert_select "[data-controller~='aim-date']", count: 0
    assert_no_match(/You can change it any time/, response.body)
    assert_select "img[src*='mountain_trail_night_v2']"
    css = Rails.root.join("app/assets/stylesheets/start.css").read
    assert_includes css, ".lp-start-date"
    source = Rails.root.join("app/javascript/controllers/start_date_controller.js").read
    assert_includes source, "lib/aim_date"
    assert_includes source, "dayName"
    assert_includes source, "turbo:submit-end"
    assert_includes source, "pageshow"
    assert_includes source, "this.mark(this.choiceTarget.value, this.dayTarget.value)"
    lib = Rails.root.join("app/javascript/lib/aim_date.js").read
    assert_includes lib, "export function dayName"
  end

  test "each choice writes its own due_on on the goal" do
    guest = won_guest!
    goal = start_goal(guest)

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "three_months" }
      assert_redirected_to start_save_path
      assert_equal Date.new(2027, 4, 15), goal.reload.due_on
      assert_equal "three_months", guest.reload.start_draft["date_choice"]

      post start_date_path, params: { choice: "year" }
      assert_redirected_to start_save_path
      assert_equal Date.new(2028, 1, 15), goal.reload.due_on
      assert_equal "year", guest.reload.start_draft["date_choice"]

      post start_date_path, params: { choice: "day", day: "2027-06-01" }
      assert_redirected_to start_save_path
      assert_equal Date.new(2027, 6, 1), goal.reload.due_on
      assert_equal "day", guest.reload.start_draft["date_choice"]

      post start_date_path, params: { choice: "none" }
      assert_redirected_to start_save_path
      assert_equal Date.new(2028, 1, 15), goal.reload.due_on
      assert_equal "none", guest.reload.start_draft["date_choice"]
    end
  end

  test "none after three months puts the date back to one year" do
    guest = won_guest!
    goal = start_goal(guest)

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "three_months" }
      assert_equal Date.new(2027, 4, 15), goal.reload.due_on

      post start_date_path, params: { choice: "none" }
      assert_equal Date.new(2028, 1, 15), goal.reload.due_on
      assert_equal "none", guest.reload.start_draft["date_choice"]
    end
  end

  test "three months and one year ignore a sent day" do
    guest = won_guest!
    goal = start_goal(guest)

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "three_months", day: "2027-06-01" }
      assert_equal Date.new(2027, 4, 15), goal.reload.due_on

      post start_date_path, params: { choice: "year", day: "2027-06-01" }
      assert_equal Date.new(2028, 1, 15), goal.reload.due_on
    end
  end

  test "each bad date saves nothing and asks for a day after today" do
    guest = won_guest!
    goal = start_goal(guest)
    before_due = goal.due_on
    before_draft = guest.reload.start_draft

    travel_to Date.new(2027, 1, 15) do
      [
        { choice: "soon" },
        { choice: "day" },
        { choice: "day", day: "not-a-day" },
        { choice: "day", day: "2027-01-15" },
        { choice: "day", day: "2027-01-14" },
        { choice: "day", day: "2037-01-16" }
      ].each do |params|
        post start_date_path, params: params
        assert_response :unprocessable_entity, params.inspect
        assert_match "Pick a day after today.", response.body
        assert_match "When do you want to reach the top?", response.body
        assert_equal before_due, goal.reload.due_on
        assert_equal before_draft, guest.reload.start_draft
      end
    end
  end

  test "the last allowed day is ten years away" do
    guest = won_guest!
    goal = start_goal(guest)

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "day", day: "2037-01-15" }
      assert_redirected_to start_save_path
      assert_equal Date.new(2037, 1, 15), goal.reload.due_on
    end
  end

  test "saving the date twice keeps one choice" do
    guest = won_guest!
    goal = start_goal(guest)

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "year" }
      post start_date_path, params: { choice: "year" }
    end

    assert_redirected_to start_save_path
    assert_equal Date.new(2028, 1, 15), goal.reload.due_on
    assert_equal "year", guest.reload.start_draft["date_choice"]
    assert_equal 1, guest.strategy_goals.for_kind("goal").count
  end

  test "Auckland near midnight counts three months from Auckland today" do
    guest = won_guest!
    guest.create_notification_preference!(time_zone: "Pacific/Auckland")
    goal = start_goal(guest)

    travel_to Time.utc(2026, 12, 31, 12, 0, 0) do
      post start_date_path, params: { choice: "three_months" }
    end

    assert_redirected_to start_save_path
    assert_equal Date.new(2027, 4, 1), goal.reload.due_on
  end

  test "no saved time zone still saves the date" do
    guest = won_guest!
    assert_nil guest.notification_preference
    goal = start_goal(guest)

    travel_to Time.utc(2027, 1, 15, 12, 0, 0) do
      post start_date_path, params: { choice: "three_months" }
    end

    assert_redirected_to start_save_path
    assert_equal Date.new(2027, 4, 15), goal.reload.due_on
  end

  test "a blank time zone on the date form is saved" do
    guest = won_guest!
    assert_nil guest.notification_preference

    post start_date_path, params: { choice: "year", time_zone: "Europe/Riga" }

    guest.reload
    assert_equal "Europe/Riga", guest.notification_preference.time_zone
  end

  test "another climber's goal stays as it was" do
    other = User.create_guest!(avatar_key: "wolf", character: "raven")
    other.mark_companion_pick_done!
    other.update!(start_draft: { "goal" => "Learn piano", "goal_ready" => true })
    NewStart::PlantFirstWin.call(user: other, goal_words: "Learn piano", win_words: "Pick one song to learn")
    other_goal = start_goal(other)
    other_due = other_goal.due_on

    guest = won_guest!
    post start_date_path, params: { choice: "three_months" }

    assert_equal other_due, other_goal.reload.due_on
    assert_nil other.reload.start_draft["date_choice"]
    assert_not_equal other_goal.id, start_goal(guest).id
  end

  test "saving the date leaves the battle Today row and points alone" do
    guest = won_guest!
    guest.reload
    battle = guest.strategy_goals.for_kind("day").first
    todo = guest.daily_todos.first
    points = guest.total_points
    battle_title = battle.title
    todo_title = todo.title

    post start_date_path, params: { choice: "three_months" }

    guest.reload
    assert battle.reload.completed?
    assert_equal battle_title, battle.title
    assert todo.reload.completed?
    assert_equal todo_title, todo.title
    assert_equal points, guest.total_points
    assert_equal 1, guest.daily_todos.count
    assert guest.needs_onboarding?
    assert_nil guest.onboarding_completed_at
  end

  test "coming back without a choice still opens won" do
    guest = won_guest!

    get start_path
    assert_redirected_to start_won_path
    get dashboard_path
    assert_redirected_to start_won_path
    get start_save_path
    assert_redirected_to start_date_path
    get start_date_path
    assert_response :success
    assert_select "button.lp-start-date__choice.is-picked", count: 0
    assert_nil guest.reload.start_draft["date_choice"]
  end

  test "coming back with a choice opens save and marks the date" do
    guest = won_guest!

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "day", day: "2027-06-01" }
    end

    get start_path
    assert_redirected_to start_save_path
    get dashboard_path
    assert_redirected_to start_save_path
    get start_goal_path
    assert_redirected_to start_save_path

    get start_date_path
    assert_response :success
    assert_select ".lp-start-date__choice.is-picked[data-choice=day]"
    assert_match "1 June", response.body
    assert_select "button[type=submit]:not([disabled])", text: "Next"

    get start_save_path
    assert_response :success
    assert_select "h1", text: "Your mountain is ready. Save it."
    assert_select "a.lp-start-frame__back[href=?]", start_date_path
    assert_select "a[href=?]", start_save_email_path, text: "Continue with email"
    assert_equal "day", guest.reload.start_draft["date_choice"]
  end

  test "a saved three months choice shows the days to go" do
    won_guest!

    travel_to Date.new(2027, 1, 1) do
      post start_date_path, params: { choice: "three_months" }
      get start_date_path
    end

    assert_response :success
    assert_select ".lp-start-date__choice.is-picked[data-choice=three_months]"
    assert_match "90 days to go", response.body
    assert_no_match(/You can change it any time/, response.body)
  end

  test "no date shows no days to go" do
    won_guest!
    post start_date_path, params: { choice: "none" }

    get start_date_path

    assert_response :success
    assert_select ".lp-start-date__choice.is-picked[data-choice=none]"
    assert_select ".lp-start-date__left", text: ""
    assert_select ".lp-start-date__left", text: /days? to go/, count: 0
  end

  test "one day to go uses the short line" do
    won_guest!

    travel_to Date.new(2027, 1, 15) do
      post start_date_path, params: { choice: "day", day: "2027-01-16" }
      get start_date_path
    end

    assert_match "1 day to go", response.body
  end

  test "day date and save stay closed before the first win" do
    guest = plant_first_battle!

    get start_day_path
    assert_redirected_to start_now_path
    get start_date_path
    assert_redirected_to start_now_path
    get start_save_path
    assert_redirected_to start_now_path
    post start_date_path, params: { choice: "year" }
    assert_redirected_to start_now_path
    assert_nil guest.reload.start_draft["date_choice"]
    assert_not guest.strategy_goals.for_kind("day").first.completed?
  end

  test "I did it still opens won while no date is chosen" do
    plant_first_battle!

    post start_now_path
    assert_redirected_to start_won_path

    post start_now_path
    assert_redirected_to start_won_path
  end

  test "a failed date save shows not saved and writes nothing" do
    guest = won_guest!
    goal = start_goal(guest)
    before_due = goal.due_on
    original = NewStart::SetGoalDate.method(:call)
    begin
      NewStart::SetGoalDate.define_singleton_method(:call) { |**| raise "boom" }
      post start_date_path, params: { choice: "year" }
    ensure
      NewStart::SetGoalDate.define_singleton_method(:call, original)
    end

    assert_response :unprocessable_entity
    assert_match "Not saved. Tap to try again.", response.body
    assert_select "button.is-picked[data-choice=year]"
    assert_select "input[name=choice][value=year]"
    assert_select "button[type=submit]:not([disabled])", text: "Next"
    assert_match "When do you want to reach the top?", response.body
    assert_equal before_due, goal.reload.due_on
    assert_nil guest.reload.start_draft["date_choice"]
  end

  test "the guest stays unfinished after the date" do
    guest = won_guest!
    post start_date_path, params: { choice: "year" }

    guest.reload
    assert guest.guest?
    assert guest.needs_onboarding?
    assert_nil guest.onboarding_completed_at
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

  def won_guest!
    guest = plant_first_battle!
    post start_now_path
    guest
  end

  def start_goal(user)
    user.strategy_goals.for_kind("goal").first
  end
end
