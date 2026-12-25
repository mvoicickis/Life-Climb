# frozen_string_literal: true

class StrategyGoalsController < ApplicationController
  include CampArrangementTrailRefresh
  include MountainQuietFlash
  include TrailMountainSummitSwap

  before_action :require_planning_v2
  before_action :set_life_area, only: :create

  def create
    parent = find_parent
    kind = params.require(:horizon).to_s
    kind = "goal" if kind == "year"
    unless StrategyGoal::KINDS.include?(kind)
      return fail_redirect(t("strategy.bad_horizon"))
    end

    if parent.nil? && kind != "goal"
      return fail_redirect(t("strategy.need_goal"))
    end

    if parent && !parent.allowed_child_kinds.include?(kind)
      return fail_redirect(t("strategy.bad_parent"))
    end

    if parent&.holding? && !(kind == "day" && parent.project?)
      return fail_redirect(t("strategy.bad_parent"))
    end

    goal = current_user.strategy_goals.new(
      life_area: @life_area,
      life_journey_id: params[:life_journey_id].presence || parent&.life_journey_id,
      parent: parent,
      horizon: kind,
      title: params.require(:title).to_s.strip,
      description: params[:description].to_s.strip.presence,
      due_on: parse_due_on(kind, parent),
      scheduled_on: parse_scheduled_on(kind),
      repeat: parse_repeat(kind),
      position: next_position(parent, kind)
    )
    apply_quantity_params!(goal) if kind == "project" && parent&.plan?
    apply_quantity_params!(goal) if kind == "day"
    apply_repeat_weekdays!(goal) if kind == "day"
    apply_color_key_params!(goal) if kind == "project"
    apply_camp_mode_params!(goal) if kind == "project"
    apply_trail_params!(goal) if kind == "project"
    apply_aim_on_param!(goal) if kind == "project"
    new_terrace_stage = new_terrace_stage_requested? && kind == "project" && parent&.plan?
    assign_open_stage!(goal) if kind == "project" && !new_terrace_stage

    if seed_win_requested? && !seed_win_allowed?(parent)
      return fail_redirect(t("strategy.bad_parent"), focus_id: parent&.id)
    end

    capture_trail_summit_was_summit!(parent) if kind == "project" && parent&.plan?

    if goal.save
      if new_terrace_stage
        Strategy::PlaceCampOnNewTerrace.call(plan: parent, camp: goal)
      end
      celebration = Strategy::Celebrate.call(user: current_user, goal: goal)
      Strategy::CascadeToDaily.sync_goal!(user: current_user, goal: goal) if goal.day?
      apply_cascaded_todo_times!(goal) if goal.day?
      if seed_win_requested? && goal.day? && goal.parent&.project?
        win_result = Battles::WinFromMountain.call(battle: goal.reload, user: current_user, session: session)
        unless request.format.turbo_stream?
          win_result.flash.each { |key, value| flash[key] = value }
        end
      end
      Strategy::SyncCompletion.resync!(node: goal) if goal.plan? || goal.project?
      if celebration[:amount].to_i.positive?
        flash[:sp_gained] = celebration[:amount]
        flash[:climb_boss] = true if celebration[:amount].to_i >= 50
      end

      if goal.project? && parent&.plan?
        respond_to do |format|
          format.turbo_stream do
            @created = goal
            @plan = parent.reload
            @goal = goal.root_goal
            @journey = current_user.life_journeys.active.find_by(id: goal.life_journey_id) ||
                       current_user.primary_focused_journey
            prepare_trail_mountain_summit_swap!(plan: @plan, journey: @journey, goal: @goal)
            render :create
          end
          format.html do
            redirect_with_mountain_quiet_notice(
              strategy_redirect_path(**create_redirect_params(goal)),
              notice: create_notice(goal, celebration)
            )
          end
        end
      elsif goal.day? && parent&.project?
        # Stay in the open camp sheet — replace battles list instead of leaving Mountain.
        respond_to do |format|
          format.turbo_stream do
            @created = goal
            @project = parent.reload
            @goal = goal.root_goal
            @plan = parent.parent if parent.parent&.plan?
            @plan ||= parent.ancestor_chain.reverse.find(&:plan?)
            @plan&.reload
            @journey = current_user.life_journeys.active.find_by(id: goal.life_journey_id) ||
                       current_user.primary_focused_journey
            @seed_win = seed_win_requested?
            days = @project.children.select(&:day?).reject(&:holding?)
            helpers.mountain_trail_preload_done_today!(current_user, days)
            @prior_open_count = days.count do |d|
              d.id != @created.id && !helpers.mountain_trail_done_today?(d)
            end
            assign_mountain_dock_card!
            render :create
          end
          format.html do
            redirect_with_mountain_quiet_notice(
              strategy_redirect_path(**create_redirect_params(goal)),
              notice: create_notice(goal, celebration)
            )
          end
        end
      else
        redirect_with_mountain_quiet_notice(
          strategy_redirect_path(**create_redirect_params(goal)),
          notice: create_notice(goal, celebration)
        )
      end
    else
      fail_redirect(goal.errors.full_messages.to_sentence, focus_id: parent&.id)
    end
  end

  def destroy
    goal = current_user.strategy_goals.find(params[:id])
    if goal.holding?
      return respond_to do |format|
        format.turbo_stream { head :unprocessable_entity }
        format.html do
          fail_redirect(t("strategy.bad_parent"), area_id: goal.life_area_id, focus_id: goal.parent_id)
        end
      end
    end
    area_id = goal.life_area_id
    parent_id = goal.parent_id
    parent = goal.parent
    removed_id = goal.id
    was_plan = goal.plan?
    was_project = goal.project?
    root_id = goal.root_goal&.id
    plan_for_project =
      if was_project
        goal.parent&.plan? ? goal.parent : goal.ancestor_chain.reverse.find(&:plan?)
      end
    next_plan_id = was_plan ? next_sibling_plan_id(goal) : nil
    next_focus_id = was_project ? next_sibling_project_id(goal) : nil
    @removed_was_day = goal.day?
    @removed_was_project = false
    stash_destroyed_goal!(goal) if goal.day? || (goal.project? && !goal.quantified?)
    capture_trail_summit_was_summit!(plan_for_project) if plan_for_project.present?

    was_root_goal = goal.goal?
    journey_to_archive = goal.life_journey if was_root_goal

    begin
      if goal.goal?
        StrategyGoal.with_holding_destroy { goal.destroy! }
        Goals::Current.clear_cache!(user: current_user)
      else
        goal.destroy!
      end
    rescue ActiveRecord::RecordNotDestroyed
      return respond_to do |format|
        format.turbo_stream { head :unprocessable_entity }
        format.html do
          fail_redirect(t("strategy.removed"), area_id: area_id, focus_id: parent_id)
        end
      end
    end

    if was_root_goal
      @removed_id = removed_id
      land_path = land_after_root_goal_destroy!(journey_to_archive)
      return respond_to do |format|
        format.turbo_stream do
          render turbo_stream: helpers.turbo_stream_action_tag("turbo_visit", url: land_path), status: :see_other
        end
        format.html do
          redirect_with_mountain_quiet_notice(land_path, notice: t("strategy.removed"))
        end
      end
    end

    Strategy::SyncCompletion.resync!(node: parent) if was_plan || was_project
    prepare_world_for_area!(area_id, focus_id: next_focus_id || parent_id)
    if was_project && plan_for_project.present? && @journey.present?
      @removed_was_project = true
      @arrange_overlay_requested = params[:arrange_open].present?
      assign_camp_arrangement_trail_refresh!(
        plan: plan_for_project,
        journey: @journey,
        arrange_overlay_open: params[:arrange_open].present?
      )
      @goal = current_user.strategy_goals.find_by(id: root_id)
      prepare_trail_mountain_summit_swap!(plan: plan_for_project, journey: @journey, goal: @goal)
    end
    # The camp counts one battle less, and "Next" may not show a battle that is gone.
    assign_mountain_sheet_for!(parent) if @removed_was_day && parent&.project? && !parent.holding?
    @removed_id = removed_id
    respond_to do |format|
      format.turbo_stream { render :destroy }
      format.html do
        redirect_with_mountain_quiet_notice(
          after_destroy_path(
            area_id: area_id,
            parent_id: parent_id,
            was_plan: was_plan,
            was_project: was_project,
            next_plan_id: next_plan_id,
            next_focus_id: next_focus_id,
            plan_id: plan_for_project&.id,
            goal_id: root_id
          ),
          notice: t("strategy.removed")
        )
      end
    end
  rescue ActiveRecord::RecordNotFound
    respond_to do |format|
      format.turbo_stream { head :not_found }
      format.html { raise }
    end
  end

  def update
    goal = current_user.strategy_goals.find(params[:id])
    if goal.holding?
      return fail_redirect(t("strategy.bad_parent"), area_id: goal.life_area_id, focus_id: goal.parent_id)
    end
    schedule_only = goal.day? && params.key?(:scheduled_on) && !params.key?(:title)

    if params.key?(:title)
      goal.title = params[:title].to_s.strip
    end

    if goal.day? && params[:move].present?
      move_day_sibling!(goal, params[:move].to_s)
      goal.reload
    end

    if params.key?(:description) && (goal.goal? || goal.project?)
      goal.description = params[:description].to_s.strip.presence
    end

    quantity_touched = goal.path_level_camp? && params.key?(:track_quantity)
    apply_quantity_params!(goal) if goal.path_level_camp? || goal.day?
    apply_color_key_params!(goal) if goal.project?
    apply_camp_mode_params!(goal) if goal.project?
    apply_trail_params!(goal) if goal.project?
    apply_aim_on_param!(goal) if goal.project?

    if goal.day? && params.key?(:repeat)
      goal.repeat = parse_repeat("day")
    end

    apply_repeat_weekdays!(goal) if goal.day?

    if goal.day? && params.key?(:scheduled_on)
      goal.scheduled_on = parse_day_schedule_param(params[:scheduled_on])
    end

    # Stay inside the Practice Category after toggling today's practice.
    focus_id = if goal.day?
      goal.parent_id
    elsif goal.goal?
      goal.id
    else
      goal.parent_id
    end

    if goal.save
      Strategy::CascadeToDaily.call(user: current_user, life_area: goal.life_area) if goal.day?
      Strategy::SyncCompletion.resync!(node: goal) if quantity_touched
      @updated = goal
      if goal.day?
        @project = goal.parent
        @plan = @project&.parent if @project&.parent&.plan?
        @plan ||= @project&.ancestor_chain&.reverse&.find(&:plan?)
        @project&.reload
        @plan&.reload
        @goal = goal.root_goal
        if params.key?(:title)
          @today_todo = current_user.daily_todos.for_day(Date.current).find_by(strategy_goal_id: goal.id)
        end
      end
      prepare_world_for!(goal, focus_id: focus_id)
      prepare_camp_edit_refresh!(goal) if params[:camp_edit].present?
      assign_mountain_dock_card! if goal.day? && !schedule_only
      respond_to do |format|
        # Schedule toggles always reload Mountain so Practice Category state stays in sync.
        if schedule_only
          format.any { redirect_to after_update_path(goal), status: :see_other }
        else
          format.turbo_stream { render :update }
          format.html do
            path = after_update_path(goal)
            notice =
              if mountain_life_journey_show_path?(path)
                nil
              else
                I18n.t("strategy.renamed", default: "Renamed.")
              end
            redirect_with_mountain_quiet_notice(path, notice: notice)
          end
        end
      end
    else
      fail_redirect(goal.errors.full_messages.to_sentence, area_id: goal.life_area_id, focus_id: focus_id)
    end
  end

  def objectives
    folder = current_user.strategy_goals.find(params[:id])
    unless folder.project? && folder.path_level_camp? && !folder.holding?
      return fail_redirect(t("strategy.bad_parent"), area_id: folder.life_area_id, focus_id: folder.parent_id)
    end

    @folder = folder
    @area = folder.life_area
    @root_goal = folder.root_goal
    @journey = folder.life_journey ||
               current_user.life_journeys.active.find_by(life_area_id: folder.life_area_id) ||
               current_user.primary_focused_journey
  end

  private

  # "Edit camp" on Mountain: refresh the tents, the Next card and "Your camps" without a reload.
  def prepare_camp_edit_refresh!(goal)
    return unless goal.project? && goal.parent&.plan?

    journey = current_user.life_journeys.active.find_by(id: goal.life_journey_id) || @journey
    return if journey.blank?

    @edited_camp = goal
    assign_camp_arrangement_trail_refresh!(plan: goal.parent, journey: journey)
  end

  def after_destroy_path(area_id:, parent_id:, was_plan: false, was_project: false, next_plan_id: nil, next_focus_id: nil, plan_id: nil, goal_id: nil)
    journey = current_user.life_journeys.active.find_by(life_area_id: area_id) ||
              current_user.primary_focused_journey
    return new_life_journey_path(life_area_id: area_id) if journey.blank?

    if was_plan
      return life_journey_path(journey, goal_id: parent_id, plan_id: next_plan_id)
    end

    if was_project
      return life_journey_path(
        journey,
        goal_id: goal_id,
        plan_id: plan_id || parent_id,
        focus_id: next_focus_id || plan_id || parent_id
      )
    end

    strategy_redirect_path(area_id: area_id, focus_id: parent_id)
  end

  # Prefer the next sibling plan; otherwise the previous one. Nil when none remain.
  def next_sibling_plan_id(plan)
    parent = plan.parent
    return if parent.blank?

    siblings = parent.children.select { |c| c.plan? && !c.holding? }.sort_by { |p| [ p.position.to_i, p.id ] }
    index = siblings.index { |p| p.id == plan.id }
    return if index.nil?

    remaining = siblings.reject { |p| p.id == plan.id }
    return if remaining.empty?

    remaining[index] || remaining[index - 1] || remaining.first
  end

  def move_day_sibling!(goal, direction)
    return unless %w[up down].include?(direction)
    return unless goal.day? && !goal.completed?

    siblings = current_user.strategy_goals
      .where(parent_id: goal.parent_id, horizon: "day")
      .to_a
      .reject(&:holding?)
      .reject(&:completed?)
      .sort_by { |row| [ row.position.to_i, row.id ] }
    index = siblings.index { |row| row.id == goal.id }
    return if index.nil?

    swap_index = direction == "up" ? index - 1 : index + 1
    return if swap_index.negative? || swap_index >= siblings.size

    other = siblings[swap_index]
    StrategyGoal.transaction do
      pos_a = goal.position
      pos_b = other.position
      if pos_a == pos_b
        siblings.each_with_index { |row, i| row.update_column(:position, i) }
        goal.reload
        other.reload
        pos_a = goal.position
        pos_b = other.position
      end
      goal.update_column(:position, pos_b)
      other.update_column(:position, pos_a)
    end
    goal.reload
  end

  # Prefer the next sibling camp; otherwise the previous one.
  def next_sibling_project_id(project)
    parent = project.parent
    return if parent.blank?

    siblings = parent.children.select { |c| c.project? && !c.holding? }.sort_by { |p| [ p.position.to_i, p.id ] }
    index = siblings.index { |p| p.id == project.id }
    return if index.nil?

    (siblings[index + 1] || (index.positive? ? siblings[index - 1] : nil))&.id
  end

  def after_update_path(goal)
    journey = current_user.life_journeys.active.find_by(life_area_id: goal.life_area_id) ||
              current_user.primary_focused_journey
    return new_life_journey_path(life_area_id: goal.life_area_id) if journey.blank?

    # Keep Mountain focused on the renamed node so the new title is obvious.
    if goal.goal?
      return life_journey_path(journey, goal_id: goal.id)
    end

    if goal.plan?
      return life_journey_path(journey, goal_id: goal.parent_id, plan_id: goal.id)
    end

    if goal.day?
      category = goal.parent
      plan = category&.parent if category&.parent&.plan?
      plan ||= category&.ancestor_chain&.reverse&.find(&:plan?)
      root = goal.root_goal
      return life_journey_path(
        journey,
        goal_id: root&.id,
        plan_id: plan&.id,
        focus_id: category&.id
      )
    end

    if goal.project?
      plan = goal.parent&.plan? ? goal.parent : goal.ancestor_chain.reverse.find(&:plan?)
      return life_journey_path(
        journey,
        goal_id: goal.root_goal&.id,
        plan_id: plan&.id,
        focus_id: goal.id
      )
    end

    strategy_redirect_path(area_id: goal.life_area_id, focus_id: goal.parent_id)
  end

  def require_planning_v2
    return if current_user.planning_v2?

    redirect_to life_area_selections_path
  end

  def set_life_area
    @life_area = current_user.life_areas.find(params.require(:life_area_id))
  end

  def find_parent
    return if params[:parent_id].blank?

    current_user.strategy_goals.find(params[:parent_id])
  end

  def seed_win_requested?
    params[:seed_win].to_s == "1"
  end

  def seed_win_allowed?(parent)
    return false unless parent&.project?

    parent.children.select(&:day?).reject(&:holding?).none? { |battle| camp_battle_open?(battle) }
  end

  def camp_battle_open?(battle)
    if battle.repeat_recurring?
      todo = current_user.daily_todos.for_day.find_by(strategy_goal_id: battle.id)
      return todo.blank? || todo.completed_at.blank?
    end

    battle.completed_at.blank?
  end

  # Path-level project quantity targets. Only applied when the form includes
  # track_quantity (section create/edit). Never touches current_amount.
  def apply_quantity_params!(goal)
    return unless params.key?(:track_quantity) || params.key?(:quantity_kind)

    kind = params[:quantity_kind].to_s.presence || "none"
    tracking =
      if params.key?(:track_quantity)
        ActiveModel::Type::Boolean.new.cast(params[:track_quantity])
      else
        %w[up down range].include?(kind)
      end

    unless tracking
      goal.quantity_kind = "none" if goal.has_attribute?(:quantity_kind)
      goal.target_amount = nil
      goal.unit = nil
      goal.range_min = nil if goal.has_attribute?(:range_min)
      goal.range_max = nil if goal.has_attribute?(:range_max)
      return
    end

    kind = "up" if kind == "none" && tracking
    kind = "none" unless StrategyGoal::QUANTITY_KINDS.include?(kind)
    goal.quantity_kind = kind if goal.has_attribute?(:quantity_kind)
    goal.unit = params[:unit].to_s.strip.presence
    goal.unit ||= "pages" if goal.day? && tracking

    case kind
    when "range"
      goal.range_min = params[:range_min].presence
      goal.range_max = params[:range_max].presence
      goal.target_amount = goal.range_max
    when "up", "down"
      goal.target_amount = params[:target_amount].presence
      goal.range_min = nil if goal.has_attribute?(:range_min)
      goal.range_max = nil if goal.has_attribute?(:range_max)
    else
      goal.target_amount = nil
      goal.range_min = nil if goal.has_attribute?(:range_min)
      goal.range_max = nil if goal.has_attribute?(:range_max)
    end

    goal.quantity_goal = params[:quantity_goal].to_s.presence if goal.has_attribute?(:quantity_goal)
  end

  # Leaf-quest accent. color_key and/or free accent_hex from the V4 composer.
  def apply_color_key_params!(goal)
    if params.key?(:accent_hex)
      goal.accent_hex = params[:accent_hex].to_s.strip.presence
    end
    return unless params.key?(:color_key)

    goal.color_key = params[:color_key].to_s.strip.presence
  end

  def apply_camp_mode_params!(goal)
    return unless params.key?(:camp_mode)

    mode = params[:camp_mode].to_s
    goal.camp_mode = StrategyGoal::CAMP_MODES.include?(mode) ? mode : "battles"
  end

  # Mountain V4 camp placement (0–1 fractions on the photo trail).
  def apply_trail_params!(goal)
    return unless params.key?(:trail_x) || params.key?(:trail_y)

    goal.trail_x = params[:trail_x].presence
    goal.trail_y = params[:trail_y].presence
    return if goal.trail_x.blank? || goal.trail_y.blank?

    slot = MountainTrailHelper::AutoSlot.snap(goal.trail_x, goal.trail_y)
    goal.trail_x = slot[:trail_x]
    goal.trail_y = slot[:trail_y]
  end

  # "Aim for a date": empty takes the date away, a date we can't read changes nothing.
  def apply_aim_on_param!(goal)
    return unless params.key?(:aim_on)

    goal.aim_on = params[:aim_on].presence && Date.iso8601(params[:aim_on].to_s)
  rescue ArgumentError
    nil
  end

  def new_terrace_stage_requested?
    params[:new_terrace_stage].present?
  end

  # Terraced map: new camps land on the open stage ledge.
  def assign_open_stage!(goal)
    return unless goal.project?

    parent = goal.parent
    return if parent.blank?

    siblings = parent.children.select do |child|
      child.project? && !child.holding? && child != goal
    end
    incomplete = siblings.reject(&:completed?)

    goal.stage =
      if incomplete.any?
        incomplete.map { |project| project.stage.to_i }.min
      else
        max_stage = siblings.map { |project| project.stage.to_i }.max
        max_stage.nil? ? 0 : max_stage + 1
      end
  end

  # Legacy auto trail slot — kept for fallback list coords when trail_x/y blank.
  def assign_auto_trail_slot!(goal)
    return unless goal.project?
    return if goal.trail_x.present? && goal.trail_y.present?

    siblings = incomplete_path_siblings(goal)
    slot = MountainTrailHelper::AutoSlot.call(index: siblings.size, total: siblings.size + 1)
    goal.trail_x = slot[:trail_x]
    goal.trail_y = slot[:trail_y]
  end

  def incomplete_path_siblings(goal)
    parent = goal.parent
    return [] if parent.blank?

    parent.children.select do |child|
      child.project? && !child.holding? && !child.completed? && child != goal
    end
  end

  # Optional Today window — stored on the cascaded DailyTodo, not on strategy_goals.
  def apply_cascaded_todo_times!(goal)
    start_time = params[:start_time].presence
    end_time = params[:end_time].presence
    return if start_time.blank? && end_time.blank?

    date = goal.scheduled_on.presence || Date.current
    todo = current_user.daily_todos.find_by(strategy_goal_id: goal.id, scheduled_on: date)
    return if todo.blank?

    todo.update(start_time: start_time, end_time: end_time)
  end

  # Short-lived undo snapshot for Mountain toast (flat node only).
  def stash_destroyed_goal!(goal)
    reparented_battle_ids =
      if goal.project?
        Strategy::Progress.battles_under(goal).map(&:id)
      else
        []
      end

    session[:last_destroyed_goal] = {
      "user_id" => current_user.id,
      "stamped_at" => Time.current.to_i,
      "old_id" => goal.id,
      "reparented_battle_ids" => reparented_battle_ids,
      "attrs" => {
        "title" => goal.title,
        "horizon" => goal.horizon,
        "parent_id" => goal.parent_id,
        "life_area_id" => goal.life_area_id,
        "life_journey_id" => goal.life_journey_id,
        "user_id" => goal.user_id,
        "position" => goal.position,
        "stage" => goal.stage,
        "due_on" => goal.due_on,
        "aim_on" => goal.aim_on,
        "aim_asked_for" => goal.aim_asked_for,
        "completed_at" => goal.completed_at,
        "manually_completed_at" => goal.manually_completed_at,
        "scheduled_on" => goal.scheduled_on,
        "repeat" => goal.repeat,
        "repeat_weekdays" => goal.repeat_weekdays,
        "color_key" => goal.color_key,
        "accent_hex" => (goal.has_attribute?(:accent_hex) ? goal.accent_hex : nil),
        "camp_mode" => (goal.has_attribute?(:camp_mode) ? goal.camp_mode : "battles"),
        "trail_x" => goal.trail_x,
        "trail_y" => goal.trail_y,
        "target_amount" => goal.target_amount,
        "unit" => goal.unit,
        "quantity_kind" => (goal.has_attribute?(:quantity_kind) ? goal.quantity_kind : "none"),
        "range_min" => (goal.has_attribute?(:range_min) ? goal.range_min : nil),
        "range_max" => (goal.has_attribute?(:range_max) ? goal.range_max : nil),
        "quantity_goal" => (goal.has_attribute?(:quantity_goal) ? goal.quantity_goal : nil),
        "holding" => false
      }
    }
    flash[:trail_undo] = {
      title: I18n.t("strategy.rpg.trail.deleted_toast", title: goal.title),
      restore: true
    }
  end

  def parse_due_on(kind, parent)
    case kind
    when "goal"
      raw = params[:due_on].presence
      raw ? Date.parse(raw.to_s) : Strategy::YearCycle.default_goal_due
    when "plan", "project"
      raw = params[:due_on].presence
      raw ? Date.parse(raw.to_s) : parent&.due_on
    end
  rescue ArgumentError, TypeError
    kind == "goal" ? Strategy::YearCycle.default_goal_due : parent&.due_on
  end

  def parse_scheduled_on(kind)
    return unless kind == "day"

    Date.parse(params[:scheduled_on].presence || Date.current.to_s)
  rescue ArgumentError, TypeError
    Date.current
  end

  def parse_repeat(kind)
    return "none" unless kind == "day"

    value = params[:repeat].to_s
    StrategyGoal::REPEAT_KINDS.include?(value) ? value : "none"
  end

  def apply_repeat_weekdays!(goal)
    return unless goal.day?
    return unless params.key?(:repeat_weekdays) || params[:repeat].to_s == "weekly"

    weekdays = Array(params[:repeat_weekdays]).map(&:to_i).select { |w| (0..6).cover?(w) }.uniq
    goal.repeat_weekdays = weekdays
  end

  # Day goals require a date — "later" / blank moves practice off today (tomorrow).
  def parse_day_schedule_param(raw)
    value = raw.to_s.strip
    return Date.current + 1.day if value.blank? || value == "later"

    Date.parse(value)
  rescue ArgumentError, TypeError
    Date.current
  end

  def next_position(parent, kind)
    scope = current_user.strategy_goals.where(life_area_id: @life_area.id).for_kind(kind)
    scope = parent ? scope.where(parent_id: parent.id) : scope.roots
    (scope.maximum(:position) || -1) + 1
  end

  def redirect_focus_id(goal)
    case goal.kind
    when "goal" then goal.id
    when "plan" then goal.id # Open the new plan's camp notebook, not the parent goal
    when "project" then goal.id # Keep Mountain on the camp just created
    when "day" then goal.parent_id # Stay inside the Practice Category
    else goal.parent_id
    end
  end

  # Keep Destination + Path context after create so the new node is visible.
  def create_redirect_params(goal)
    case goal.kind
    when "goal"
      { focus_id: goal.id, goal_id: goal.id }
    when "plan"
      { focus_id: goal.id, goal_id: goal.parent_id, plan_id: goal.id }
    when "project"
      plan = goal.parent&.plan? ? goal.parent : goal.ancestor_chain.reverse.find(&:plan?)
      {
        focus_id: goal.id,
        goal_id: goal.root_goal&.id,
        plan_id: plan&.id
      }
    when "day"
      category = goal.parent
      plan = category&.parent if category&.parent&.plan?
      plan ||= category&.ancestor_chain&.reverse&.find(&:plan?)
      {
        focus_id: category&.id,
        goal_id: goal.root_goal&.id,
        plan_id: plan&.id
      }
    else
      { focus_id: redirect_focus_id(goal) }
    end
  end

  def create_notice(goal, celebration)
    celebration[:notice].presence
  end

  # Archive the hollow journey, then focus another climb or send the player to My world.
  def land_after_root_goal_destroy!(journey)
    if journey.present?
      journey.update!(status: "archived", focus_position: nil)
    end
    Goals::Current.clear_cache!(user: current_user)

    next_journey = current_user.life_journeys.with_destination.order(:id).first
    if next_journey
      Focus::SetJourneys.call(user: current_user, journey_ids: [ next_journey.id ])
      life_journey_path(next_journey)
    else
      world_path
    end
  end

  def strategy_redirect_path(area_id: @life_area&.id, focus_id: nil, goal_id: nil, peek: nil, sheet: nil, plan_id: nil)
    area_id ||= current_user.primary_focused_journey&.life_area_id
    journey = current_user.life_journeys.with_destination.find_by(life_area_id: area_id) ||
              current_user.life_journeys.with_destination.order(:id).first ||
              current_user.primary_focused_journey
    if journey
      life_journey_path(
        journey,
        focus_id: focus_id,
        goal_id: goal_id,
        plan_id: plan_id,
        peek: peek,
        sheet: sheet
      )
    else
      new_life_journey_path(life_area_id: area_id)
    end
  end

  def fail_redirect(message, area_id: @life_area&.id, focus_id: nil, goal_id: nil)
    redirect_to strategy_redirect_path(area_id: area_id, focus_id: focus_id, goal_id: goal_id, peek: 1),
                alert: message, status: :see_other
  end

  def prepare_world_for!(node, focus_id:)
    prepare_world_for_area!(node.life_area_id, focus_id: focus_id)
  end

  def prepare_world_for_area!(area_id, focus_id:)
    @journey = current_user.life_journeys.active.find_by(life_area_id: area_id) ||
               current_user.primary_focused_journey
    return if @journey.blank?

    @goals = current_user.strategy_goals.for_area(area_id).ordered.includes(:parent, children: { children: :children })
    @goal = Goals::Current.goal_for(user: current_user, journey: @journey)
    @focus = focus_id.present? ? @goals.find { |g| g.id == focus_id.to_i } : @goal
    @focus ||= @goal
    if @focus&.month? || @focus&.week?
      @focus = @focus.ancestor_chain.reverse.find { |n| n.project? || n.plan? || n.goal? } || @goal
    end
    @focus = @goal if @focus&.holding?
    @branch_plan, @branch_project = branch_for(@focus)
    @today_battles = today_battles_for(@focus || @goal)
    @today_battle = @today_battles.find { |b| b.completed_at.blank? } || @today_battles.first
    @mountain = Strategy::Mountain.for(goal: @goal)
    Climb::Streak.reconcile!(user: current_user)
    @climb_streak = Climb::Streak.status(user: current_user)
    @mountain_ready = Strategy::HierarchyReady.call(user: current_user, goal: @goal)
    @next_up = nil
    @sheet_node = @created || @updated || @focus
    @open_peek = false
    @open_sheet = false
    @force_notebook = @created&.plan? || @created&.goal?
    @upcoming_battle = Strategy::UpcomingBattle.for(user: current_user, journey: @journey)
    @notebook_guide =
      if @goal.blank?
        nil
      elsif @goal.children.select { |c| c.plan? && !c.holding? }.empty?
        :add_first_plan
      elsif !@mountain_ready
        :keep_building
      elsif @upcoming_battle.present?
        :tomorrow
      else
        :fight_today
      end
  end

  def branch_for(focus)
    plan =
      if focus&.plan?
        focus
      elsif focus&.project?
        focus.parent
      elsif focus&.day?
        focus.parent&.parent
      end
    project =
      if focus&.project?
        focus
      elsif focus&.day?
        focus.parent
      end
    [ plan, project ]
  end

  def today_battles_for(focus)
    return [] if @goal.blank?

    root =
      if focus&.day? then focus.parent
      elsif focus&.project? then focus
      elsif focus&.plan? then focus
      else @goal
      end
    return [] if root.blank?

    Strategy::Progress.battles_under(root).select { |b| b.scheduled_on == Date.current }
  end
end
