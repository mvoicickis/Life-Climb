# frozen_string_literal: true

require "test_helper"

class V2OnboardingReadyToTypeTest < ActionDispatch::IntegrationTest
  test "pick name wires autofocus, novalidate, no required, and disabled continue when empty" do
    user = new_climber!("ready-name")
    sign_in_as user
    user.update!(avatar_key: "fox", character: "fox")

    get v2_onboarding_path(step: "pick_name")
    assert_response :success

    assert_select "form.lp-ob-name__form[data-controller~=?]", "onboarding-autofocus"
    refute_select "form.lp-ob-name__form[data-turbo=?]", "false"
    assert_select "form.lp-ob-name__form[novalidate]"
    assert_select "#onboarding_call_name[data-onboarding-autofocus-target=?]", "input"
    refute_select "#onboarding_call_name[required]"
    assert_select "input[type='submit'][disabled][value=?]", I18n.t("v2_onboarding.pick_name_continue")
  end

  test "pick name enables continue when name is prefilled and blank submit still shows need_name" do
    user = new_climber!("ready-name-prefill")
    sign_in_as user
    user.update!(avatar_key: "fox", character: "fox", name: "Google Karen")

    get v2_onboarding_path(step: "pick_name")
    assert_select "input[type='submit']:not([disabled])[value=?]", I18n.t("v2_onboarding.pick_name_continue")

    patch v2_onboarding_url(step: "pick_name"), params: { onboarding: { name: "   " } }
    assert_response :unprocessable_entity
    refute_select "form.lp-ob-name__form[data-turbo=?]", "false"
    assert_includes response.body, I18n.t("v2_onboarding.need_name")
  end

  test "goal step wires autofocus, novalidate, no required, and disabled submit when empty" do
    user = at_goal_step!("ready-goal")
    sign_in_as user

    get v2_onboarding_path(step: "goal")
    assert_response :success

    assert_select "form.lp-ob__form--goal[data-controller~=?]", "onboarding-autofocus"
    assert_select "form.lp-ob__form--goal[novalidate]"
    assert_select "#onboarding_goal[data-onboarding-autofocus-target=?]", "input"
    refute_select "#onboarding_goal[required]"
    assert_select "input[type='submit'][disabled][value=?]", I18n.t("v2_onboarding.create_my_goal")
  end

  test "blank goal submit redirects with need_goal message" do
    user = at_goal_step!("ready-goal-blank")
    sign_in_as user

    patch v2_onboarding_url(step: "goal"), params: { onboarding: { goal: "  " } }
    assert_redirected_to v2_onboarding_path(step: "goal")
    follow_redirect!
    assert_equal I18n.t("v2_onboarding.need_goal"), flash[:alert]
  end

  test "camps add field wires autofocus without breaking camps controller" do
    user = at_camps_step!("ready-camps")
    sign_in_as user

    get v2_onboarding_path(step: "camps")
    assert_response :success

    assert_select "[data-controller='onboarding-camps']"
    assert_select "#onboarding_camp_add[data-onboarding-autofocus-target=?]", "input"
    assert_select "#onboarding_camp_add[data-onboarding-camps-target=?]", "addInput"
    assert_select ".lp-ob-steps__add[data-controller=?]", "onboarding-autofocus"
  end

  test "battles add field wires autofocus without breaking battles controller" do
    user = at_battles_step!("ready-battles")
    sign_in_as user

    get v2_onboarding_path(step: "battles")
    assert_response :success

    assert_select "[data-controller='onboarding-v3-battles']"
    assert_select "#onboarding_battle_add[data-onboarding-autofocus-target=?]", "input"
    assert_select "#onboarding_battle_add[data-onboarding-v3-battles-target=?]", "addInput"
    assert_select ".lp-ob-battles__add[data-controller=?]", "onboarding-autofocus"
  end

  private

  def new_climber!(label)
    User.create!(
      email_address: "#{label}-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345"
    )
  end

  def at_goal_step!(label)
    user = new_climber!(label)
    user.update!(avatar_key: "fox", character: "fox", name: "Alex")
    sign_in_as user
    patch v2_onboarding_url(step: "intro_big_goals")
    follow_redirect!
    patch v2_onboarding_url(step: "intro_battles")
    follow_redirect!
    user
  end

  def at_camps_step!(label)
    user = at_goal_step!(label)
    patch v2_onboarding_url(step: "goal"), params: { onboarding: { goal: "Ship the app" } }
    user
  end

  def at_battles_step!(label)
    user = User.create!(
      name: "Alex",
      email_address: "#{label}-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345",
      character: "fox"
    )
    Onboarding::Bootstrap.call(
      user: user,
      goal_title: "Edit my book",
      camp_titles: [ "Learn baking basics" ],
      complete_onboarding: false,
      first_camp_reveal_status: "done"
    )
    user.primary_focused_journey.mark_onboarding_v3_climb_done!
    user
  end
end
