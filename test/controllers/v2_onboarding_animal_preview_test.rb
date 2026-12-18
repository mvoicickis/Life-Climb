# frozen_string_literal: true

require "test_helper"

class V2OnboardingAnimalPreviewTest < ActionDispatch::IntegrationTest
  test "pick animal saves the avatar and companion, then pick name saves the name" do
    user = new_climber!("animal-steps")
    sign_in_as user

    get v2_onboarding_path
    assert_response :success
    assert_select "h1", text: I18n.t("v2_onboarding.pick_animal_title")
    refute_select "form[data-turbo=?]", "false"
    assert_select ".lp-ob__progress-label", count: 0
    User::AVATAR_KEYS.each do |key|
      assert_select "input[type='hidden'][name='onboarding[avatar_key]'][value=?]", key
    end

    {
      "bird" => "birdie",
      "bear" => "bear",
      "fox" => "fox",
      "wolf" => "raven"
    }.each do |avatar, character|
      patch v2_onboarding_url(step: "pick_animal"), params: { onboarding: { avatar_key: avatar } }
      assert_redirected_to v2_onboarding_path(step: "pick_name")
      user.reload
      assert_equal avatar, user.avatar_key
      assert_equal character, user.character
      assert user.companion_pick_done?
    end

    follow_redirect!
    assert_select "img[alt=?]", I18n.t("climb_together.avatar.animals.wolf")
    assert_select "#onboarding_call_name[maxlength='80']"
    assert_select ".lp-ob__progress-label", count: 0

    patch v2_onboarding_url(step: "pick_name"), params: { onboarding: { name: "  Karen  " } }
    assert_redirected_to v2_onboarding_path(step: "intro_big_goals")
    assert_equal "Karen", user.reload.name
  end

  test "blank name and an invalid animal re-render their steps" do
    user = new_climber!("animal-invalid")
    sign_in_as user

    patch v2_onboarding_url(step: "pick_animal"), params: { onboarding: { avatar_key: "dragon" } }
    assert_response :unprocessable_entity
    refute_select "form[data-turbo=?]", "false"
    assert_select "h1", text: I18n.t("v2_onboarding.pick_animal_title")
    assert_nil user.reload.avatar_key
    assert_nil user.character

    user.update!(avatar_key: "fox", character: "fox")
    patch v2_onboarding_url(step: "pick_name"), params: { onboarding: { name: "   " } }
    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("v2_onboarding.need_name")
    assert_nil user.reload.name
  end

  test "a new google user lands on pick animal with the google name ready" do
    email = "google-animal-#{SecureRandom.hex(4)}@example.com"
    sub = "sub-#{SecureRandom.hex(4)}"
    result = Auth::GoogleSignIn.call(
      {
        "uid" => sub,
        "info" => { "email" => email, "name" => "Google Karen", "email_verified" => true },
        "extra" => { "raw_info" => { "sub" => sub, "email" => email, "email_verified" => true, "name" => "Google Karen" } }
      }
    )
    assert result.new_account
    assert_equal "Google Karen", result.user.name
    assert_nil result.user.character
    refute result.user.companion_pick_done?

    sign_in_as result.user
    get v2_onboarding_path
    assert_response :success
    assert_select "h1", text: I18n.t("v2_onboarding.pick_animal_title")

    patch v2_onboarding_url(step: "pick_animal"), params: { onboarding: { avatar_key: "fox" } }
    follow_redirect!
    assert_select "#onboarding_call_name[value=?]", "Google Karen"
    assert_select "img[alt=?]", I18n.t("climb_together.avatar.animals.fox")
  end

  test "a finished user is redirected out of the new steps" do
    user = users(:one)
    sign_in_as user

    get v2_onboarding_path(step: "pick_animal")
    assert_redirected_to dashboard_path
    refute_includes response.body, I18n.t("v2_onboarding.pick_animal_title")
  end

  private

  def new_climber!(label)
    User.create!(
      email_address: "#{label}-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345"
    )
  end
end
