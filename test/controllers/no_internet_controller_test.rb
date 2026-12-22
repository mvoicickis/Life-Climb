# frozen_string_literal: true

require "test_helper"

class NoInternetControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @user.update!(character: "fox")
    sign_in_as @user
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Find a job",
      ideal_scene: "Hired",
      current_reality: "Searching",
      today_mission: "Plan the path",
      closer_percent: 10,
      route_mission: true
    )
    @user.reload
  end

  test "signed-out GET redirects to sign in" do
    sign_out

    get no_internet_path

    assert_redirected_to new_session_path
  end

  test "signed-in GET shows the offline words, own animal, tabs, and tracked stylesheet" do
    get no_internet_path

    assert_response :success
    assert_includes response.body, "No internet right now"
    assert_includes response.body, "Your wins are safe."
    assert_includes response.body, "Try again"
    assert_includes response.body, "I keep looking too. The page opens by itself."
    assert_select "img[src*='avatars/fox']"
    assert_select "nav.lp-dash-nav"
    assert_select "nav.lp-dash-nav a", text: /Today/
    assert_select "nav.lp-dash-nav a", text: /Mountain/
    assert_select "nav.lp-dash-nav a", text: /Stats/
    assert_select "nav.lp-dash-nav a", text: /You/
    assert_select "link[rel=stylesheet][data-turbo-track=reload]"
    assert_select ".lp-dash.is-today-v2.is-today-photo.lp-no-internet"
    assert_select "img.lp-today-photo-bg__img[decoding=sync]"
    assert_select "img.lp-today-top__animal-img[decoding=sync]"
    refute_includes response.body, "Find a job"
    refute_includes response.body, "Become a Ruby on Rails developer"
  end

  test "no-internet CSS does not look for lp-no-internet inside the dash" do
    css = Rails.root.join("app/assets/stylesheets/no_internet.css").read
    refute_includes css, ".is-today-photo .lp-no-internet .lp-today-top"
  end

  test "signed-in GET does not change user data" do
    before = @user.attributes.slice("planning_version", "character", "updated_at")

    get no_internet_path

    assert_response :success
    @user.reload
    assert_equal before["planning_version"], @user.planning_version
    assert_equal before["character"], @user.character
    assert_equal before["updated_at"].to_i, @user.updated_at.to_i
  end
end
