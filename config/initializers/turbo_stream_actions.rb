# frozen_string_literal: true

module TurboStreamActionsHelper
  def open_trail_camp(camp_id)
    turbo_stream_action_tag :open_trail_camp, target: "mountain-trail", "camp-id": camp_id
  end

  # A new camp: its tent falls on the mountain (lib/camp_landing).
  def land_trail_camp(camp_id)
    turbo_stream_action_tag :land_trail_camp, target: "mountain-trail", "camp-id": camp_id
  end

  # A deleted camp: its tent packs up (lib/camp_packing), then the streams in the block change the mountain.
  def pack_trail_camp(camp_id, &block)
    turbo_stream_action_tag :pack_trail_camp, target: "mountain-trail", camp_id: camp_id, template: @view_context.capture(&block)
  end

  # A finished camp: its flag goes up (lib/camp_finish), then the streams in the block change the mountain.
  def finish_trail_camp(camp_id, words:, sign:, &block)
    turbo_stream_action_tag :finish_trail_camp, target: "mountain-trail", camp_id: camp_id, words: words, sign: sign,
                                                template: @view_context.capture(&block)
  end

  # The tent on the mountain after a win, an undo or a new battle (trail_stars_controller).
  def refresh_trail_tent(camp_id, won:, done:, total:, &block)
    turbo_stream_action_tag :refresh_trail_tent, target: "trail-camp-#{camp_id}", won: won, done: done, total: total,
                                                 template: @view_context.capture(&block)
  end

  def update_mountain_trail_root(summit_reached:, dormant:, summit_glow:, climb_frac:, trail_energy:)
    turbo_stream_action_tag :update_mountain_trail_root,
                            target: "mountain-trail",
                            summit_reached: summit_reached ? "true" : "false",
                            dormant: dormant ? "true" : "false",
                            summit_glow: summit_glow.to_s,
                            climb_frac: climb_frac.to_s,
                            trail_energy: trail_energy.to_s
  end
end

Turbo::Streams::TagBuilder.prepend(TurboStreamActionsHelper)
