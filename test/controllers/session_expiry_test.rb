# frozen_string_literal: true

require "test_helper"

class SessionExpiryTest < ActionDispatch::IntegrationTest
  PASSWORD = "password12345"

  test "a person who visits every 20 days is still signed in on day 100 and the cookie was renewed" do
    user = users(:one)
    post session_path, params: { email_address: user.email_address, password: PASSWORD }
    session_record = user.sessions.order(:id).last
    login_cookie = session_set_cookie_line
    assert login_cookie.present?
    login_expires = cookie_expires_at(login_cookie)
    assert login_expires.present?
    follow_redirect!

    5.times do |index|
      travel 20.days
      get settings_path
      assert_response :success, "expected to stay signed in on day #{(index + 1) * 20}"
      assert Session.exists?(session_record.id)
    end

    renewed = session_set_cookie_line
    assert renewed.present?, "expected the session cookie to be written again on a later visit"
    renewed_expires = cookie_expires_at(renewed)
    assert renewed_expires.present?
    assert_operator renewed_expires, :>, login_expires + 90.days
    assert_in_delta 365.days.from_now.to_i, renewed_expires.to_i, 2.days.to_i
  end

  test "a person away for 366 days is signed out and the session row is gone" do
    user = users(:one)
    sign_in_with_password(user)
    session_record = user.sessions.order(:id).last
    travel 366.days
    # The login cookie's signed expiry is already past, so write a fresh
    # signed cookie for the same session. The server must still refuse it.
    ActionDispatch::TestRequest.create.cookie_jar.tap do |cookie_jar|
      cookie_jar.signed[:session_id] = session_record.id
      cookies["session_id"] = cookie_jar[:session_id]
    end
    get settings_path

    assert_redirected_to new_session_path
    assert_nil Session.find_by(id: session_record.id)
  end

  test "an admin is signed out 31 days after login even with daily visits" do
    admin = users(:admin)
    sign_in_with_password(admin)

    31.times do |index|
      travel 1.day
      get admin_root_path
      if index < 29
        assert_response :success, "expected admin to stay signed in on day #{index + 1}"
      end
    end

    assert_redirected_to new_session_path
  end

  test "impersonation sets a target cookie with no expiry" do
    admin = users(:admin)
    target = users(:one)
    sign_in_with_password(admin)

    post admin_impersonations_path, params: { user_id: target.id }

    assert_redirected_to dashboard_path
    line = session_set_cookie_line
    assert line.present?
    assert_nil cookie_expires_at(line), "expected a browser-session cookie while impersonating: #{line}"
    refute_match(/max-age=/i, line)
  end

  private

  def sign_in_with_password(user)
    post session_path, params: { email_address: user.email_address, password: PASSWORD }
    follow_redirect!
  end

  def session_set_cookie_line
    raw = response.headers["Set-Cookie"]
    lines = raw.is_a?(Array) ? raw : raw.to_s.split("\n")
    lines.find { |line| line.start_with?("session_id=") }
  end

  def cookie_expires_at(line)
    match = line.to_s.match(/expires=([^;]+)/i)
    return if match.blank?

    Time.httpdate(match[1])
  rescue ArgumentError
    Time.zone.parse(match[1])
  end
end
