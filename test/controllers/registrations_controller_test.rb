require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  test "registration page shows password hint and leaves turbo enabled" do
    get new_registration_url
    assert_response :success
    refute_select "form[action=?][data-turbo=?]", registration_path, "false"
    assert_select "input[name='user[password]'][minlength=?]", TextLimits::PASSWORD_MIN.to_s
    assert_select "p", text: I18n.t("auth.password_hint")
  end

  test "registration with short password re-renders errors with turbo enabled" do
    assert_no_difference("User.count") do
      post registration_url, params: {
        user: {
          email_address: "short@example.com",
          password: "hdhdh33"
        }
      }
    end
    assert_response :unprocessable_entity
    refute_select "form[action=?][data-turbo=?]", registration_path, "false"
    assert_select "input[name='user[password]'][minlength=?]", TextLimits::PASSWORD_MIN.to_s
    assert_includes response.body, I18n.t("auth.password_hint")
    assert_match(/too short/i, response.body)
  end

  test "registration has no name field and signup without a name lands on pick animal" do
    assert_difference -> { UserEvent.named("signup_started").count }, 1 do
      get new_registration_url
    end
    assert_response :success
    assert_select "input[name='user[name]']", count: 0
    assert_select "input[name='user[password_confirmation]']", count: 0
    assert_select "a.lp-legal-footer-links__link[href=?]", privacy_path
    assert_select "a.lp-legal-footer-links__link[href=?]", terms_path
    assert_select "a.lp-legal-footer-links__link[href=?]", delete_account_path
    assert_select "a.lp-legal-footer-links__link[href=?]", impressum_path

    assert_difference("User.count", 1) do
      post registration_url, params: {
        user: {
          email_address: "mareks-new@example.com",
          password: "password12345"
        }
      }
    end

    user = User.find_by!(email_address: "mareks-new@example.com")
    assert_nil user.name
    assert_nil user.character
    refute user.companion_pick_done?
    assert_equal "Mareks New", user.display_name
    assert_redirected_to v2_onboarding_path(step: "pick_animal")
  end

  test "registration succeeds with password only" do
    assert_difference("User.count", 1) do
      post registration_url, params: {
        user: {
          name: "Solo Password",
          email_address: "solo-password@example.com",
          password: "password12345"
        }
      }
    end

    assert User.find_by(email_address: "solo-password@example.com").authenticate("password12345")
    assert_redirected_to v2_onboarding_path(step: "pick_animal")
  end

  test "registration captures browser time zone into notification preference" do
    assert_difference("User.count", 1) do
      assert_difference("NotificationPreference.count", 1) do
        post registration_url, params: {
          time_zone: "Europe/Berlin",
          user: {
            name: "Berlin User",
            email_address: "berlin-new@example.com",
            password: "password12345"
          }
        }
      end
    end

    user = User.find_by!(email_address: "berlin-new@example.com")
    assert_equal "Europe/Berlin", user.notification_preference.time_zone
  end

  test "registration ignores invalid time zone" do
    assert_difference("User.count", 1) do
      assert_no_difference("NotificationPreference.count") do
        post registration_url, params: {
          time_zone: "Not/AZone",
          user: {
            name: "No Zone",
            email_address: "nozone@example.com",
            password: "password12345"
          }
        }
      end
    end
  end

  test "signup with a blank email still shows the error" do
    assert_no_difference("User.count") do
      post registration_url, params: {
        user: {
          email_address: "",
          password: "password12345"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select "li", text: "Email address can't be blank"
  end

  test "registration without a name works and lands on pick animal" do
    assert_difference("User.count", 1) do
      post registration_url, params: {
        user: {
          email_address: "noname@example.com",
          password: "password12345"
        }
      }
    end

    user = User.find_by!(email_address: "noname@example.com")
    assert_nil user.name
    assert_redirected_to v2_onboarding_path(step: "pick_animal")
  end
end
