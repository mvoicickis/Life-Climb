# frozen_string_literal: true

module ClimbTogether
  module HighFives
    # Cheer the active partner back. No battle, no todo, nothing marked done.
    class CheerBack
      def self.call(from:)
        new(from: from).call
      end

      def initialize(from:)
        @from = from
      end

      def call
        partner = PartnerFor.call(user: @from)
        return :no_partner if partner.blank?

        zone_name = Battles::WinsOnLocalDate.time_zone_for(partner)
        on = Battles::WinsOnLocalDate.local_today_for(partner)
        return :already if cheered_today?(partner, on, zone_name)

        outcome = :sent
        ActiveRecord::Base.transaction do
          @from.lock!
          if cheered_today?(partner, on, zone_name)
            outcome = :already
            raise ActiveRecord::Rollback
          end

          HighFive.create!(
            from_user: @from,
            to_user: partner,
            strategy_goal: nil,
            daily_todo: nil
          )
          enqueue_push!(partner)
        end
        outcome
      rescue ActiveRecord::RecordInvalid => e
        raise unless already_today_error?(e)

        :already
      end

      private

      def cheered_today?(partner, on, zone_name)
        HighFive.exists_for_partner_day?(
          from_user: @from,
          to_user: partner,
          on: on,
          time_zone: zone_name
        )
      end

      def already_today_error?(error)
        error.record.errors[:base].any? { |message| message.to_s.include?("already") }
      end

      def enqueue_push!(to)
        payload = {
          "title" => I18n.t("notifications.high_five_back_push.title", name: @from.display_name),
          "body" => I18n.t("notifications.high_five_back_push.body"),
          "url" => "/dashboard",
          "kind" => "high_five",
          "tag" => "high_five"
        }
        icon = Notifications::PushIconUrl.for(user: @from)
        payload["icon"] = icon if icon.present?

        SendWebPushJob.perform_later(to.id, payload)
      rescue StandardError => e
        Rails.logger.warn(
          "[ClimbTogether::HighFives::CheerBack] push enqueue failed " \
          "from=#{@from.id} to=#{to.id} #{e.class}: #{e.message}"
        )
      end
    end
  end
end
