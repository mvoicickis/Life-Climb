# frozen_string_literal: true

require "json"
require "net/http"
require "stringio"
require "googleauth"

module Notifications
  # Data-only Firebase Cloud Messaging send for one native device token.
  #
  # Env:
  #   FCM_SERVICE_ACCOUNT_JSON — service account key JSON
  #   FCM_PROJECT_ID — Firebase project id
  #
  # The access token is cached in this process and refreshed one minute before
  # it expires. Device tokens, access tokens, and the service-account JSON are
  # never written to the log.
  class FcmSender
    SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
    REFRESH_LEEWAY = 60.seconds
    DATA_KEYS = %w[title body url kind tag image intensity].freeze
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 10
    MUTEX = Mutex.new

    class NotConfigured < StandardError; end
    class TokenError < StandardError; end

    class Result
      attr_reader :code, :status, :error_code, :network_error

      def initialize(code: nil, status: nil, error_code: nil, network_error: nil)
        @code = code
        @status = status
        @error_code = error_code
        @network_error = network_error
      end

      def ok?
        network_error.blank? && code.to_i.between?(200, 299)
      end

      # 404 / UNREGISTERED and 400 / INVALID_ARGUMENT are dead device tokens.
      # 429 and 5xx keep the row so a blip does not drop the device.
      def drop_token?
        return false if ok? || network_error.present?
        return true if code == 404 || error_code == "UNREGISTERED" || status == "UNREGISTERED"

        code == 400 && (error_code == "INVALID_ARGUMENT" || status == "INVALID_ARGUMENT")
      end

      def summary
        return network_error if network_error.present?

        [ "HTTP #{code}", status, error_code ].compact_blank.uniq.join(" ")
      end
    end

    class << self
      def configured?
        service_account_json.present? && project_id.present?
      end

      def deliver(device_token:, message:)
        raise NotConfigured, "FCM env missing" unless configured?

        response = post(device_token.to_s, data_for(message))
        parse_response(response)
      rescue NotConfigured
        raise
      rescue StandardError => e
        Rails.logger.warn("[FcmSender] send failed (#{e.class})")
        Result.new(network_error: e.class.name)
      end

      def log_missing_env_once
        return if @missing_env_logged

        MUTEX.synchronize do
          return if @missing_env_logged

          @missing_env_logged = true
        end

        Rails.logger.warn("[FcmSender] FCM env missing; falling back to web push")
      end

      def reset_cache!
        MUTEX.synchronize do
          @access_token = nil
          @access_token_expires_at = nil
          @missing_env_logged = false
        end
      end

      private

      def post(device_token, data)
        uri = messages_uri
        request = Net::HTTP::Post.new(uri)
        request["Authorization"] = "Bearer #{access_token}"
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(
          message: {
            token: device_token,
            data: data,
            android: { priority: "HIGH" }
          }
        )
        perform_http(uri, request)
      end

      def perform_http(uri, request)
        if Rails.env.test?
          raise "FCM HTTP is disabled in the test suite"
        end

        Net::HTTP.start(
          uri.host,
          uri.port,
          use_ssl: true,
          open_timeout: OPEN_TIMEOUT,
          read_timeout: READ_TIMEOUT
        ) do |http|
          http.request(request)
        end
      end

      def messages_uri
        project = URI.encode_www_form_component(project_id)
        URI.parse("https://fcm.googleapis.com/v1/projects/#{project}/messages:send")
      end

      def data_for(message)
        raw = message.respond_to?(:stringify_keys) ? message.stringify_keys : {}
        DATA_KEYS.index_with { |key| raw[key].to_s }
      end

      def parse_response(response)
        Result.new(code: response.code.to_i, **error_parts(response.body.to_s))
      end

      def error_parts(body)
        return { status: nil, error_code: nil } if body.blank?

        parsed = JSON.parse(body)
        error = parsed["error"]
        return { status: nil, error_code: nil } unless error.is_a?(Hash)

        error_code = Array(error["details"]).filter_map { |detail|
          next unless detail.is_a?(Hash)

          detail["errorCode"].to_s.presence
        }.first

        { status: error["status"].to_s.presence, error_code: error_code }
      rescue JSON::ParserError
        { status: nil, error_code: nil }
      end

      def access_token
        MUTEX.synchronize do
          if fresh_token?
            @access_token
          else
            token, expires_at = request_access_token
            @access_token = token
            @access_token_expires_at = expires_at
            token
          end
        end
      end

      def fresh_token?
        @access_token.present? &&
          @access_token_expires_at.present? &&
          Time.current < (@access_token_expires_at - REFRESH_LEEWAY)
      end

      def request_access_token
        credentials = Google::Auth::ServiceAccountCredentials.make_creds(
          json_key_io: StringIO.new(service_account_json),
          scope: SCOPE
        )
        info = credentials.fetch_access_token!
        token = info.is_a?(Hash) ? info["access_token"].to_s : ""
        raise TokenError if token.blank?

        expires_at = credentials.expires_at
        if expires_at.blank?
          seconds = info["expires_in"].to_i
          seconds = 3600 if seconds <= 0
          expires_at = Time.current + seconds
        end

        [ token, expires_at ]
      rescue TokenError
        raise
      rescue StandardError => e
        Rails.logger.warn("[FcmSender] access token request failed (#{e.class})")
        raise TokenError
      end

      def service_account_json
        ENV["FCM_SERVICE_ACCOUNT_JSON"].to_s
      end

      def project_id
        ENV["FCM_PROJECT_ID"].to_s.strip
      end
    end
  end
end
