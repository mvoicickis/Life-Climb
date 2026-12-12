# frozen_string_literal: true

class SendWebPushJob < ApplicationJob
  queue_as :default

  HIGH_FIVE_VIBRATE = [ 80, 40, 80, 40, 160 ].freeze
  NO_ACTIONS_KINDS = %w[morning evening high_five admin_beta_signup].freeze
  GATE_EXEMPT_KINDS = %w[admin_beta_signup].freeze

  # payload: { "title" => "...", "body" => "...", "url" => "/dashboard", "kind" => "test" }
  # Returns true when at least one subscription received the push.
  def perform(user_id, payload)
    user = User.find_by(id: user_id)
    return false unless user

    message = payload.is_a?(Hash) ? payload.deep_stringify_keys : {}
    kind = message["kind"].to_s
    unless kind.in?(GATE_EXEMPT_KINDS)
      gate = NotificationGate.allow?(user: user, kind: kind)
      unless gate.allowed?
        Rails.logger.info(
          "[NotificationGate] skip user=#{user.id} kind=#{kind.inspect} reason=#{gate.reason}"
        )
        return false
      end
    end

    enrich_message!(user, message)

    native_tokens = user.native_push_tokens.to_a
    if native_tokens.any?
      if Notifications::FcmSender.configured?
        return deliver_native(native_tokens, message)
      end

      Notifications::FcmSender.log_missing_env_once
    end

    json = message.to_json
    delivered = false

    user.push_subscriptions.find_each do |subscription|
      delivered = true if send_to(subscription, json)
    end

    delivered
  end

  private

  def enrich_message!(user, message)
    preference = user.notification_preference
    kind = message["kind"].to_s

    message["intensity"] =
      if kind == "high_five"
        "normal"
      else
        preference&.intensity.presence || "normal"
      end

    unless kind.in?(NO_ACTIONS_KINDS)
      if Notifications::PhraseBank::TRIGGERS.include?(kind)
        category = Onboarding::Categories.resolve_for(user: user, explicit: message["category"])
        locale = :en
        message["body"] = Notifications::PhraseBank.body_for(
          kind: kind,
          category: category,
          locale: locale
        )
      end
    end

    message["token"] = user.signed_id(purpose: :notification_action, expires_in: 30.days)

    if kind.in?(%w[morning evening]) && message["icon"].blank?
      icon = Notifications::PushIconUrl.for(user: user)
      message["icon"] = icon if icon.present?
    end

    # Never send actions: [] — omit the key so the SW does not pass an empty array.
    message.delete("actions")

    if kind == "high_five"
      message["silent"] = false
      message["vibrate"] = HIGH_FIVE_VIBRATE.dup
      message["renotify"] = true
      message["tag"] = message["tag"].presence || "high_five"
      return
    end

    return if kind.in?(NO_ACTIONS_KINDS)

    I18n.with_locale(:en) do
      action_day = morning_action_day(user, kind)
      has_battle = user.daily_todos.for_day(action_day).exists?
      second_action =
        if has_battle
          { "action" => "mark_done", "title" => I18n.t("notifications.actions.mark_done") }
        else
          { "action" => "snooze", "title" => I18n.t("notifications.actions.snooze") }
        end

      message["actions"] = [
        { "action" => "quick_add", "title" => I18n.t("notifications.actions.quick_add") },
        second_action
      ]
    end
  end

  def morning_action_day(user, kind)
    return Date.current unless kind == "morning"

    zone = user.notification_preference&.time_zone
    return Date.current if zone.blank?

    Time.current.in_time_zone(zone).to_date
  rescue ArgumentError, TZInfo::InvalidTimezoneIdentifier
    Date.current
  end

  def deliver_native(tokens, message)
    delivered = false
    tokens.each do |record|
      delivered = true if send_native(record, message)
    end
    delivered
  end

  def send_native(record, message)
    result = Notifications::FcmSender.deliver(device_token: record.token, message: message)
    if result.ok?
      record.update_columns(last_success_at: Time.current)
      return true
    end

    if result.drop_token?
      Rails.logger.info(
        "[SendWebPushJob] native expired user=#{record.user_id} token_id=#{record.id} #{result.summary}"
      )
      record.destroy
      return false
    end

    stamp_native_error(record, result.summary)
    false
  rescue StandardError => e
    stamp_native_error(record, e.class.name)
    false
  end

  def stamp_native_error(record, summary)
    short = summary.to_s.truncate(180)
    record.update_columns(
      last_error_at: Time.current,
      last_error: short.truncate(255)
    )
    Rails.logger.warn(
      "[SendWebPushJob] native error user=#{record.user_id} token_id=#{record.id} #{short}"
    )
  end

  def send_to(subscription, message)
    WebPush.payload_send(
      message: message,
      endpoint: subscription.endpoint,
      p256dh: subscription.p256dh,
      auth: subscription.auth,
      vapid: {
        subject: VapidConfig.subject,
        public_key: VapidConfig.public_key,
        private_key: VapidConfig.private_key
      }
    )
    subscription.update_columns(last_success_at: Time.current)
    true
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription => e
    Rails.logger.info(
      "[SendWebPushJob] expired user=#{subscription.user_id} sub=#{subscription.id} reason=#{e.class}"
    )
    subscription.destroy
    false
  rescue StandardError => e
    short = e.message.to_s.truncate(180)
    subscription.update_columns(
      last_error_at: Time.current,
      last_error: "#{e.class}: #{short}".truncate(255)
    )
    Rails.logger.warn(
      "[SendWebPushJob] error user=#{subscription.user_id} sub=#{subscription.id} #{e.class}: #{short}"
    )
    false
  end
end
