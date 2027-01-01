# frozen_string_literal: true

require "test_helper"

class NewStartInStartTest < ActiveSupport::TestCase
  test "a guest is in start" do
    guest = User.create_guest!

    assert NewStart.in_start?(guest)
    assert NewStart.open?(cookies: {}, user: guest)
  end

  test "a saved climber who still needs onboarding is in start" do
    user = User.create!(
      email_address: "saved-start-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      guest: false,
      avatar_key: "fox",
      character: "fox"
    )
    user.mark_companion_pick_done!
    user.update!(start_draft: { "saved" => "email" })

    assert user.needs_onboarding?
    assert NewStart.in_start?(user)
    assert NewStart.animal_picked?(user)
    assert NewStart.open?(cookies: {}, user: user)
  end

  test "old onboarding without saved stays out of start" do
    user = User.create!(
      email_address: "old-onboard-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      guest: false
    )

    assert user.needs_onboarding?
    refute NewStart.in_start?(user)
    refute NewStart.animal_picked?(user)
    cookies = ActionDispatch::Request.new(Rails.application.env_config.deep_dup).cookie_jar
    refute NewStart.open?(cookies: cookies, user: user)
  end

  test "resume after a won battle and a date goes to save until saved or later" do
    guest = planted_won_guest
    guest.update!(start_draft: guest.start_draft.merge("date_choice" => "year"))

    assert_equal Rails.application.routes.url_helpers.start_save_path, NewStart.resume_path(guest)

    guest.update!(start_draft: guest.start_draft.merge("save_later" => true))
    assert_equal Rails.application.routes.url_helpers.start_reminders_path, NewStart.resume_path(guest)

    guest.update!(start_draft: guest.start_draft.merge("saved" => "email"))
    assert_equal Rails.application.routes.url_helpers.start_reminders_path, NewStart.resume_path(guest)
  end

  private

  def planted_won_guest
    guest = User.create_guest!(avatar_key: "fox", character: "fox")
    guest.mark_companion_pick_done!
    guest.update!(start_draft: { "goal" => "Run a 10K", "goal_ready" => true, "win" => "Put your shoes by the door", "win_ready" => true })
    NewStart::PlantFirstWin.call(user: guest, goal_words: "Run a 10K", win_words: "Put your shoes by the door")
    NewStart::WinFirstBattle.call(user: guest)
    guest.reload
  end
end
