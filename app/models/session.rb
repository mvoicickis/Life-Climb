# frozen_string_literal: true

class Session < ApplicationRecord
  belongs_to :user

  PRIVILEGED_TTL = 30.days
  IDLE_TTL = 365.days

  def expired?
    if privileged?
      created_at < PRIVILEGED_TTL.ago || updated_at < PRIVILEGED_TTL.ago
    else
      updated_at < IDLE_TTL.ago
    end
  end

  def cookie_ttl
    privileged? ? PRIVILEGED_TTL : IDLE_TTL
  end

  def renew_cookie?
    !privileged?
  end

  private
    def privileged?
      user.privileged_for_2fa?
    end
end
