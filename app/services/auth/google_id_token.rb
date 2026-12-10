# frozen_string_literal: true

require "jwt"
require "net/http"
require "json"

module Auth
  # Verifies Google ID tokens from Credential Manager before Auth::GoogleSignIn.
  class GoogleIdToken
    JWKS_URI = URI("https://www.googleapis.com/oauth2/v3/certs")
    CACHE_KEY = "auth/google_id_token/jwks"
    CACHE_TTL = 1.hour
    ISSUERS = [ "accounts.google.com", "https://accounts.google.com" ].freeze
    OPEN_TIMEOUT = 3
    READ_TIMEOUT = 3

    def self.verify(token)
      new.verify(token)
    end

    def verify(token)
      raw = token.to_s
      return nil if raw.blank?

      client_id = ENV["GOOGLE_CLIENT_ID"].to_s.strip.presence
      return nil if client_id.blank?

      claims, = JWT.decode(
        raw,
        nil,
        true,
        {
          algorithms: [ "RS256" ],
          iss: ISSUERS,
          verify_iss: true,
          aud: client_id,
          verify_aud: true,
          jwks: method(:jwks_for_decode)
        }
      )

      return nil if claims["sub"].to_s.blank? || claims["email"].to_s.blank?

      claims
    rescue JWT::DecodeError, JWT::JWKError, OpenSSL::PKey::PKeyError, Timeout::Error, Errno::ECONNREFUSED, Errno::ETIMEDOUT, SocketError, JSON::ParserError => e
      Rails.logger.warn("[Auth::GoogleIdToken] #{e.class}")
      nil
    end

    # Overridable in tests so JWKS never hits the network.
    def self.fetch_jwks_json
      http = Net::HTTP.new(JWKS_URI.host, JWKS_URI.port)
      http.use_ssl = true
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT

      response = http.request(Net::HTTP::Get.new(JWKS_URI.request_uri))
      raise SocketError, "jwks_http_#{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body
    end

    private

    def jwks_for_decode(options)
      Rails.cache.delete(CACHE_KEY) if options[:invalidate]

      json = Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) do
        self.class.fetch_jwks_json
      end

      JSON.parse(json)
    end
  end
end
