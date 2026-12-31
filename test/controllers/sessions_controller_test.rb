require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "new" do
    get new_session_path
    assert_response :success
    assert_match(/Back to Home|Atpakaļ uz sākumu/, response.body)
    assert_match(/Life Climb/, response.body)
    assert_select "meta[name=turbo-cache-control][content=?]", "no-cache"
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password12345" }

    assert_redirected_to dashboard_url
    assert cookies[:session_id]
  end

  test "login with a blank email never signs in a guest" do
    guest = User.create_guest!
    guest.update!(password: "password12345")

    post session_path, params: { email_address: "", password: "password12345" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "destroy" do
    sign_in_as(users(:one))

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "admin signs in to admin dashboard" do
    admin = users(:admin)
    post session_path, params: { email_address: admin.email_address, password: "password12345" }
    assert_redirected_to admin_root_url
  end

  test "signed-out html get stores the page and sign-in returns there" do
    get settings_path

    assert_redirected_to new_session_path
    assert_equal settings_path, session[:return_to_after_authenticating]

    post session_path, params: { email_address: @user.email_address, password: "password12345" }

    assert_redirected_to settings_path
  end

  test "signed-out html form post does not store a return path" do
    post today_battles_path, params: { title: "Walk the dog" }

    assert_redirected_to new_session_path
    assert_nil session[:return_to_after_authenticating]

    post session_path, params: { email_address: @user.email_address, password: "password12345" }

    assert_redirected_to dashboard_url
  end

  test "json and form posts leave an existing return path alone" do
    get settings_path
    assert_equal settings_path, session[:return_to_after_authenticating]

    post today_battles_path, params: { title: "Walk the dog" }
    assert_redirected_to new_session_path
    assert_equal settings_path, session[:return_to_after_authenticating]

    post native_push_token_path, params: { token: "fcm-anon" }, as: :json
    assert_response :unauthorized
    assert_equal settings_path, session[:return_to_after_authenticating]
  end
end
