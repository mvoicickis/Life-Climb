# frozen_string_literal: true

require "test_helper"

class V2OnboardingAnimalPreviewTest < ActionDispatch::IntegrationTest
  test "animal preview renders in development and is ignored in test" do
    previous = Rails.env
    user = User.create!(
      name: "Karen",
      email_address: "animal-preview-#{SecureRandom.hex(4)}@example.com",
      password: "password12345",
      password_confirmation: "password12345",
      character: "fox",
      onboarding_completed_at: Time.current
    )
    sign_in_as user

    get v2_onboarding_path(preview: "pick_animal")
    assert_redirected_to dashboard_path
    refute_includes response.body, I18n.t("v2_onboarding.pick_animal_title")

    Rails.env = ActiveSupport::EnvironmentInquirer.new("development")

    get v2_onboarding_path(preview: "pick_animal")
    assert_response :success
    assert_select "h1", text: I18n.t("v2_onboarding.pick_animal_title")
    assert_includes response.body, I18n.t("v2_onboarding.pick_animal_lead")
    assert_select ".lp-ob__progress-label", count: 0
    User::AVATAR_KEYS.each do |key|
      assert_select "a[href=?]", v2_onboarding_path(preview: "pick_name", animal: key)
      assert_includes response.body, I18n.t("climb_together.avatar.animals.#{key}")
    end

    get v2_onboarding_path(preview: "pick_name", animal: "fox")
    assert_response :success
    assert_select "img[alt=?]", I18n.t("climb_together.avatar.animals.fox")
    assert_includes response.body, I18n.t("v2_onboarding.pick_name_bubble")
    assert_select "#onboarding_call_name[maxlength='80'][value=?]", "Karen"
    assert_select "a.lp-cta[href=?]", v2_onboarding_path(preview: "pick_animal"), text: I18n.t("v2_onboarding.pick_name_continue")
    assert_select ".lp-ob__progress-label", count: 0

    get v2_onboarding_path(preview: "pick_name", animal: "not-an-animal")
    assert_response :success
    assert_select "img[alt=?]", I18n.t("climb_together.avatar.animals.fox")
  ensure
    Rails.env = previous
  end
end
