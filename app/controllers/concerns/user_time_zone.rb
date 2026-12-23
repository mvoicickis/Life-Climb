# frozen_string_literal: true

# Runs every signed-in request on the climber's own clock, so "today"
# (Date.current) is their day and not the UTC day. Admin pages stay on UTC,
# because they count all climbers together. No saved time zone means UTC.
module UserTimeZone
  extend ActiveSupport::Concern

  included do
    around_action :use_user_time_zone
  end

  private

  def use_user_time_zone(&action)
    zone = user_time_zone
    return yield if zone.nil?

    Time.use_zone(zone, &action)
  end

  def user_time_zone
    return if controller_path.start_with?("admin")
    return unless authenticated?

    name = current_user&.notification_preference&.time_zone
    Time.find_zone(name) if name.present?
  end
end
