# frozen_string_literal: true

require "digest"

module Auth
  # Binds a native Google ID token to the Rails session that rendered login or signup.
  class GoogleNativeNonce
    KEY = "google_native_nonce"

    def self.issue(session)
      current = entry(session)
      return current["v"] if current && current["v"].present? && current["exp"].to_i > Time.now.to_i

      value = SecureRandom.urlsafe_base64(32, padding: false)
      session[KEY] = { "v" => value, "exp" => 10.minutes.from_now.to_i }
      value
    end

    def self.consume(session, claim)
      nonce = claim.to_s
      return :missing if nonce.blank?

      current = entry(session)
      return :rejected unless current && current["v"].present? && current["exp"].to_i > Time.now.to_i

      expected = Digest::SHA256.hexdigest(current["v"].to_s)
      actual = Digest::SHA256.hexdigest(nonce)
      return :mismatch unless ActiveSupport::SecurityUtils.secure_compare(expected, actual)

      session.delete(KEY)
      :ok
    end

    def self.entry(session)
      value = session[KEY]
      value.is_a?(Hash) ? value : nil
    end
    private_class_method :entry
  end
end
