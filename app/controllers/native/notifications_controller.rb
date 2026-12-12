# frozen_string_literal: true

module Native
  class NotificationsController < ApplicationController
    # Older app builds follow the Yes link before they can cancel the visit.
    def enable
      redirect_to dashboard_path
    end
  end
end
