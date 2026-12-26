# frozen_string_literal: true

# Places path projects on the Mountain V4 photo trail.
# Coordinates are fractions: x across the canvas, y down from the peak.
module MountainTrailHelper
  # Traced path on the default 1024×1536 day/night mountain photos (yFrac, xFrac).
  TRAIL_CURVE = [
    [ 0.248, 0.555 ],
    [ 0.286, 0.526 ],
    [ 0.311, 0.593 ],
    [ 0.342, 0.548 ],
    [ 0.366, 0.607 ],
    [ 0.398, 0.544 ],
    [ 0.433, 0.577 ],
    [ 0.471, 0.478 ],
    [ 0.502, 0.578 ],
    [ 0.547, 0.455 ],
    [ 0.590, 0.595 ],
    [ 0.645, 0.475 ],
    [ 0.690, 0.608 ],
    [ 0.756, 0.499 ],
    [ 0.805, 0.617 ],
    [ 0.893, 0.431 ],
    [ 0.990, 0.523 ]
  ].freeze

  TRAIL_Y_MIN = 0.26
  TRAIL_Y_MAX = 0.93
  # Four peg positions on the map, one per visible camp on custom photos.
  MAP_LAYOUT_SLOTS = 4
  # Built-in day/night art — tent centre (x), base (y), width as fraction of frame width.
  BUILTIN_TENT_SLOTS = [
    { x: 0.426, y: 0.885, width: 0.248 },
    { x: 0.480, y: 0.6467, width: 0.195 },
    { x: 0.478, y: 0.470, width: 0.143 }
  ].freeze
  BUILTIN_TENT_WIDTH_REF = 0.25
  TENT_CSS_HEIGHT_OVER_WIDTH = 24.0 / 28.0
  MAP_CAMP_RING_R = 27
  MAP_CAMP_RING_SIZE_PX = 62
  PICKER_FILL_VAR = {
    "green" => "var(--lp-picker-green)",
    "amber" => "var(--lp-picker-amber)",
    "purple" => "var(--lp-picker-purple)",
    "blue" => "var(--lp-picker-blue)"
  }.freeze
  # Default photo summit tip (mountain_trail_day.webp).
  PEAK_X = 0.542
  PEAK_Y = 0.208

  BUILTIN_DAY_PHOTO = "mountain_trail_day.webp"
  BUILTIN_NIGHT_PHOTO = "mountain_trail_night.webp"

  # Mountain page art: Karen's campfire view. Onboarding still uses the BUILTIN_* photo above.
  MAP_DAY_PHOTO = "mountain_trail_day_v2.webp"
  MAP_NIGHT_PHOTO = "mountain_trail_night_v2.webp"
  MAP_PEAK_X = 0.500
  MAP_PEAK_Y = 0.131
  # Taller than the old art, so her painted map shows in front of the campfire.
  MAP_PHOTO_WIDTH = 1080
  MAP_PHOTO_HEIGHT = 1830
  # Tent centre (x), base (y), width as fraction of frame width, bottom camp first.
  MAP_TENT_SLOTS = [
    { x: 0.530, y: 0.587, width: 0.220 },
    { x: 0.415, y: 0.464, width: 0.200 },
    { x: 0.550, y: 0.340, width: 0.180 },
    { x: 0.509, y: 0.241, width: 0.165 }
  ].freeze

  # Frame of people's own mountain photo, and of the old art.
  MAP_ASPECT_WIDTH = 1024
  MAP_ASPECT_HEIGHT = 1536
  MAP_ZOOM = 1.0
  # Tent caption under camp markers — two lines; long names still truncate in Ruby.
  CAMP_TENT_TITLE_LIMIT = 24
  HUD_PLAN_TITLE_LIMIT = 24

  ACCENT_HEX = {
    "teal" => "#0f9488",
    "coral" => "#e8590c",
    "amber" => "#f1a208",
    "purple" => "#7c3aed",
    "blue" => "#4c6ef5",
    "green" => "#12a150",
    "pink" => "#d6336c",
    "gray" => "#57534e"
  }.freeze

  PICKER_FROM_TAGGED = {
    "green" => "green",
    "amber" => "amber",
    "purple" => "purple",
    "blue" => "blue",
    "teal" => "blue",
    "coral" => "amber",
    "pink" => "purple",
    "gray" => "green"
  }.freeze
  PICKER_DEFAULT = "green"

  # Fixed star map from MountainV4 mockup: [x%, y%, opacity].
  MOUNTAIN_STARS = [
    [ 8, 10, 0.9 ], [ 15, 25, 0.6 ], [ 22, 8, 0.8 ], [ 30, 30, 0.5 ], [ 38, 14, 0.7 ],
    [ 45, 26, 0.55 ], [ 52, 9, 0.85 ], [ 60, 22, 0.6 ], [ 68, 12, 0.75 ], [ 76, 28, 0.5 ],
    [ 83, 16, 0.8 ], [ 90, 9, 0.65 ], [ 12, 35, 0.4 ], [ 70, 35, 0.45 ], [ 50, 4, 0.9 ],
    [ 25, 4, 0.7 ], [ 85, 4, 0.55 ], [ 5, 20, 0.5 ], [ 95, 20, 0.45 ]
  ].freeze

  # Mockup BASE_YFRAC — base camp + Today card sit on the photo near the trail foot.
  BASE_YFRAC = 0.95
  FOOT_BASE_Y = 0.94
  FOOT_TOP_Y = 0.28
  SIGN_MIN_GAP = 0.09
  SIGN_FLOOR_Y = 0.72
  PEAK_BAND_Y = 0.26
  # Place-mode tap range (mockup) — wider than the auto-layout trail band.
  PLACE_X_MIN = 0.03
  PLACE_X_MAX = 0.97
  PLACE_Y_MIN = 0.03
  PLACE_Y_MAX = 0.985

  PLANT_ICON_STARTERS = [
    { icon: "💪", key: "strong", color: "#e8590c" },
    { icon: "📖", key: "read", color: "#4c6ef5" },
    { icon: "💰", key: "save", color: "#0f9488" },
    { icon: "😴", key: "sleep", color: "#7950f2" },
    { icon: "🥗", key: "eat", color: "#22c55e" },
    { icon: "🗣", key: "language", color: "#e64980" },
    { icon: "🧹", key: "habit", color: "#f1a208" }
  ].freeze

  def mountain_trail_project_accent(project)
    project&.trail_accent_hex || mountain_trail_accent(project&.tagged_color_key)
  end

  # Maps stored tag (or nil) to one of StrategyGoal::PICKER_COLOR_KEYS for UI and tents.
  def mountain_trail_picker_color_key(tagged_key)
    key = tagged_key.to_s.presence
    return PICKER_DEFAULT if key.blank?

    PICKER_FROM_TAGGED.fetch(key, PICKER_DEFAULT)
  end

  def mountain_trail_picker_fill(project_or_tag)
    key = picker_key_for_fill(project_or_tag)
    PICKER_FILL_VAR.fetch(key)
  end

  # Karen's tent in the camp's colour.
  def mountain_trail_tent_image_path(project_or_tag)
    image_path("camp_tent_#{picker_key_for_fill(project_or_tag)}.webp")
  end

  def picker_key_for_fill(project_or_tag)
    tagged = project_or_tag.is_a?(StrategyGoal) ? project_or_tag.tagged_color_key : project_or_tag
    mountain_trail_picker_color_key(tagged)
  end

  def mountain_trail_map_ring_stroke_px(camp_scale)
    [ 2.0, 4.0 * camp_scale.to_f ].max.round(2)
  end

  def mountain_trail_camp_ring_svg(progress_ratio)
    ratio = progress_ratio.to_f.clamp(0.0, 1.0)
    ring_c = (2 * Math::PI * MAP_CAMP_RING_R).round(2)
    offset = (ring_c * (1 - ratio)).round(2)
    fg = if ratio.positive?
      <<~SVG.squish
        <circle class="lp-trail-camp__ring-fg" cx="31" cy="31" r="#{MAP_CAMP_RING_R}"
          stroke-dasharray="#{ring_c}" stroke-dashoffset="#{offset}" transform="rotate(-90 31 31)"></circle>
      SVG
    else
      ""
    end
    <<~SVG.squish
      <svg class="lp-trail-camp__ring" viewBox="0 0 62 62" aria-hidden="true">
        <circle class="lp-trail-camp__ring-bg" cx="31" cy="31" r="#{MAP_CAMP_RING_R}"></circle>
        #{fg}
      </svg>
    SVG
      .html_safe
  end

  def mountain_trail_custom_photo?(journey)
    journey&.mountain_photo&.attached?
  end

  # Photo-fraction summit for the goal ribbon. Nil on custom photos (plaque stays in HUD).
  def mountain_trail_summit_anchor(goal:, journey:)
    return nil if goal.blank?
    return nil if mountain_trail_custom_photo?(journey)

    { x: MAP_PEAK_X, y: MAP_PEAK_Y }
  end

  # Width / height of the mountain frame, for CSS aspect-ratio.
  def mountain_trail_map_aspect(journey)
    return "#{MAP_ASPECT_WIDTH} / #{MAP_ASPECT_HEIGHT}" if mountain_trail_custom_photo?(journey)

    "#{MAP_PHOTO_WIDTH} / #{MAP_PHOTO_HEIGHT}"
  end

  def mountain_trail_photo_url(journey)
    if journey&.mountain_photo&.attached?
      url_for(journey.mountain_photo.variant(resize_to_limit: [ 1200, 1800 ]))
    else
      image_path(MAP_DAY_PHOTO)
    end
  rescue StandardError
    if journey&.mountain_photo&.attached?
      url_for(journey.mountain_photo)
    else
      image_path(MAP_DAY_PHOTO)
    end
  end

  def mountain_trail_night_photo_url(journey)
    return nil if mountain_trail_custom_photo?(journey)

    image_path(MAP_NIGHT_PHOTO)
  end

  # true = day, false = night, nil = unknown (use browser clock on first paint).
  def mountain_trail_daytime?(user:, at: Time.current)
    zone = user&.notification_preference&.time_zone
    return nil if zone.blank?

    local = at.in_time_zone(zone)
    hrs = local.hour + (local.min / 60.0)
    hrs >= 6 && hrs < 18
  end

  def mountain_trail_all_projects(trail)
    strategy_climb_path_nodes(trail).filter_map(&:record).reject(&:holding?)
  end

  def mountain_trail_projects(trail)
    mountain_trail_all_projects(trail).reject(&:completed?)
  end

  # Drawn on the photo, the lowest first: flags of finished camps, then tents of open camps.
  def mountain_trail_map_nodes(trail)
    Array(trail&.visible_nodes)
  end

  def mountain_trail_map_tents(trail)
    mountain_trail_map_nodes(trail).reject { |node| node.state == :done }
  end

  # Uncleared plan camps after the current node (map sign label).
  def mountain_trail_map_camps_ahead_count(trail)
    nodes = Array(trail&.nodes)
    return 0 if nodes.empty?

    current_idx = nodes.index { |node| node.state == :current }
    return 0 if current_idx.nil?

    nodes[(current_idx + 1)..].count { |node| node.state != :done }
  end

  # One bright tent on the mountain: the camp of the "Next" card. All other camps stay small and quiet.
  def mountain_trail_bright_camp_id(plan, trail)
    shown = mountain_trail_map_tents(trail).map(&:id)
    return if shown.empty?

    card = mountain_trail_dock_card(projects: mountain_trail_open_camps(plan))
    next_camp = card[:camp_id] || mountain_trail_next_camp(mountain_trail_projects(trail))&.id
    shown.include?(next_camp) ? next_camp : shown.first
  end

  # The number on the "Camps" sign: camps still to go, only when they don't all fit on the trail.
  def mountain_trail_camps_to_go(trail)
    open = mountain_trail_projects(trail).size
    open if open > mountain_trail_map_tents(trail).size
  end

  # Finished plan camps (same count as mountain_trail_camps_done on all_projects).
  def mountain_trail_map_camps_finished_count(trail)
    mountain_trail_camps_done(mountain_trail_all_projects(trail))
  end

  # Distance scale for custom-photo map tents (base = 1.0, peak-side floored at 0.75).
  def mountain_trail_map_peg_scale(node, visible_nodes, builtin_map: false)
    return 1.0 if builtin_map

    y = mountain_trail_map_layout_slot(node, visible_nodes, builtin_map: false)[:y].to_f
    t = ((y - TRAIL_Y_MIN) / (TRAIL_Y_MAX - TRAIL_Y_MIN)).clamp(0.0, 1.0)
    (0.75 + (0.25 * t)).round(3)
  end

  def mountain_trail_map_tent_width_frac(node, visible_nodes, builtin_map:)
    layout = mountain_trail_map_layout_slot(node, visible_nodes, builtin_map: builtin_map)
    if builtin_map
      layout[:width_frac].to_f
    else
      scale = mountain_trail_map_peg_scale(node, visible_nodes, builtin_map: false)
      (BUILTIN_TENT_WIDTH_REF * scale).round(4)
    end
  end

  def mountain_trail_map_tent_scale(node, visible_nodes, builtin_map:)
    width = mountain_trail_map_tent_width_frac(node, visible_nodes, builtin_map: builtin_map)
    (width / BUILTIN_TENT_WIDTH_REF).round(4)
  end

  # Map tent image height as a fraction of map width (matches 100cqw × width_frac layout).
  def mountain_trail_map_tent_height_frac(node, visible_nodes, builtin_map:)
    mountain_trail_map_tent_width_frac(node, visible_nodes, builtin_map: builtin_map) * TENT_CSS_HEIGHT_OVER_WIDTH
  end

  # Caption width in rem — 9rem default, narrowed near map edges so labels stay on the photo.
  def mountain_trail_map_caption_max_rem(x_frac)
    x = x_frac.to_f.clamp(0.0, 1.0)
    side = [ x, 1.0 - x ].min
    edge_limited = (2 * side * 22.5 - 0.75).round(2)
    [ 9.0, edge_limited ].min.clamp(5.0, 9.0)
  end

  # Map visible camps onto the lower slots of a fixed four-peg ladder (ignore stored trail_x/y).
  # Climb order: first node = base (high y); slot index 0 is peak-side (low y), so reverse.
  # Onboarding intro art (builtin day photo) — same peg positions as the Mountain map.
  def mountain_trail_intro_camp_positions(count = 3)
    BUILTIN_TENT_SLOTS.first(count).map do |slot|
      x = slot[:x].to_f
      y = slot[:y].to_f
      {
        x: x.round(4),
        y: y.round(4),
        left: (x * 100).round(4),
        top: (y * 100).round(4)
      }
    end
  end

  def mountain_trail_map_layout_slot(node, visible_nodes, builtin_map: false)
    nodes = Array(visible_nodes)
    index = nodes.index { |candidate| candidate.id == node.id } || 0

    if builtin_map
      slot = MAP_TENT_SLOTS[index] || MAP_TENT_SLOTS.last
      {
        x: slot[:x].to_f.round(4),
        y: slot[:y].to_f.round(4),
        width_frac: slot[:width].to_f
      }
    else
      slot_index = MAP_LAYOUT_SLOTS - 1 - index
      slot = AutoSlot.call(index: slot_index, total: MAP_LAYOUT_SLOTS)
      {
        x: slot[:trail_x].to_f.round(4),
        y: slot[:trail_y].to_f.round(4)
      }
    end
  end

  # Shared auto-layout so show-pin and create use the same slot as the renderer.
  module AutoSlot
    module_function

    def call(index:, total:)
      y = y_for(index, total)
      { trail_x: x_for(y), trail_y: y }
    end

    def y_for(index, total)
      return 0.58 if total <= 0

      t = total == 1 ? 0.5 : index.to_f / (total - 1)
      (TRAIL_Y_MIN + t * (TRAIL_Y_MAX - TRAIL_Y_MIN)).clamp(TRAIL_Y_MIN, TRAIL_Y_MAX)
    end

    def x_for(y_frac)
      curve = TRAIL_CURVE
      return curve.first[1] if y_frac <= curve.first[0]
      return curve.last[1] if y_frac >= curve.last[0]

      (0...(curve.length - 1)).each do |i|
        y0, x0 = curve[i]
        y1, x1 = curve[i + 1]
        next unless y_frac >= y0 && y_frac <= y1

        k = (y_frac - y0) / (y1 - y0)
        return x0 + k * (x1 - x0)
      end

      0.5
    end

    # y on TRAIL_CURVE where the path crosses x_frac (between two slot y values).
    def y_for_x(x_frac, between: nil, prefer_y: nil)
      x = x_frac.to_f
      low, high = Array(between).map(&:to_f)
      low, high = high, low if low && high && low > high
      hits = []

      (0...(TRAIL_CURVE.length - 1)).each do |i|
        y0, x0 = TRAIL_CURVE[i]
        y1, x1 = TRAIL_CURVE[i + 1]
        next if x0 == x1
        next unless (x0 - x) * (x1 - x) <= 0

        k = (x - x0) / (x1 - x0)
        y = y0 + (k * (y1 - y0))
        next if low && y <= low
        next if high && y >= high

        hits << y
      end

      return nil if hits.empty?
      return hits.min if prefer_y.nil?

      hits.min_by { |y| (y - prefer_y.to_f).abs }
    end

    # Nearest point on the painted dirt path (polyline of TRAIL_CURVE).
    def snap(trail_x, trail_y)
      x = trail_x.to_f
      y = trail_y.to_f
      curve = TRAIL_CURVE
      best_x = x
      best_y = y
      best_d = Float::INFINITY

      (0...(curve.length - 1)).each do |i|
        y0, x0 = curve[i]
        y1, x1 = curve[i + 1]
        dx = x1 - x0
        dy = y1 - y0
        len2 = (dx * dx) + (dy * dy)
        t = len2.zero? ? 0.0 : (((x - x0) * dx) + ((y - y0) * dy)) / len2
        t = t.clamp(0.0, 1.0)
        px = x0 + (t * dx)
        py = y0 + (t * dy)
        dist = ((px - x)**2) + ((py - y)**2)
        next unless dist < best_d

        best_d = dist
        best_x = px
        best_y = py
      end

      { trail_x: best_x, trail_y: best_y }
    end
  end

  # Returns { x:, y:, placed: } with x/y in 0..1 for CSS left/top %.
  def mountain_trail_slot(project, index:, total:)
    if project.trail_x.present? && project.trail_y.present?
      slot = AutoSlot.snap(project.trail_x, project.trail_y)
      return {
        x: slot[:trail_x].clamp(PLACE_X_MIN, PLACE_X_MAX),
        y: slot[:trail_y].clamp(PLACE_Y_MIN, PLACE_Y_MAX),
        placed: true
      }
    end

    y = AutoSlot.y_for(index, total)
    { x: AutoSlot.x_for(y), y: y, placed: false }
  end

  def mountain_trail_accent(color_key)
    ACCENT_HEX.fetch(color_key.to_s, "#57534e")
  end

  def mountain_trail_curve_json
    TRAIL_CURVE.to_json
  end

  # Spine polyline for first-camp reveal (base → summit), viewBox 0..100 space.
  def mountain_trail_spine_points
    TRAIL_CURVE.reverse.map { |y, x| [ x.to_f * 100.0, y.to_f * 100.0 ] }
  end

  def mountain_trail_spine_path_d
    mountain_trail_spine_points.map.with_index do |(px, py), index|
      coord = "#{px.round(1)} #{py.round(1)}"
      index.zero? ? "M #{coord}" : "L #{coord}"
    end.join(" ")
  end

  # Arc-length fraction along the spine for a camp at image fractions (trail_x, trail_y).
  def mountain_trail_camp_path_frac(trail_x, trail_y)
    points = mountain_trail_spine_points
    return 0.0 if points.length < 2

    cx = trail_x.to_f * 100.0
    cy = trail_y.to_f * 100.0
    cumulative = [ 0.0 ]
    total = 0.0

    (1...points.length).each do |index|
      dx = points[index][0] - points[index - 1][0]
      dy = points[index][1] - points[index - 1][1]
      total += Math.hypot(dx, dy)
      cumulative << total
    end

    return 0.0 if total.zero?

    best_dist = Float::INFINITY
    best_length = 0.0

    (0...(points.length - 1)).each do |index|
      x0, y0 = points[index]
      x1, y1 = points[index + 1]
      dx = x1 - x0
      dy = y1 - y0
      len2 = (dx * dx) + (dy * dy)
      t = len2.zero? ? 0.0 : (((cx - x0) * dx) + ((cy - y0) * dy)) / len2
      t = t.clamp(0.0, 1.0)
      px = x0 + (t * dx)
      py = y0 + (t * dy)
      dist = ((px - cx)**2) + ((py - cy)**2)
      next unless dist < best_dist

      best_dist = dist
      best_length = cumulative[index] + (t * Math.sqrt(len2))
    end

    (best_length / total).clamp(0.0, 1.0)
  end

  def mountain_trail_projects_by_stage(projects)
    Array(projects).reject { |project| project.try(:holding?) }.group_by { |project| project.try(:stage).to_i }.transform_values do |camps|
      camps.sort_by { |camp| [ camp.try(:position).to_i, camp.try(:id).to_i ] }
    end
  end

  def mountain_trail_open_stage(projects)
    open = Array(projects).reject { |project| project.try(:holding?) || project.try(:completed?) }
    return 0 if open.empty?

    open.map { |project| project.try(:stage).to_i }.min
  end

  # Open camps for the "Your camps" page, in climbing order. Finished camps have their own row.
  def mountain_trail_arrange_active_camps(projects)
    by_stage = mountain_trail_projects_by_stage(projects)
    by_stage.keys.sort.flat_map { |stage| by_stage[stage] }.reject { |camp| camp.try(:completed?) }
  end

  # { camp id => :here / :next / :later }
  def mountain_trail_arrange_places(camps, trail: nil)
    here_ids = Array(trail&.nodes).select { |node| node.state == :current }.map(&:id) & camps.map(&:id)
    here_ids = camps.first(1).map(&:id) if here_ids.empty?
    waiting = camps.map(&:id) - here_ids

    camps.to_h do |camp|
      place = here_ids.include?(camp.id) ? :here : (camp.id == waiting.first ? :next : :later)
      [ camp.id, place ]
    end
  end

  def mountain_trail_arrange_place_label(camp, place)
    label = t("strategy.rpg.trail.arrange.place.#{place}")
    status = mountain_trail_camp_status(camp) if place == :here
    status.present? ? "#{label}. #{status}" : label
  end

  # The mountain photo behind the "Your camps" page. The browser already has it from the mountain.
  def mountain_trail_arrange_photo_style(journey)
    day = mountain_trail_photo_url(journey)
    night = mountain_trail_night_photo_url(journey) || day
    "--lp-arrange-day: url('#{day}'); --lp-arrange-night: url('#{night}');"
  end

  def mountain_trail_arrange_finished_camps(projects)
    Array(projects)
      .reject { |project| project.try(:holding?) }
      .select { |project| project.try(:completed?) }
      .sort_by { |camp| [ camp.try(:stage).to_i, camp.try(:position).to_i, camp.try(:id).to_i ] }
  end

  def mountain_trail_visible_camp_ids(trail)
    mountain_trail_map_nodes(trail).map(&:id)
  end

  def mountain_trail_show_arrange_camps?(trail:, plan:, destination_overlay: false, first_camp_reveal: false)
    plan.present? && !destination_overlay && !first_camp_reveal && mountain_trail_all_projects(trail).any?
  end

  def mountain_trail_last_finished_stage(projects)
    by_stage = mountain_trail_projects_by_stage(projects)
    finished = by_stage.keys.select { |stage| mountain_trail_stage_done?(projects, stage) }
    finished.empty? ? nil : finished.max
  end

  def mountain_trail_max_stage(projects)
    stages = Array(projects).reject { |project| project.try(:holding?) }.map { |project| project.try(:stage).to_i }
    stages.empty? ? nil : stages.max
  end

  def mountain_trail_next_arrange_stage(projects)
    (mountain_trail_max_stage(projects) || -1) + 1
  end

  def mountain_trail_stage_done?(projects, stage)
    camps = mountain_trail_projects_by_stage(projects)[stage.to_i] || []
    return false if camps.empty?

    camps.all? { |camp| camp.try(:completed?) }
  end

  def mountain_trail_stage_label(stage)
    stage.to_i + 1
  end

  # Landing order for first-camp reveal: base → summit along the visible curve window.
  def mountain_trail_reveal_camps(trail_or_projects, builtin_map: false)
    nodes =
      if trail_or_projects.respond_to?(:visible_nodes)
        mountain_trail_map_nodes(trail_or_projects)
      else
        # Legacy: treat as project list and invent window nodes by position.
        Array(trail_or_projects).map.with_index do |project, index|
          Strategy::Trail::Node.new(
            id: project.id,
            title: project.title,
            state: :current,
            pct: 0,
            position: index,
            record: project,
            y: 0
          )
        end
      end

    # Base (high y) first so tents land from foot toward peak.
    ordered = nodes.sort_by { |node|
      -mountain_trail_map_layout_slot(node, nodes, builtin_map: builtin_map)[:y].to_f
    }
    ordered.each_with_index.map do |node, index|
      {
        id: node.id,
        slot_index: index,
        delay_ms: index * 150
      }
    end
  end

  def mountain_trail_reveal_camps_json(trail_or_projects, builtin_map: false)
    mountain_trail_reveal_camps(trail_or_projects, builtin_map: builtin_map).to_json
  end

  # Segment rail: one bar per camp with fill % and accent.
  def mountain_trail_segments(projects)
    projects.map do |project|
      accent = mountain_trail_project_accent(project)
      pct =
        if project.quantified? && !project.quantity_range? && project.target_amount.to_d.positive?
          ((project.current_amount.to_d / project.target_amount.to_d) * 100).clamp(0, 100).round
        else
          days = project.children.select(&:day?).reject(&:holding?)
          if days.empty?
            project.completed? ? 100 : 0
          else
            ((days.count(&:completed?).to_f / days.size) * 100).round
          end
        end
      { id: project.id, color: accent, fill: pct }
    end
  end

  # Tents sit on planted / auto trail coords. No label lift or leader posts.
  def mountain_trail_layout(projects)
    projects.each_with_index.to_h do |project, index|
      slot = mountain_trail_slot(project, index: index, total: projects.size)
      y = slot[:y].to_f.round(4)
      x = slot[:x].to_f.round(4)
      [ project.id, {
        project: project,
        x: x,
        y: y,
        anchor_y: y,
        label_y: y,
        leader_h: 0,
        placed: slot[:placed]
      } ]
    end
  end

  def mountain_trail_camp_shadow(layout, light_x: PEAK_X)
    dx = ((layout[:x].to_f - light_x.to_f) * 0.12).clamp(-0.04, 0.04)
    y = layout[:y].to_f
    stretch = 1.0 + (0.62 - y) * 0.2
    {
      dx: dx.round(4),
      width: (0.024 + (stretch - 1) * 0.014).round(4),
      opacity: (0.28 + (1 - y) * 0.1).round(3)
    }
  end

  def mountain_trail_plant_starters
    PLANT_ICON_STARTERS.map do |entry|
      entry.merge(
        label: I18n.t("strategy.rpg.trail.icon_starters.#{entry[:key]}")
      )
    end
  end

  def mountain_trail_battle_suggestion(project)
    journey = project.life_journey
    category =
      if journey
        Onboarding::Categories.id_for_journey(journey)
      else
        "other"
      end
    list = Array(I18n.t("strategy.rpg.trail.battle_suggestions", default: []))
    if journey
      list += Array(I18n.t("strategy.first_climb.examples.#{category}.action", default: []))
    end
    list = list.uniq
    return nil if list.empty?

    list[project.id % list.size]
  end

  def mountain_trail_last_log_amount(project)
    return nil if project.blank?

    project.strategy_quantity_logs.order(logged_on: :desc, id: :desc).limit(1).pick(:amount)
  end

  def mountain_trail_layout_slot(project, projects:)
    layout = mountain_trail_layout(projects)
    layout[project.id] || begin
      slot = mountain_trail_slot(project, index: 0, total: [ projects.size, 1 ].max)
      { x: slot[:x], y: slot[:y], anchor_y: slot[:y], label_y: slot[:y], leader_h: 0 }
    end
  end

  # Current camp: lowest open stage with an open battle, then position.
  def mountain_trail_current_project(projects)
    eligible = projects.reject(&:completed?).reject(&:pages_mode?).select do |project|
      project.children.any? { |c| c.day? && !c.holding? && !c.completed? }
    end

    mountain_trail_pick_by_stage(eligible)
  end

  def mountain_trail_first_open_battle(project)
    project.children
      .select { |c| c.day? && !c.holding? && !c.completed? }
      .min_by { |c| [ c.position.to_i, c.id ] }
  end

  def mountain_trail_fire_level(project)
    return 0 if project.completed? || project.pages_mode?

    total = project.children.count { |c| c.day? && !c.holding? }
    return 2 if total >= 6
    return 1 if total >= 3

    0
  end

  def mountain_trail_camp_state(project, projects:)
    return :done if project.completed?

    next_camp = mountain_trail_next_camp(projects)
    next_camp&.id == project.id ? :current : :open
  end

  def mountain_trail_camp_label(project)
    mountain_trail_camp_status(project)
  end

  def mountain_trail_camp_caption_title(project)
    project.title.to_s.truncate(CAMP_TENT_TITLE_LIMIT)
  end

  def mountain_trail_camp_sheet_title(project)
    title = project.title.to_s
    prefix = I18n.t("strategy.first_climb.project_title", plan: "")
    title.delete_prefix(prefix)
  end

  def mountain_trail_hud_plan_title(title)
    title.to_s.truncate(HUD_PLAN_TITLE_LIMIT)
  end

  def mountain_trail_camp_days(project)
    Array(project&.children).select { |child| child.day? && !child.holding? }
  end

  def mountain_trail_camp_open_battles(project, user: nil)
    days = mountain_trail_camp_days(project)
    viewer = user || mountain_trail_viewer
    mountain_trail_preload_done_today!(viewer, days)
    days.select { |day| mountain_trail_camp_due?(day) }
        .reject { |day| mountain_trail_done_today?(day, user: viewer) }
  end

  def mountain_trail_show_first_camp_win_prompt?(journey, project, user: nil)
    return false if journey.blank? || project.blank?
    return false unless journey.first_camp_win_nudge_pending?
    return false unless journey.first_camp_pinned_camp_id == project.id

    mountain_trail_camp_open_battles(project, user: user).size == 1
  end

  def mountain_trail_reconcile_first_camp_win_nudge!(journey, project, user: nil)
    return unless journey&.first_camp_win_nudge_pending?
    return unless journey.first_camp_pinned_camp_id == project.id
    return if mountain_trail_show_first_camp_win_prompt?(journey, project, user: user)

    journey.clear_first_camp_win_nudge!
  end

  # Preload today's DailyTodos for Mountain camp rows (one query per render surface).
  def mountain_trail_preload_done_today!(user, battles)
    ids = Array(battles).filter_map(&:id)
    @mountain_done_today_by_goal_id =
      if ids.empty? || user.blank?
        {}
      else
        user.daily_todos.for_day.where(strategy_goal_id: ids).index_by(&:strategy_goal_id)
      end
  end

  # Mountain camp "won" read model: one-shots use completed_at; dailies use today's todo.
  # Camp progress counts are today-scoped for dailies (not lifetime-cleared).
  def mountain_trail_done_today?(battle, user: nil)
    return false if battle.blank?
    unless battle.try(:repeat_recurring?)
      return battle.completed_at.present? if battle.respond_to?(:completed_at)
      return battle.completed? if battle.respond_to?(:completed?)

      return false
    end

    viewer = user || mountain_trail_viewer
    return false if viewer.blank?

    todo = @mountain_done_today_by_goal_id&.dig(battle.id) ||
           viewer.daily_todos.for_day.find_by(strategy_goal_id: battle.id)
    todo&.completed_at.present?
  end

  # Calendar-today wins only — for idle State B copy. Does not affect open_battles.
  def mountain_trail_won_today?(battle, user: nil)
    return false if battle.blank?

    if battle.try(:repeat_recurring?)
      viewer = user || mountain_trail_viewer
      return false if viewer.blank?

      todo = @mountain_done_today_by_goal_id&.dig(battle.id) ||
             viewer.daily_todos.for_day.find_by(strategy_goal_id: battle.id)
      return todo&.completed_at.present?
    end

    return false unless battle.respond_to?(:completed_at) && battle.completed_at.present?

    battle.completed_at.in_time_zone(Time.zone).to_date == Date.current
  end

  def mountain_trail_camp_progress(project, user: nil)
    if project&.pages_mode? || (project&.quantified? && mountain_trail_camp_days(project).empty?)
      meta = strategy_project_card_meta(project)
      ratio = meta&.dig(:ratio).to_f
      return { kind: :pages, ratio: ratio.clamp(0, 1), open: 0, won: 0, total: 0 }
    end

    days = mountain_trail_camp_days(project).select { |day| mountain_trail_camp_due?(day) }
    total = days.size
    viewer = user || mountain_trail_viewer
    won = days.count { |day| mountain_trail_done_today?(day, user: viewer) }
    open = total - won
    ratio = total.zero? ? 0.0 : (won.to_f / total)
    { kind: :battles, ratio: ratio, open: open, won: won, total: total }
  end

  # The lantern in the tent goes on with the first battle, and stays on.
  def mountain_trail_camp_lit?(project)
    project.pages_mode? || project.quantified? || mountain_trail_camp_days(project).any?
  end

  # Today's wins of a camp for the stars on the mountain. A daily battle is a new win every day.
  def mountain_trail_tent_wins(project, progress)
    today = Date.current.strftime("%Y%m%d")
    won = mountain_trail_camp_days(project).select { |day| mountain_trail_won_today?(day) }
    { won: won.map { |day| "#{day.id}-#{today}" }.join(" "), done: progress[:won], total: progress[:total] }
  end

  # The small line under the camp's name, when the camp has no date.
  def mountain_trail_camp_summary(project, progress)
    return t("strategy.rpg.trail.camp_line.finished") if project.completed?
    return strategy_quantity_progress_label(project).to_s if progress[:kind] == :pages
    return "" if progress[:total].zero? # the card below already asks for the first battle
    return t("strategy.rpg.trail.battles_won", count: progress[:won]) if progress[:open].zero?

    ready = t("strategy.rpg.trail.camp_line.ready", count: progress[:open])
    return ready if progress[:won].zero?

    t("strategy.rpg.trail.camp_line.ready_and_won", ready: ready, won: progress[:won])
  end

  # "8 January, 14 days to go". Once the day has passed only the date is left: nobody is late.
  def mountain_trail_aim_line(aim_on, days)
    far = days.abs > 300
    day = l(aim_on, format: far ? "%-d %B %Y" : "%-d %B")
    return day if days.negative?

    words = t("strategy.rpg.trail.aim_date.words")
    left = case days
    when 0 then words[:today]
    when 1 then words[:one]
    else words[:other].sub("%{count}", days.to_s)
    end
    "#{day}, #{left}"
  end

  def mountain_trail_camp_status(project)
    progress = mountain_trail_camp_progress(project)
    if progress[:kind] == :pages
      return strategy_quantity_progress_label(project).presence
    end

    if progress[:total].zero?
      nil
    elsif progress[:open].zero?
      I18n.t("strategy.rpg.trail.camp_status.cleared")
    else
      I18n.t("strategy.rpg.trail.camp_status.ready", count: progress[:open])
    end
  end

  def mountain_trail_spur_d(x, y)
    tent_x = x.to_f
    tent_y = y.to_f
    spine = AutoSlot.snap(tent_x, tent_y)
    sx = (spine[:trail_x] * 100).round(2)
    sy = (spine[:trail_y] * 100).round(2)
    tx = (tent_x * 100).round(2)
    ty = (tent_y * 100).round(2)
    cx = ((sx + tx) / 2.0).round(2)
    cy = (((sy + ty) / 2.0) - 1.2).round(2)
    "M#{sx} #{sy} Q #{cx} #{cy} #{tx} #{ty}"
  end

  def mountain_trail_base_habits(journey:, user: current_user)
    return [] if journey.blank? || user.blank?

    mountain_trail_journey_habits(journey: journey, user: user)
      .includes(:daily_logs, :completions)
      .to_a
  end

  def mountain_trail_base_pills(journey:, projects:, user: current_user)
    items = []
    if GameRules.habits_enabled? && user && journey
      habits = mountain_trail_journey_habits(journey: journey, user: user)
      items = habits.limit(4).map { |habit|
        count = if habit.association(:completions).loaded?
          habit.completions.size
        else
          habit.completions.count
        end
        { name: habit.name, count: count }
      }
    end

    total = items.size
    { items: items.first(3), extra: [ total - 3, 0 ].max, total: total }
  end

  # The campfire is part of the default photo. People with their own photo keep the line in the dock.
  def mountain_trail_base_camp_on_map?(journey)
    journey.present? && !mountain_trail_custom_photo?(journey)
  end

  # Spoken name of the painted map by the campfire: "Camps, 3 camps ahead, 1 camp finished".
  def mountain_trail_camps_sign_label(ahead:, finished:)
    parts = [ t("strategy.rpg.trail.camps_sign") ]
    parts << t("strategy.rpg.trail.camps_ahead", count: ahead) if ahead.positive?
    parts << t("strategy.rpg.trail.camps_finished", count: finished) if finished.positive?
    parts.join(", ")
  end

  # Habits done (or counted) on the user's own day, for the Base camp sign.
  def mountain_trail_base_camp_status(journey:, user: current_user)
    empty = { total: 0, done: 0 }
    return empty unless GameRules.habits_enabled? && user && journey

    ids = mountain_trail_journey_habits(journey: journey, user: user).pluck(:id)
    return empty if ids.empty?

    day = user.local_today
    done = Completion.where(habit_id: ids, completed_on: day).distinct.pluck(:habit_id) |
      DailyLog.where(habit_id: ids, logged_on: day).where("amount > 0").distinct.pluck(:habit_id)
    { total: ids.size, done: done.size }
  end

  def mountain_trail_sort_projects(projects)
    Strategy::CampOrder.sort(projects)
  end

  # Next open camp in trail order (stage, position) — matches map bottom slot after finish.
  def mountain_trail_next_camp(projects)
    Strategy::CampOrder.sort(
      Array(projects).reject(&:completed?).reject(&:pages_mode?).reject(&:holding?)
    ).first
  end

  def self.summit_reached_plan?(plan)
    path_camps = Array(plan&.children).select { |child| child.project? && !child.holding? }
    path_camps.any? && path_camps.all?(&:completed?)
  end

  def mountain_trail_summit_reached?(plan:)
    MountainTrailHelper.summit_reached_plan?(plan)
  end

  def mountain_trail_summit_finished_count(plan:)
    Array(plan&.children).count { |child| child.project? && !child.holding? && child.completed? }
  end

  # Locals for _trail_mountain_world and _trail_dock_anchor — matches _trail_canvas summit/map branch.
  def trail_mountain_world_locals(trail:, goal:, plan:, journey:, destination_overlay:, plans: [])
    all_projects = mountain_trail_all_projects(trail)
    projects = mountain_trail_projects(trail)
    first_camp_id = journey&.first_camp_reveal_camp_id
    first_camp = first_camp_id.present? ? all_projects.find { |p| p.id == first_camp_id } : nil
    first_camp_reveal = first_camp.present? && !destination_overlay && plan.present?
    summit_reached =
      plan.present? && !destination_overlay && !first_camp_reveal && mountain_trail_summit_reached?(plan: plan)
    custom_mountain_photo = mountain_trail_custom_photo?(journey)
    builtin_photos = !custom_mountain_photo
    builtin_daytime = builtin_photos ? mountain_trail_daytime?(user: current_user) : nil
    show_arrange_camps = mountain_trail_show_arrange_camps?(
      trail: trail,
      plan: plan,
      destination_overlay: destination_overlay,
      first_camp_reveal: first_camp_reveal
    )

    {
      trail: trail,
      goal: goal,
      plan: plan,
      plans: plans,
      journey: journey,
      destination_overlay: destination_overlay,
      summit_reached: summit_reached,
      first_camp_reveal: first_camp_reveal,
      first_camp: first_camp,
      projects: projects,
      custom_mountain_photo: custom_mountain_photo,
      builtin_photos: builtin_photos,
      builtin_daytime: builtin_daytime,
      photo_url: mountain_trail_photo_url(journey),
      night_photo_url: mountain_trail_night_photo_url(journey),
      current_project: mountain_trail_current_project(projects),
      show_arrange_camps: show_arrange_camps,
      peak_title: goal&.title.presence || journey.title
    }
  end

  def mountain_trail_open_camps(plan)
    mountain_trail_sort_projects(
      Array(plan&.children).select { |child| child.project? && !child.holding? && !child.completed? }
    )
  end

  # Camp ids with a pre-rendered sheet panel (matches _trail_canvas sheet_camps).
  def mountain_trail_sheet_camp_ids(trail)
    map_nodes = mountain_trail_map_nodes(trail)
    projects = mountain_trail_projects(trail)
    (map_nodes.filter_map(&:record) + projects).map(&:id).uniq
  end

  # Parent for base-camp daily creates — matches is-current marker, then idle camp.
  def mountain_trail_base_camp_add_parent(projects)
    ordered = mountain_trail_sort_projects(projects)
    mountain_trail_current_project(ordered) ||
      mountain_trail_idle_camp(ordered) ||
      ordered.find { |project| !project.pages_mode? } ||
      ordered.first
  end

  def mountain_trail_daily_battles(projects)
    Array(projects).filter_map { |project|
      battles = mountain_trail_camp_days(project).select { |battle| mountain_trail_base_due?(battle) }
      next if battles.empty?

      { project: project, battles: battles }
    }
  end

  # Flat due list — same rows as the Base camp sheet (for dock today_card).
  def mountain_trail_base_due_battles(projects)
    mountain_trail_daily_battles(projects).flat_map { |group| group[:battles] }
  end

  # Short weekday chip for weekly battles (e.g. "M W F"). Nil unless repeat_weekly?.
  def mountain_trail_repeat_weekday_chip(battle)
    return unless battle.try(:repeat_weekly?)

    weekdays = battle.repeat_weekdays_array
    return if weekdays.empty?

    abbr = I18n.t("date.abbr_day_names")
    full = I18n.t("date.day_names")
    {
      label: weekdays.map { |wday| abbr[wday].first }.join(" "),
      aria_label: weekdays.map { |wday| full[wday] }.join(", ")
    }
  end

  # Camp sheet open list + progress: weekly rows only on scheduled weekdays; daily/one-shot unchanged.
  def mountain_trail_camp_due?(battle)
    return false if battle.blank?
    return mountain_trail_base_due?(battle) if battle.try(:repeat_weekly?)

    true
  end

  # Camp sheet finish overlay: all one-shot battles won (any day), no recurring battles.
  def mountain_trail_finish_camp_card?(project, user: nil)
    return false if project.blank? || project.completed?

    days = mountain_trail_camp_days(project)
    return false if days.empty?
    return false if days.any?(&:repeat_recurring?)
    return false unless days.all? { |day| day.completed_at.present? }

    viewer = user || mountain_trail_viewer
    open = days.select { |day| mountain_trail_camp_due?(day) }
               .reject { |day| mountain_trail_done_today?(day, user: viewer) }
    open.empty?
  end

  # Won-today idle sheet: manual finish when the finish overlay card does not qualify.
  def mountain_trail_idle_finish_camp?(project)
    return false if project.blank? || project.completed?

    true
  end

  # Finish overlay slot: :finished_settled, :prompt, or :hidden.
  def mountain_trail_finish_card_state(project, user: nil)
    return :hidden if project.blank?
    return :finished_settled if project.completed?

    mountain_trail_finish_camp_card?(project, user: user) ? :prompt : :hidden
  end

  def mountain_trail_finish_card_next_camp(project, plan:)
    return nil if project.blank? || plan.blank?

    open_camps = mountain_trail_open_camps(plan).reject { |camp| camp.id == project.id }
    mountain_trail_next_camp(open_camps)
  end

  # Daily template still due today (scheduled_on moves to tomorrow after a win).
  def mountain_trail_base_due?(battle)
    return false unless battle.try(:repeat_daily?) || battle.try(:repeat_weekly?)
    return false if battle.respond_to?(:completed?) && battle.completed?
    return false if battle.respond_to?(:completed_at) && battle.completed_at.present? && !battle.try(:repeat_recurring?)
    return false if battle.scheduled_on.present? && battle.scheduled_on > Date.current
    return false if battle.try(:repeat_weekly?) && !battle.repeats_on?(Date.current)

    true
  end

  def mountain_trail_camps_done(projects)
    projects.count(&:completed?)
  end

  def mountain_trail_dormant?(projects)
    projects.none? do |project|
      project.children.any? { |c| c.day? && !c.holding? && !c.completed? }
    end
  end

  # Climb day shown on the base-camp pill ("Base camp · Day N").
  def mountain_trail_day_count(journey)
    return 1 if journey.blank?

    start_on = journey.created_at.to_date
    (Date.current - start_on).to_i + 1
  end

  # Lowest-stage incomplete camp with no battles yet — meadow “add a battle” target.
  def mountain_trail_idle_camp(projects)
    idle = Array(projects).reject(&:completed?).reject(&:pages_mode?).select do |project|
      project.children.none? { |child| child.day? && !child.holding? }
    end

    mountain_trail_pick_by_stage(idle)
  end

  # Camps on the terrace “open now” stage only (not later stages).
  def mountain_trail_open_stage_camps(projects)
    stage = mountain_trail_open_stage(projects)
    by_stage = mountain_trail_projects_by_stage(projects)
    Array(by_stage[stage]).reject(&:completed?).reject(&:pages_mode?)
  end

  def mountain_trail_dock_open_stage_camp(projects)
    camps = mountain_trail_open_stage_camps(projects)
    return nil if camps.empty?

    camps.min_by { |project| [ project.position.to_i, project.id ] }
  end

  # Open camps from the lowest one up.
  def mountain_trail_camps_in_order(projects)
    Array(projects).reject(&:completed?).reject(&:pages_mode?)
      .sort_by { |camp| [ camp.stage.to_i, camp.position.to_i, camp.id ] }
  end

  # The next battle to win, from the lowest camp up. A camp without a battle for today must not hide one higher up.
  def mountain_trail_dock_next_battle(projects:, user: nil)
    mountain_trail_camps_in_order(projects).each do |camp|
      open = mountain_trail_dock_open_battles(camp, user: user)
      battle = open.first
      return { battle: battle, camp: camp } if battle.present?
    end

    nil
  end

  # Dock card: a full camp first, then the next battle, then quiet forward CTAs (no cheer / win counts on Mountain).
  def mountain_trail_dock_card(projects: [], open_battles: [], won_today: 0, journey: nil, user: nil)
    camps = Array(projects)
    viewer = user || mountain_trail_viewer

    if camps.any? && viewer.present?
      all_days = camps.flat_map { |project| mountain_trail_camp_days(project) }
      mountain_trail_preload_done_today!(viewer, all_days)
    end

    # A full ring comes first: the climber did it, and the flag is one tap away.
    ready = viewer && mountain_trail_camps_in_order(camps).find { |camp| mountain_trail_finish_camp_card?(camp, user: viewer) }
    if ready
      return meadow_plaque(mode: "finish_camp", headline: ready.title.to_s, sub: "", camp_id: ready.id, camp: ready)
    end

    dock_next = mountain_trail_dock_next_battle(projects: camps, user: viewer)
    if dock_next
      battle = dock_next[:battle]
      camp = dock_next[:camp]
      return meadow_plaque(
        mode: "battle",
        headline: battle.title.to_s,
        sub: I18n.t("strategy.rpg.trail.today_card.add_sub", camp: camp.title),
        busy: true,
        camp_id: camp.id,
        battle: battle,
        camp: camp
      )
    end

    if camps.empty?
      return meadow_plaque(
        mode: "plant_first",
        headline: I18n.t("strategy.rpg.trail.today_card.plant_first_headline"),
        sub: I18n.t("strategy.rpg.trail.today_card.plant_first_sub")
      )
    end

    stage_camps = mountain_trail_open_stage_camps(camps)
    if stage_camps.any? &&
         stage_camps.none? { |project| mountain_trail_dock_open_battles(project, user: viewer).any? }
      first_camp = mountain_trail_dock_open_stage_camp(camps)
      if mountain_trail_camp_days(first_camp).empty?
        return meadow_plaque(
          mode: "add_battle",
          headline: first_camp.title.to_s,
          sub: I18n.t("strategy.rpg.trail.today_card.add_headline"),
          busy: true,
          camp_id: first_camp.id,
          camp: first_camp
        )
      end

      return mountain_trail_dock_forward_plaque(camps, camp: first_camp)
    end

    waiting = Array(open_battles).select { |battle| battle.try(:completed_at).blank? }
    if waiting.any? && stage_camps.empty?
      first = waiting.first
      return meadow_plaque(
        mode: "win_next",
        headline: first.try(:title).to_s.presence ||
          I18n.t("strategy.rpg.trail.today_card.win_fallback"),
        sub: "",
        busy: true
      )
    end

    if stage_camps.empty? && journey.present? && viewer.present? &&
         mountain_trail_base_habits(journey: journey, user: viewer).any?
      return meadow_plaque(
        mode: "basics",
        headline: I18n.t("strategy.rpg.trail.base_camp.title"),
        sub: I18n.t("strategy.rpg.trail.today_card.basics_sub"),
        busy: true
      )
    end

    meadow_plaque(
      mode: "plant_next",
      headline: I18n.t("strategy.rpg.trail.today_card.plant_next_headline"),
      sub: I18n.t("strategy.rpg.trail.today_card.plant_next_sub")
    )
  end

  # Right after "Plant camp": the card belongs to the new camp and opens "Add a battle" in one tap.
  def mountain_trail_new_camp_card(camp)
    meadow_plaque(
      mode: "first_battle",
      headline: I18n.t("strategy.rpg.trail.camp_idle.start_button"),
      sub: mountain_trail_camp_sheet_title(camp),
      busy: true,
      camp_id: camp.id,
      camp: camp
    )
  end

  # Meadow plaque: one next step, or a short win.
  # open_battles: due daily rows (mountain_trail_base_due_battles), not @today_battles.
  def mountain_trail_today_card(projects: [], open_battles: [], won_today: 0, journey: nil, user: nil)
    camps = Array(projects)
    waiting = Array(open_battles).select { |battle| battle.try(:completed_at).blank? }

    if camps.empty?
      return meadow_plaque(
        mode: "plant_first",
        headline: I18n.t("strategy.rpg.trail.today_card.plant_first_headline"),
        sub: I18n.t("strategy.rpg.trail.today_card.plant_first_sub")
      )
    end

    next_battle = waiting.first
    if next_battle
      return meadow_plaque(
        mode: "win_next",
        headline: I18n.t("strategy.rpg.trail.today_card.win_headline", count: waiting.size),
        sub: I18n.t("strategy.rpg.trail.today_card.win_sub"),
        count: waiting.size,
        busy: true
      )
    end

    viewer = user || mountain_trail_viewer
    if journey.present? && viewer.present? &&
         mountain_trail_base_habits(journey: journey, user: viewer).any?
      return meadow_plaque(
        mode: "basics",
        headline: I18n.t("strategy.rpg.trail.base_camp.title"),
        sub: I18n.t("strategy.rpg.trail.today_card.basics_sub"),
        busy: true
      )
    end

    idle = mountain_trail_idle_camp(camps)
    if idle
      return meadow_plaque(
        mode: "add_battle",
        headline: I18n.t("strategy.rpg.trail.today_card.add_headline"),
        sub: I18n.t("strategy.rpg.trail.today_card.add_sub", camp: idle.title),
        busy: true,
        camp_id: idle.id
      )
    end

    if won_today.to_i.positive?
      return meadow_plaque(
        mode: "cheer",
        headline: I18n.t("strategy.rpg.trail.today_card.cheer_headline"),
        sub: I18n.t("strategy.rpg.trail.today_card.cheer_sub", count: won_today),
        count: won_today
      )
    end

    meadow_plaque(
      mode: "plant_next",
      headline: I18n.t("strategy.rpg.trail.today_card.plant_next_headline"),
      sub: I18n.t("strategy.rpg.trail.today_card.plant_next_sub")
    )
  end

  def meadow_plaque(mode:, headline:, sub:, count: 0, badge: false, busy: false, camp_id: nil, battle: nil, camp: nil)
    {
      mode: mode, headline: headline, sub: sub, count: count, badge: badge, busy: busy,
      camp_id: camp_id, battle: battle, camp: camp
    }
  end

  def mountain_trail_dock_open_battles(camp, user: nil)
    viewer = user || mountain_trail_viewer
    days = mountain_trail_camp_days(camp).sort_by { |day|
      [
        mountain_trail_done_today?(day, user: viewer) ? 1 : 0,
        (day.try(:scheduled_on) || Date.new(9999)),
        day.try(:position).to_i,
        day.try(:id).to_i
      ]
    }
    days.select { |day| mountain_trail_camp_due?(day) }
      .reject { |day| mountain_trail_done_today?(day, user: viewer) }
  end
  private :mountain_trail_dock_open_battles

  def mountain_trail_dock_forward_plaque(camps, camp: nil)
    camp = camp.presence || mountain_trail_dock_open_stage_camp(camps) ||
      mountain_trail_next_camp(camps) || mountain_trail_focus_camp(camps)
    if camp.blank?
      return meadow_plaque(
        mode: "plant_next",
        headline: I18n.t("strategy.rpg.trail.today_card.plant_next_headline"),
        sub: I18n.t("strategy.rpg.trail.today_card.plant_next_sub")
      )
    end

    days = mountain_trail_camp_days(camp)
    headline = if days.empty?
      I18n.t("strategy.rpg.trail.today_card.add_headline")
    else
      camp.title.to_s
    end

    sub =
      if headline == camp.title.to_s
        ""
      else
        I18n.t("strategy.rpg.trail.today_card.add_sub", camp: camp.title)
      end

    meadow_plaque(
      mode: "forward",
      headline: headline,
      sub: sub,
      busy: true,
      camp_id: camp.id,
      camp: camp
    )
  end
  private :mountain_trail_dock_forward_plaque, :meadow_plaque

  # Fraction of climb behind the companion (camps completed / total).
  def mountain_trail_climb_fraction(projects)
    total = projects.size
    return 0.0 if total <= 0

    mountain_trail_camps_done(projects).to_f / total
  end

  # Point on the traced trail curve for a y-fraction (0..1 down the photo).
  def mountain_trail_point_on_curve(y_frac)
    y = y_frac.to_f.clamp(TRAIL_CURVE.first[0], TRAIL_CURVE.last[0])
    { x: AutoSlot.x_for(y), y: y }
  end

  # Footprint dots from base up to the companion climb fraction.
  def mountain_trail_footprints(projects, count: 8)
    frac = mountain_trail_climb_fraction(projects)
    return [] if frac <= 0.02

    end_y = FOOT_BASE_Y - frac * (FOOT_BASE_Y - FOOT_TOP_Y)
    steps = [ (count * frac).ceil, 1 ].max
    (0...steps).map do |i|
      t = (i + 1).to_f / steps
      y = FOOT_BASE_Y - t * (FOOT_BASE_Y - end_y)
      point = mountain_trail_point_on_curve(y)
      point.merge(opacity: (0.25 + t * 0.55).round(2))
    end
  end

  # Open battles, idle camp, or lowest-stage working camp (dock / forward plaque).
  def mountain_trail_focus_camp(projects)
    current = mountain_trail_current_project(projects)
    return current if current

    idle = mountain_trail_idle_camp(projects)
    return idle if idle

    working = Array(projects).reject(&:completed?).reject(&:pages_mode?).select do |project|
      project.children.any? { |child| child.day? && !child.holding? }
    end

    mountain_trail_pick_by_stage(working)
  end

  # Momentum 0..1 for embers / hero saturation (mockup energy).
  def mountain_trail_energy(projects)
    open = projects.sum { |p| p.children.count { |c| c.day? && !c.holding? && !c.completed? } }
    won = projects.sum { |p| p.children.count { |c| c.day? && !c.holding? && c.completed? } }
    total = projects.sum { |p| p.children.count { |c| c.day? && !c.holding? } }
    [ (won * 0.5 + total * 0.15) / 6.0, 1.0 ].min + (open.positive? ? 0.05 : 0)
  end

  def mountain_trail_pick_by_stage(projects)
    list = Array(projects).compact
    return if list.empty?

    open_stage = list.map { |project| project.try(:stage).to_i }.min
    in_stage = list.select { |project| project.try(:stage).to_i == open_stage }
    in_stage.min_by { |project| [ project.position.to_i, project.id ] }
  end

  def mountain_trail_viewer
    current_user if respond_to?(:current_user)
  end
  private :mountain_trail_viewer, :mountain_trail_pick_by_stage

  # Basics belong to the user — same active.on_home set Today shows.
  # journey: still required so Base Camp UI only loads when a mountain is open.
  def mountain_trail_journey_habits(journey:, user:)
    return user.habits.none if journey.blank? || user.blank?

    user.habits.active.on_home.ordered
  end
  private :mountain_trail_journey_habits

  # Mountain return params for Basic rows — always the open mountain's journey;
  # goal/plan only when the spine has them (empty first-climb has none).
  def mountain_trail_base_habit_return_params(journey:, goal: nil, plan: nil)
    out = { return_to: "mountain" }
    out[:life_journey_id] = journey.id if journey
    out[:goal_id] = goal.id if goal
    out[:plan_id] = plan.id if plan
    out
  end
end
