# frozen_string_literal: true

require "test_helper"

class SendWebPushJobTest < ActiveJob::TestCase
  FakeResponse = Struct.new(:body, :inspect)
  FcmResponse = Struct.new(:code, :body)

  setup do
    @user = users(:one)
    @subscription = PushSubscription.create!(
      user: @user,
      endpoint: "https://fcm.googleapis.com/fcm/send/test-endpoint",
      p256dh: "BNcRdreALRFXTkOOUHK1EtK2wtaz5Ry4YfYCA_0QTsHJQDSiUC_nNAw0QQxmlYjXz12WA0NedmzVoY_o0U0K2pU",
      auth: "tBHItJI5svbpez7KI4CCXg"
    )
    @original_payload_send = WebPush.method(:payload_send)
    @send_calls = 0
    @last_kwargs = nil

    test_case = self
    WebPush.define_singleton_method(:payload_send) do |**kwargs|
      test_case.instance_variable_set(:@last_kwargs, kwargs)
      test_case.instance_variable_set(
        :@send_calls,
        test_case.instance_variable_get(:@send_calls) + 1
      )
      true
    end
  end

  teardown do
    WebPush.define_singleton_method(:payload_send, @original_payload_send)
  end

  test "calls WebPush for each subscription" do
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "body" => "Test", "url" => "/dashboard" })

    assert_equal 1, @send_calls
    assert_equal @subscription.endpoint, @last_kwargs[:endpoint]
    assert_includes @last_kwargs[:message], "Hi"
  end

  test "success stamps last_success_at" do
    assert_nil @subscription.last_success_at
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    assert @subscription.reload.last_success_at.present?
  end

  test "destroys expired subscriptions and logs" do
    WebPush.define_singleton_method(:payload_send) do |**_kwargs|
      raise WebPush::ExpiredSubscription.new(FakeResponse.new("gone", "#<Fake 410>"), "push.example")
    end

    logs = capture_logs do
      assert_difference -> { PushSubscription.count }, -1 do
        SendWebPushJob.perform_now(@user.id, { "title" => "Hi" })
      end
    end

    assert_match(
      /\[SendWebPushJob\] expired user=#{@user.id} sub=#{@subscription.id} reason=WebPush::ExpiredSubscription/,
      logs
    )
  end

  test "destroys invalid subscriptions and logs" do
    WebPush.define_singleton_method(:payload_send) do |**_kwargs|
      raise WebPush::InvalidSubscription.new(FakeResponse.new("not found", "#<Fake 404>"), "push.example")
    end

    logs = capture_logs do
      assert_difference -> { PushSubscription.count }, -1 do
        SendWebPushJob.perform_now(@user.id, { "title" => "Hi" })
      end
    end

    assert_match(
      /\[SendWebPushJob\] expired user=#{@user.id} sub=#{@subscription.id} reason=WebPush::InvalidSubscription/,
      logs
    )
  end

  test "other errors stamp last_error fields and log" do
    WebPush.define_singleton_method(:payload_send) do |**_kwargs|
      raise StandardError, "upstream timeout"
    end

    logs = capture_logs do
      SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    end

    @subscription.reload
    assert @subscription.last_error_at.present?
    assert_equal "StandardError: upstream timeout", @subscription.last_error
    assert_match(
      /\[SendWebPushJob\] error user=#{@user.id} sub=#{@subscription.id} StandardError: upstream timeout/,
      logs
    )
  end

  test "no-ops when user is missing" do
    assert_nothing_raised do
      SendWebPushJob.perform_now(-1, { "title" => "Hi" })
    end
    assert_equal 0, @send_calls
  end

  test "does not send when vacation_paused" do
    @user.create_notification_preference!(vacation_paused: true)
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    assert_equal 0, @send_calls
  end

  test "does not send when frequency is off" do
    @user.create_notification_preference!(frequency: "off")
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    assert_equal 0, @send_calls
  end

  test "does not send win kind when win disabled" do
    @user.create_notification_preference!(win_notifications_enabled: false)
    SendWebPushJob.perform_now(@user.id, { "title" => "Win", "kind" => "win" })
    assert_equal 0, @send_calls
  end

  test "still sends test kind when win and stuck disabled" do
    @user.create_notification_preference!(
      win_notifications_enabled: false,
      stuck_notifications_enabled: false
    )
    SendWebPushJob.perform_now(@user.id, { "title" => "Test", "kind" => "test" })
    assert_equal 1, @send_calls
  end

  test "does not send during quiet hours" do
    @user.create_notification_preference!(
      time_zone: "UTC",
      quiet_hours_start: 22,
      quiet_hours_end: 7
    )

    travel_to Time.utc(2026, 8, 6, 23, 30, 0) do
      SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    end
    assert_equal 0, @send_calls
  end

  test "sends when quiet hours configured without time_zone" do
    @user.create_notification_preference!(
      time_zone: nil,
      quiet_hours_start: 0,
      quiet_hours_end: 23
    )
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    assert_equal 1, @send_calls
  end

  test "includes gentle intensity from preference in payload" do
    @user.create_notification_preference!(intensity: "gentle")
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })

    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "gentle", payload["intensity"]
  end

  test "defaults intensity to normal when no preference" do
    assert_nil @user.notification_preference
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })

    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "normal", payload["intensity"]
  end

  test "win kind replaces body from phrase bank for category" do
    @user.create_notification_preference!(intensity: "persistent")
    pool = Notifications::PhraseBank.phrases_for(kind: "win", category: "career", locale: :en)

    SendWebPushJob.perform_now(
      @user.id,
      { "title" => "Win", "body" => "caller body", "kind" => "win", "category" => "career" }
    )

    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "persistent", payload["intensity"]
    assert payload["body"].start_with?("🏔️ ")
    assert_includes pool, payload["body"].delete_prefix("🏔️ ")
  end

  test "test kind keeps generic body from payload" do
    @user.create_notification_preference!(intensity: "normal")
    SendWebPushJob.perform_now(
      @user.id,
      {
        "title" => "LifePoints",
        "body" => "Push works. Your climb reminders can reach you here.",
        "kind" => "test"
      }
    )

    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "Push works. Your climb reminders can reach you here.", payload["body"]
    assert_equal "normal", payload["intensity"]
  end

  test "payload includes signed token and action buttons" do
    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    payload = JSON.parse(@last_kwargs[:message])

    assert payload["token"].present?
    assert_equal @user, User.find_signed(payload["token"], purpose: :notification_action)
    assert_equal 2, payload["actions"].size
    assert_equal "quick_add", payload["actions"][0]["action"]
    assert payload["actions"][0]["title"].present?
  end

  test "actions use mark_done when a Today battle exists" do
    seed_climb!(@user, today_mission: "Ship it")
    assert @user.daily_todos.for_day(Date.current).exists?

    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "win", "category" => "career" })
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal %w[quick_add mark_done], payload["actions"].map { |a| a["action"] }
  end

  test "morning kind omits actions key" do
    @user.daily_todos.delete_all
    refute @user.daily_todos.for_day(Date.current).exists?

    SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "morning" })
    payload = JSON.parse(@last_kwargs[:message])
    refute payload.key?("actions")
  end

  # Phone check after deploy: open the installed PWA once (picks up SW v13), then
  # from a partner cheer Karen — she should get a heads-up with sound/vibrate. A
  # Settings test push should still look the same as before.
  test "high_five kind is visible with tag renotify vibrate and no actions" do
    @user.create_notification_preference!(intensity: "gentle")

    delivered = SendWebPushJob.perform_now(
      @user.id,
      {
        "title" => "Alex 🙌",
        "body" => "Alex high-fived your battle: Read 10 pages",
        "url" => "/dashboard",
        "kind" => "high_five",
        "tag" => "high_five",
        "icon" => "https://example.test/avatars/fox.png"
      }
    )

    assert delivered
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "Alex 🙌", payload["title"]
    assert_equal "Alex high-fived your battle: Read 10 pages", payload["body"]
    assert_equal "/dashboard", payload["url"]
    assert_equal "high_five", payload["kind"]
    assert_equal "high_five", payload["tag"]
    assert_equal true, payload["renotify"]
    assert_equal false, payload["silent"]
    assert_equal "normal", payload["intensity"]
    assert_equal [ 80, 40, 80, 40, 160 ], payload["vibrate"]
    assert_equal "https://example.test/avatars/fox.png", payload["icon"]
    assert_match(/\.png\z/, payload["icon"])
    refute payload.key?("actions")
  end

  test "admin_beta_signup has no actions and sends during quiet hours" do
    @user.create_notification_preference!(
      frequency: "off",
      time_zone: "UTC",
      quiet_hours_start: 0,
      quiet_hours_end: 23
    )

    travel_to Time.utc(2026, 8, 6, 23, 30, 0) do
      SendWebPushJob.perform_now(
        @user.id,
        {
          "title" => "New beta tester 🎉",
          "body" => "join@example.com",
          "url" => "/admin/beta_signups",
          "kind" => "admin_beta_signup",
          "tag" => "beta-signup-1"
        }
      )
    end

    assert_equal 1, @send_calls
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "join@example.com", payload["body"]
    assert_equal "admin_beta_signup", payload["kind"]
    assert_equal "/admin/beta_signups", payload["url"]
    assert_equal "beta-signup-1", payload["tag"]
    refute payload.key?("actions")
  end

  test "test kind still gets default actions and preference intensity" do
    @user.create_notification_preference!(intensity: "gentle")
    @user.daily_todos.delete_all

    SendWebPushJob.perform_now(
      @user.id,
      { "title" => "Life Climb", "body" => "Push works.", "url" => "/dashboard", "kind" => "test" }
    )
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "gentle", payload["intensity"]
    assert_equal %w[quick_add snooze], payload["actions"].map { |a| a["action"] }
    refute payload.key?("renotify")
    refute payload.key?("vibrate")
    refute payload.key?("silent")
  end

  test "high_five kind is blocked during quiet hours" do
    @user.create_notification_preference!(
      time_zone: "Europe/Berlin",
      quiet_hours_start: 22,
      quiet_hours_end: 7
    )

    travel_to Time.find_zone!("Europe/Berlin").local(2026, 11, 17, 23, 0, 0) do
      delivered = SendWebPushJob.perform_now(
        @user.id,
        { "title" => "Alex 🙌", "body" => "Cheered", "kind" => "high_five" }
      )
      refute delivered
      assert_equal 0, @send_calls
    end
  end

  test "high_five kind is blocked when frequency is off" do
    @user.create_notification_preference!(frequency: "off")

    delivered = SendWebPushJob.perform_now(
      @user.id,
      { "title" => "Alex 🙌", "body" => "Cheered", "kind" => "high_five" }
    )
    refute delivered
    assert_equal 0, @send_calls
  end

  test "high_five kind is blocked when vacation is active" do
    @user.create_notification_preference!(vacation_paused: true)

    delivered = SendWebPushJob.perform_now(
      @user.id,
      { "title" => "Alex 🙌", "body" => "Cheered", "kind" => "high_five" }
    )
    refute delivered
    assert_equal 0, @send_calls
  end

  test "evening kind sends empty actions and preserves copy" do
    delivered = SendWebPushJob.perform_now(
      @user.id,
      {
        "title" => "Get my driving license",
        "body" => "One small step before bed.",
        "kind" => "evening",
        "image" => "https://lifeclimb.app/images/push_mountain.webp"
      }
    )

    assert delivered
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "Get my driving license", payload["title"]
    assert_equal "https://lifeclimb.app/images/push_mountain.webp", payload["image"]
    assert_equal "One small step before bed.", payload["body"]
    refute payload.key?("actions")
  end

  test "morning kind preserves title and body" do
    delivered = SendWebPushJob.perform_now(
      @user.id,
      {
        "title" => "Get my driving license",
        "body" => "You wanted this. Go get it.",
        "kind" => "morning"
      }
    )

    assert delivered
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "Get my driving license", payload["title"]
    assert_equal "You wanted this. Go get it.", payload["body"]
    refute payload.key?("actions")
  end

  test "returns false when all subscriptions fail" do
    WebPush.define_singleton_method(:payload_send) do |**_kwargs|
      raise StandardError, "fail"
    end

    delivered = SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
    refute delivered
  end

  test "native token sends FCM and skips web push" do
    @user.create_notification_preference!(intensity: "gentle")
    token = create_native_token!("native-device-token-1")

    with_fcm_env do
      logs = capture_logs do
        stub_fcm do |requests|
          delivered = SendWebPushJob.perform_now(
            @user.id,
            {
              "title" => "Life Climb",
              "body" => "Push works.",
              "url" => "/dashboard",
              "kind" => "test",
              "tag" => "test-tag",
              "image" => "https://lifeclimb.app/images/push_mountain.webp"
            }
          )
          assert delivered
          assert_equal 1, requests.size
          request = requests.first
          assert_equal(
            "https://fcm.googleapis.com/v1/projects/lifeclimb-test/messages:send",
            request[:uri]
          )
          assert_equal "Bearer test-access-token", request[:authorization]
          body = JSON.parse(request[:body])
          assert_equal %w[token data android], body["message"].keys
          refute body["message"].key?("notification")
          assert_equal "HIGH", body.dig("message", "android", "priority")
          assert_equal token.token, body.dig("message", "token")
          data = body.dig("message", "data")
          assert_equal %w[title body url kind tag image intensity], data.keys
          data.each_value { |value| assert_kind_of String, value }
          assert_equal "Life Climb", data["title"]
          assert_equal "Push works.", data["body"]
          assert_equal "/dashboard", data["url"]
          assert_equal "test", data["kind"]
          assert_equal "test-tag", data["tag"]
          assert_equal "https://lifeclimb.app/images/push_mountain.webp", data["image"]
          assert_equal "gentle", data["intensity"]
          refute_includes request[:body], "actions"
          refute_includes request[:body], "quick_add"
        end
      end

      refute_includes logs, token.token
      refute_includes logs, "test-access-token"
      refute_includes logs, "service_account"
    end

    assert_equal 0, @send_calls
    assert token.reload.last_success_at.present?
  end

  test "web-only user still uses web push when FCM is configured" do
    with_fcm_env do
      stub_fcm do |requests|
        delivered = SendWebPushJob.perform_now(
          @user.id,
          { "title" => "Hi", "body" => "Test", "kind" => "test" }
        )
        assert delivered
        assert_empty requests
      end
    end

    assert_equal 1, @send_calls
    payload = JSON.parse(@last_kwargs[:message])
    assert_equal "Hi", payload["title"]
    assert payload.key?("actions")
  end

  test "destroys native token on UNREGISTERED" do
    token = create_native_token!("native-unregistered-token")
    body = fcm_error_body(status: "NOT_FOUND", error_code: "UNREGISTERED")

    with_fcm_env do
      stub_fcm(code: "404", body: body) do
        assert_difference -> { NativePushToken.count }, -1 do
          delivered = SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
          refute delivered
        end
      end
    end

    assert_equal 0, @send_calls
    assert_nil NativePushToken.find_by(id: token.id)
  end

  test "destroys native token on INVALID_ARGUMENT" do
    token = create_native_token!("native-invalid-token")
    body = fcm_error_body(status: "INVALID_ARGUMENT", error_code: "INVALID_ARGUMENT")

    with_fcm_env do
      stub_fcm(code: "400", body: body) do
        assert_difference -> { NativePushToken.count }, -1 do
          SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
        end
      end
    end

    assert_equal 0, @send_calls
    assert_nil NativePushToken.find_by(id: token.id)
  end

  test "keeps native token on 500 and stores the error" do
    token = create_native_token!("native-keep-token")
    body = fcm_error_body(status: "INTERNAL", error_code: "INTERNAL")

    with_fcm_env do
      logs = capture_logs do
        stub_fcm(code: "500", body: body) do
          delivered = SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
          refute delivered
        end
      end
      refute_includes logs, token.token
      refute_includes logs, "test-access-token"
    end

    token.reload
    assert token.last_error_at.present?
    assert_includes token.last_error, "500"
    refute_includes token.last_error, token.token
    assert_nil token.last_success_at
    assert_equal 0, @send_calls
  end

  test "keeps native token on 400 that is not INVALID_ARGUMENT" do
    token = create_native_token!("native-bad-payload-token")
    body = fcm_error_body(status: "FAILED_PRECONDITION", error_code: "FAILED_PRECONDITION")

    with_fcm_env do
      stub_fcm(code: "400", body: body) do
        delivered = SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "kind" => "test" })
        refute delivered
      end
    end

    token.reload
    assert_includes token.last_error, "400"
    refute_includes token.last_error, "INVALID_ARGUMENT"
    assert_equal 0, @send_calls
  end

  test "missing FCM env falls back to web push and logs once" do
    token = create_native_token!("native-fallback-token")

    without_fcm_env do
      logs = capture_logs do
        stub_fcm do |requests|
          2.times do
            SendWebPushJob.perform_now(@user.id, { "title" => "Hi", "body" => "Test", "kind" => "test" })
          end
          assert_empty requests
        end
      end
      assert_equal 1, logs.scan("falling back to web push").size
      refute_includes logs, token.token
      refute_includes logs, "service_account"
    end

    assert_equal 2, @send_calls
    assert token.reload.persisted?
  end

  private

  def capture_logs
    io = StringIO.new
    previous = Rails.logger
    Rails.logger = Logger.new(io)
    yield
    io.string
  ensure
    Rails.logger = previous
  end

  def create_native_token!(value)
    @user.native_push_tokens.create!(token: value, platform: "android")
  end

  def fcm_error_body(status:, error_code:)
    {
      "error" => {
        "status" => status,
        "details" => [
          {
            "@type" => "type.googleapis.com/google.firebase.fcm.v1.FcmError",
            "errorCode" => error_code
          }
        ]
      }
    }.to_json
  end

  def with_fcm_env(&block)
    swap_fcm_env(
      "FCM_SERVICE_ACCOUNT_JSON" => '{"type":"service_account"}',
      "FCM_PROJECT_ID" => "lifeclimb-test",
      &block
    )
  end

  def without_fcm_env(&block)
    swap_fcm_env(
      "FCM_SERVICE_ACCOUNT_JSON" => nil,
      "FCM_PROJECT_ID" => nil,
      &block
    )
  end

  def swap_fcm_env(values)
    previous = values.keys.to_h { |key| [ key, ENV[key] ] }
    values.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
    Notifications::FcmSender.reset_cache!
    yield
  ensure
    previous&.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
    Notifications::FcmSender.reset_cache!
  end

  def stub_fcm(code: "200", body: "{}")
    sender = Notifications::FcmSender
    original_http = sender.method(:perform_http)
    original_token = sender.method(:access_token)
    requests = []
    response = FcmResponse.new(code, body)
    sender.define_singleton_method(:access_token) { "test-access-token" }
    sender.define_singleton_method(:perform_http) do |uri, request|
      requests << {
        uri: uri.to_s,
        body: request.body,
        authorization: request["Authorization"]
      }
      response
    end
    yield requests
  ensure
    sender.define_singleton_method(:perform_http, original_http)
    sender.define_singleton_method(:access_token, original_token)
  end
end
