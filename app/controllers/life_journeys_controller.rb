# frozen_string_literal: true

class LifeJourneysController < ApplicationController
  include FirstTips::Assign
  before_action :require_planning_v2
  before_action :set_journey, only: %i[ show update ]

  NEW_GOAL_SESSION_KEY = :new_goal
  NEW_GOAL_STEPS = %w[goal camps].freeze

  def new
    if params[:cancel_repair].present?
      session.delete(NEW_GOAL_SESSION_KEY)
      redirect_to world_path, status: :see_other
      return
    end

    seed_empty_goal_repair_draft!
    @draft = new_goal_draft
    @step = params[:step].presence || "goal"
    @step = "goal" unless NEW_GOAL_STEPS.include?(@step)
    @repair_journey_id = @draft["repair_journey_id"]

    if @step == "camps" && @draft["goal"].to_s.strip.blank?
      redirect_to new_life_journey_path(
        ring: @draft["ring"].presence || params[:ring].presence,
        repair: @repair_journey_id
      ) and return
    end

    ring = @draft["ring"].presence || params[:ring].presence || "me"
    assign_new_goal_form!(ring: ring, journey: current_user.life_journeys.new)
    @setup_step_index = NEW_GOAL_STEPS.index(@step) + 1
    @setup_step_total = NEW_GOAL_STEPS.size
    @goal_title = @draft["goal"].to_s
    @camp_titles = Array(@draft["camp_titles"])
  end

  def create
    step = params[:step].to_s
    step = "goal" unless NEW_GOAL_STEPS.include?(step)

    case step
    when "goal"
      create_new_goal_name_step
    when "camps"
      create_new_goal_camps_step
    end
  end

  def show
    redirect_path = LifeJourneys::MountainShowRedirect.path_for(user: current_user, journey: @journey)
    return redirect_to redirect_path, status: :see_other if redirect_path

    prepare_strategy!
    return if performed?

    if @goal.blank?
      begin_empty_goal_repair!(@journey)
      redirect_to new_life_journey_path(step: "goal", repair: @journey.id), status: :see_other
      return
    end

    current_user.mark_first_tip_seen!("mountain") unless read_only_impersonation?
    assign_first_tip_for_mountain!
  end

  def update
    if params[:mountain_photo_intent].present?
      handle_mountain_photo!
      return
    end

    if params[:strategy_brief].present?
      @journey.update_strategy_brief!(params.require(:strategy_brief).permit(*LifeJourney::STRATEGY_BRIEF_KEYS))
      redirect_to life_journey_path(@journey, horizon: params[:horizon].presence || "brief"),
                  status: :see_other
      return
    end

    if params[:sync_today].present?
      created = Strategy::CascadeToDaily.call(user: current_user, life_area: @journey.life_area)
      notice =
        if created.positive?
          t("strategy.synced", count: created)
        else
          t("strategy.battle_ready")
        end
      redirect_to dashboard_path, notice: notice, status: :see_other
      return
    end

    # Legacy climb updates still accepted for API compatibility, but Journey UI no longer exposes them.
    if params[:closer_only].present?
      update_progress_only
      return
    end

    layer = params[:layer].to_s
    unless LifeJourney::CLIMB_LAYERS.include?(layer)
      climb_redirect(alert: t("journeys.climb.bad_layer")) and return
    end

    unless @journey.layer_unlocked?(layer)
      climb_redirect(alert: t("journeys.climb.locked")) and return
    end

    if params[:skip].present?
      skip_layer!(layer)
      return
    end

    save_layer!(layer)
  end

  private


  def handle_mountain_photo!
    intent = params[:mountain_photo_intent].to_s
    case intent
    when "upload"
      photo = params.dig(:life_journey, :mountain_photo)
      if photo.present?
        @journey.mountain_photo.attach(photo)
        redirect_to life_journey_path(@journey), status: :see_other
      else
        redirect_to life_journey_path(@journey), alert: t("strategy.rpg.trail.photo_missing"), status: :see_other
      end
    when "reset"
      @journey.mountain_photo.purge_later if @journey.mountain_photo.attached?
      redirect_to life_journey_path(@journey), status: :see_other
    else
      redirect_to life_journey_path(@journey), status: :see_other
    end
  end

  def set_journey
    @journey = current_user.life_journeys.find_by(id: params[:id])
    return if @journey

    fallback = current_user.primary_focused_journey || current_user.life_journeys.active.order(:id).first
    if fallback
      redirect_to life_journey_path(fallback), alert: t("journeys.missing_redirect"), status: :see_other
    else
      redirect_to new_life_journey_path, alert: t("journeys.missing_redirect"), status: :see_other
    end
  end

  def prepare_strategy!
    area = @journey.life_area
    if area.blank?
      redirect_to new_life_journey_path, alert: t("journeys.missing_redirect"), status: :see_other
      return
    end

    @goals = current_user.strategy_goals
      .for_area(area.id)
      .ordered
      .includes(:parent, :habit_project_links, :linked_habits, children: { children: :children })
    @root_goals = @goals.for_kind("goal").roots.to_a
    @goal = select_strategy_goal
    @year_due = @goal&.due_on.presence || Strategy::YearCycle.default_goal_due

    @focus =
      if params[:focus_id].present?
        @goals.find { |g| g.id == params[:focus_id].to_i }
      else
        @goal
      end

    # Legacy month/week focus redirects up to the nearest active parent.
    if @focus&.month? || @focus&.week?
      @focus = @focus.ancestor_chain.reverse.find { |n| n.project? || n.plan? || n.goal? } || @goal
    end
    @focus = @goal if @focus&.holding?

    @focus ||= @goal
    @level = strategy_level_for(@focus)
    @children = @focus ? @focus.children.reject(&:holding?).sort_by { |c| [ c.position.to_i, c.id ] } : []
    @siblings = strategy_siblings(@focus)
    @today_battles = today_battles_for(@focus || @goal)
    @today_battle = @today_battles.find { |b| b.completed_at.blank? } || @today_battles.first
    @crumbs = strategy_crumbs(@focus)
    @guided_step = guided_step
    @path_stages = strategy_path_stages
    @branch_plan, @branch_project = strategy_branch_for(@focus, @today_battle)
    @plan = select_strategy_plan
    @trail = Strategy::Trail.for(plan: @plan)
    @sheet_extra_camp = sheet_extra_camp_for_trail(@trail)
    preload_mountain_trail_done_today!
    # Mountain = planning. Allow focusing any camp on this Path (even battle-locked)
    # so newly created checkpoints stay visible after save. Today still owns fighting.
    @current_project =
      if @branch_project && @plan && planning_focus_on_path?(@branch_project, @plan)
        @branch_project
      else
        @trail.current_node&.record
      end
    @branch_plan = @plan if @plan
    @branch_project = @current_project if @current_project
    @mountain = strategy_mountain_payload
    Climb::Streak.reconcile!(user: current_user) unless read_only_impersonation?
    @climb_streak = Climb::Streak.status(user: current_user)
    @mountain_ready = strategy_mountain_ready?
    @next_up = strategy_next_up
    @sheet_node =
      if params[:node_id].present?
        @goals.find { |g| g.id == params[:node_id].to_i } || @focus
      else
        @focus
      end
    @sheet_node = @focus if @sheet_node&.holding?
    @open_sheet = params[:sheet].present?
    @open_peek = !@open_sheet && (params[:peek].present? || params[:node_id].present?)
    @force_notebook = params[:notebook].present?
    if @focus&.path_level_camp?
      linked = @focus.linked_habits.to_a
      @project_tracker_sparklines = linked.to_h { |habit| [ habit.id, habit.sparkline_amounts(days: 14) ] }
      linked_ids = linked.map(&:id)
      @linkable_habits_for_focus = current_user.habits.active.ordered.reject { |h| linked_ids.include?(h.id) }
    else
      @project_tracker_sparklines = {}
      @linkable_habits_for_focus = []
    end
    @upcoming_battle = Strategy::UpcomingBattle.for(user: current_user, journey: @journey)
    @first_climb_needed = @goal.present? && @goal.children.none? { |c| c.plan? && !c.holding? }
    @notebook_guide =
      if @first_climb_needed
        nil
      elsif @goal.blank?
        nil
      elsif !@mountain_ready
        :keep_building
      elsif @upcoming_battle.present?
        :tomorrow
      else
        :fight_today
      end
  end

  # One deep-linked camp sheet (open_camp, then focus_id) without putting finished camps on the map.
  def sheet_extra_camp_for_trail(trail)
    return nil if trail.blank? || @plan.blank?

    existing_ids = helpers.mountain_trail_sheet_camp_ids(trail)
    candidate_param = params[:open_camp].presence || params[:focus_id].presence
    return nil if candidate_param.blank?

    camp = @goals.find { |g| g.id == candidate_param.to_i }
    return nil unless camp&.project?
    return nil if camp.holding?
    return nil unless camp.parent_id == @plan.id
    return nil if existing_ids.include?(camp.id)

    camp
  end

  def preload_mountain_trail_done_today!
    projects = Array(@trail&.nodes).filter_map(&:record).reject(&:holding?)
    battles = projects.flat_map { |project| Array(project.children).select { |child| child.day? && !child.holding? } }
    helpers.mountain_trail_preload_done_today!(current_user, battles)
  end

  def strategy_branch_for(focus, today_battle)
    plan =
      if focus&.plan?
        focus
      elsif focus&.project? || focus&.day?
        focus.ancestor_chain.reverse.find { |n| n.plan? && !n.holding? }
      end
    project =
      if focus&.project? && !focus.holding?
        focus
      elsif focus&.day?
        focus.parent unless focus.parent&.holding?
      end

    # Keep Goal summit map clean: don't auto-place a Project tent from today's battle.
    # Plan can still light from today's climb so the trail reads "where am I".
    if plan.nil? && today_battle&.parent && (focus.blank? || focus.goal?)
      plan = today_battle.ancestor_chain.reverse.find { |n| n.plan? && !n.holding? }
    end

    [ plan, project ]
  end

  # Nested checkpoints are fight-playable when their plan-level ancestor is current/done.
  def nested_checkpoint_playable?(project, plan)
    return false if project.blank? || plan.blank?

    plan_level = plan_level_checkpoint(project, plan)
    return false unless plan_level

    trail_node_playable?(plan_level)
  end

  # Planning focus: any project that belongs on this Path (trail camp or nested under one).
  def planning_focus_on_path?(project, plan)
    return false if project.blank? || plan.blank? || !project.project?

    plan_level_checkpoint(project, plan).present?
  end

  def plan_level_checkpoint(project, plan)
    node = project
    while node&.project?
      return node if node.parent_id == plan.id

      node = node.parent
    end
    nil
  end

  def strategy_mountain_ready?
    Strategy::HierarchyReady.call(user: current_user, goal: @goal)
  end

  def strategy_path_stages
    keys = %w[goal plans projects battle]
    current =
      case @guided_step
      when 1 then "goal"
      when 2 then "plans"
      when 3 then "projects"
      else "battle"
      end

    keys.map do |key|
      {
        key: key,
        label: I18n.t("strategy.path.#{key}"),
        state: path_stage_state(key, current, keys)
      }
    end
  end

  def path_stage_state(key, current, keys)
    ci = keys.index(current)
    ki = keys.index(key)
    return :current if key == current
    return :done if ki < ci

    :upcoming
  end

  def strategy_next_up
    if @goal.nil?
      return {
        key: :create_goal,
        title: I18n.t("strategy.questions.goal"),
        hint: I18n.t("strategy.next_up.create_goal_hint"),
        cta: I18n.t("strategy.next_up.create_goal_cta"),
        placeholder: I18n.t("strategy.goal_placeholder"),
        examples: [ I18n.t("strategy.next_up.example_goal") ],
        form: { horizon: "goal", parent_id: nil }
      }
    end

    # Inside a path-level camp: days hang here directly.
    if @focus&.project?
      battles = @children.select(&:day?)
      if battles.empty?
        return mountain_ready_next_up if @mountain_ready

        return {
          key: :add_battle,
          title: I18n.t("strategy.questions.battle"),
          hint: I18n.t("strategy.next_up.add_battle_hint"),
          cta: I18n.t("strategy.next_up.add_battle_cta"),
          placeholder: I18n.t("strategy.battle_placeholder"),
          examples: [ I18n.t("strategy.next_up.example_battle") ],
          form: { horizon: "day", parent_id: @focus.id, scheduled_on: Date.current }
        }
      end

      return mountain_ready_next_up if @mountain_ready

      return {
        key: :add_battle,
        title: I18n.t("strategy.questions.battle"),
        hint: I18n.t("strategy.next_up.add_another_battle_hint"),
        cta: I18n.t("strategy.next_up.add_another_battle_cta"),
        placeholder: I18n.t("strategy.battle_placeholder"),
        examples: [ I18n.t("strategy.next_up.example_battle") ],
        form: { horizon: "day", parent_id: @focus.id, scheduled_on: Date.current }
      }
    end

    if @mountain_ready && (@today_battles.any? || @level == "plans")
      return mountain_ready_next_up
    end

    if @level == "plans"
      plans = @children.select { |c| c.plan? && !c.holding? }
      if plans.empty?
        return {
          key: :add_plan,
          title: I18n.t("strategy.questions.plan"),
          hint: I18n.t("strategy.next_up.add_plan_hint"),
          cta: I18n.t("strategy.next_up.add_plan_cta"),
          placeholder: I18n.t("strategy.plan_placeholder"),
          examples: [ I18n.t("strategy.next_up.example_plan") ],
          form: { horizon: "plan", parent_id: @goal.id }
        }
      end

      target = plans.min_by { |p| p.progress_percent }
      return {
        key: :open_child,
        title: I18n.t("strategy.next_up.open_plan_title", title: target.title),
        hint: I18n.t("strategy.next_up.open_plan_hint"),
        cta: I18n.t("strategy.next_up.enter_plan_cta"),
        href: life_journey_path(@journey, focus_id: target.id),
        zoom: true
      }
    end

    if @level == "projects" && @focus&.plan?
      projects = @children.select { |c| c.project? && !c.holding? }
      if projects.empty?
        return {
          key: :add_project,
          title: I18n.t("strategy.questions.project"),
          hint: I18n.t("strategy.next_up.add_project_hint"),
          cta: I18n.t("strategy.next_up.add_project_cta"),
          placeholder: I18n.t("strategy.project_placeholder"),
          examples: [ I18n.t("strategy.next_up.example_project") ],
          form: { horizon: "project", parent_id: @focus.id }
        }
      end

      target = projects.min_by { |p| p.progress_percent }
      return {
        key: :open_child,
        title: I18n.t("strategy.next_up.open_child_title", title: target.title),
        hint: I18n.t("strategy.next_up.open_child_hint"),
        cta: I18n.t("strategy.next_up.open_project_cta"),
        href: life_journey_path(@journey, focus_id: target.id),
        zoom: true
      }
    end

    if @today_battles.any?
      mountain_ready_next_up
    else
      {
        key: :keep_building,
        title: I18n.t("strategy.next_up.keep_building_title"),
        hint: I18n.t("strategy.next_up.keep_building_hint"),
        cta: I18n.t("strategy.next_up.keep_building_cta"),
        anchor: "strategy-quests"
      }
    end
  end

  def mountain_ready_next_up
    {
      key: :go_today,
      title: I18n.t("strategy.next_up.mountain_ready_title"),
      hint: I18n.t("strategy.next_up.mountain_ready_hint"),
      cta: I18n.t("strategy.next_up.fight_today_cta"),
      sync_today: true
    }
  end

  def strategy_level_for(node)
    return "goal" if node.blank?

    case node.kind
    when "goal" then "plans"
    when "plan" then "projects"
    when "project" then "battles"
    else "battles"
    end
  end

  def guided_step
    return 1 if @goal.blank?
    return 2 if @goal.children.for_kind("plan").not_holding.none?

    plan_ids = @goal.children.for_kind("plan").not_holding.select(:id)
    return 3 if StrategyGoal.where(parent_id: plan_ids).for_kind("project").not_holding.none?
    return 4 if Strategy::Progress.battles_under(@goal).none?

    5
  end

  def today_battles_for(node)
    return [] if node.blank?

    root = node.goal? ? node : node.root_goal
    return [] if root.blank?

    Strategy::Progress.battles_under(root).select { |b| b.scheduled_on == Date.current }
  end

  def select_strategy_goal
    if params[:goal_id].present?
      found = @root_goals.find { |g| g.id == params[:goal_id].to_i }
      return found if found
    end

    if params[:focus_id].present?
      focus = @goals.find { |g| g.id == params[:focus_id].to_i }
      root = focus&.root_goal
      return root if root&.goal?
    end

    Goals::Current.goal_for(user: current_user, journey: @journey, goal_id: params[:goal_id])
  end

  def select_strategy_plan
    plans = @goal ? @goal.children.select { |c| c.plan? && !c.holding? }.sort_by { |p| [ p.position.to_i, p.id ] } : []
    return nil if plans.empty?

    if params[:plan_id].present?
      found = plans.find { |p| p.id == params[:plan_id].to_i }
      return found if found
    end

    return @branch_plan if @branch_plan && plans.any? { |p| p.id == @branch_plan.id }

    plans.find { |p| !p.completed? } || plans.first
  end

  def trail_node_playable?(project)
    return false if @trail.blank? || project.blank?

    node = @trail.nodes.find { |n| n.id == project.id }
    node && (node.state == :current || node.state == :done)
  end

  def strategy_mountain_payload
    if @plan
      {
        stage: trail_stage_for(@trail),
        progress: @trail.progress,
        flags: @trail.nodes.count { |n| n.state == :done },
        label: @trail.label
      }
    else
      Strategy::Mountain.for(goal: @goal)
    end
  end

  def trail_stage_for(trail)
    return :empty if trail.blank? || trail.nodes.empty?
    return :summit if trail.progress >= 100
    return :flags if trail.nodes.any? { |n| n.state == :done }
    return :camp if trail.nodes.any?

    :trail
  end

  def strategy_crumbs(node)
    return [] if node.blank?

    ([ node ] + node.ancestor_chain.reverse).reverse.reject(&:holding?).map do |n|
      { id: n.id, title: n.title, kind: n.kind }
    end
  end

  # Peer plans under the same goal, or peer projects under the same plan.
  def strategy_siblings(focus)
    return [] unless focus&.plan? || focus&.project?
    return [] if focus.parent_id.blank?

    @goals.select { |g| g.parent_id == focus.parent_id && g.kind == focus.kind && !g.holding? }
  end

  def prepare_climb!
    @today_mission = @journey.missions.for_day(Date.current).primary.order(:id).first
    @today_todos = current_user.daily_todos.for_day(Date.current).ordered.to_a
    @targets = @journey.journey_targets.ordered.to_a
    @journey.bootstrap_setup_flags_from_content!(
      today_mission: @today_mission,
      today_todos: @today_todos
    )
    @journey.reload
    @focus_layer = params[:edit].presence || @journey.first_open_layer
    @unlocked_layer = flash[:unlocked_layer]
  end

  # 303 so Turbo Drive follows PATCH/POST with a real HTML GET (not a stuck TURBO_STREAM paint).
  def climb_redirect(options = {})
    path = options.delete(:to) || life_journey_path(@journey)
    redirect_to path, **options, status: :see_other
  end

  def update_progress_only
    closer = params.dig(:life_journey, :closer_percent)
    if closer.present?
      @journey.update!(gap_percent: (100.0 - closer.to_f).clamp(0, 100).round(2))
    end
    climb_redirect
  end

  def skip_layer!(layer)
    unless LifeJourney::SKIPPABLE_LAYERS.include?(layer)
      climb_redirect(alert: t("journeys.climb.cannot_skip")) and return
    end

    @journey.mark_layer!(layer, "skipped")
    next_layer = next_after(layer)
    flash[:unlocked_layer] = next_layer
    climb_redirect(
      to: life_journey_path(@journey, edit: next_layer),
      status: :see_other
    )
  end

  def save_layer!(layer)
    if LifeJourney::LIST_LAYERS.key?(layer)
      save_list_layer!(layer)
      return
    end

    if layer == "today"
      save_today_layer!
      return
    end

    attrs = layer_params(layer)

    if layer == "goal" && attrs[:title].to_s.strip.blank?
      climb_redirect(to: life_journey_path(@journey, edit: layer), alert: t("journeys.climb.need_goal")) and return
    end

    if layer == "scenes"
      if attrs[:ideal_scene].to_s.strip.blank? || attrs[:current_reality].to_s.strip.blank?
        climb_redirect(to: life_journey_path(@journey, edit: layer), alert: t("journeys.climb.need_scenes")) and return
      end
    end

    if %w[purpose policy finished].include?(layer)
      field = LifeJourney::LAYER_FIELDS.fetch(layer).first
      if attrs[field].to_s.strip.blank?
        climb_redirect(to: life_journey_path(@journey, edit: layer), alert: t("journeys.climb.need_layer")) and return
      end
    end

    @journey.assign_attributes(attrs)
    unless @journey.save
      prepare_climb!
      flash.now[:alert] = @journey.errors.full_messages.to_sentence
      render :show, status: :unprocessable_entity and return
    end
    @journey.mark_layer!(layer, "done")

    finish_layer!(layer)
  end

  def save_list_layer!(layer)
    attr = LifeJourney::LIST_LAYERS.fetch(layer)
    raw = params.dig(:life_journey, attr)
    entries =
      if raw.is_a?(Array) && raw.first.is_a?(ActionController::Parameters)
        raw
      elsif raw.is_a?(Array)
        # Parallel title + tags arrays from climb list UI
        titles = Array(params.dig(:life_journey, attr))
        tags = Array(params.dig(:life_journey, :"#{attr}_tags"))
        titles.each_with_index.map { |title, i| { title: title, tags: tags[i] } }
      else
        Array(raw)
      end

    items = entries
    if items.empty? || items.all? { |e| e.is_a?(String) ? e.blank? : e[:title].to_s.strip.blank? && e["title"].to_s.strip.blank? }
      # try structured
    end

    cleaned_preview = items.filter_map do |e|
      if e.is_a?(String)
        e.to_s.strip.presence
      else
        h = e.respond_to?(:to_unsafe_h) ? e.to_unsafe_h : e
        (h["title"] || h[:title]).to_s.strip.presence
      end
    end
    if cleaned_preview.empty?
      climb_redirect(to: life_journey_path(@journey, edit: layer), alert: t("journeys.climb.need_one_item")) and return
    end

    @journey.replace_list!(attr, items)
    @journey.mark_layer!(layer, "done")
    finish_layer!(layer)
  end

  def save_today_layer!
    mission_title = params.dig(:life_journey, :today_mission).to_s.strip
    titles = Array(params[:daily_todo_titles]).map { |t| t.to_s.strip }.compact_blank

    if titles.empty? && mission_title.blank?
      climb_redirect(to: life_journey_path(@journey, edit: "today"), alert: t("journeys.climb.need_today")) and return
    end

    if titles.size > GameRules::MAX_DAILY_TODOS
      climb_redirect(
        to: life_journey_path(@journey, edit: "today"),
        alert: t("dash.battle_day_full", max: GameRules::MAX_DAILY_TODOS)
      ) and return
    end

    sync_today_mission_title!(mission_title) if mission_title.present?
    replace_today_todos!(titles)
    @journey.mark_layer!("today", "done")
    finish_layer!("today")
  rescue ActiveRecord::RecordInvalid => e
    climb_redirect(to: life_journey_path(@journey, edit: "today"), alert: e.record.errors.full_messages.to_sentence)
  end

  def finish_layer!(layer)
    next_layer = next_after(layer)
    flash[:unlocked_layer] = next_layer
    climb_redirect(
      to: life_journey_path(@journey, edit: next_layer),
      status: :see_other
    )
  end

  def layer_params(layer)
    allowed = LifeJourney::LAYER_FIELDS.fetch(layer).dup
    allowed -= [ :today_mission ]
    params.fetch(:life_journey, {}).permit(*allowed)
  end

  def next_after(layer)
    idx = LifeJourney::CLIMB_LAYERS.index(layer.to_s)
    LifeJourney::CLIMB_LAYERS[idx + 1] || layer
  end

  def section_key(layer)
    {
      "goal" => "goal",
      "purpose" => "purpose",
      "policy" => "policy",
      "approach" => "approach",
      "program" => "program",
      "milestone" => "milestone",
      "scenes" => "ideal",
      "finished" => "finished",
      "today" => "today"
    }.fetch(layer.to_s)
  end

  def sync_today_mission_title!(title)
    title = title.to_s.strip
    return if title.blank?

    mission = @journey.missions.for_day(Date.current).primary.order(:id).first
    if mission && !mission.completed?
      mission.update!(title: title)
    elsif mission.nil?
      Missions::EnsureDaily.call(user: current_user, mission_title: title)
    end
  end

  def replace_today_todos!(titles)
    day = Date.current
    aspect = battle_aspect_key
    tags = Array(params[:daily_todo_tags])
    existing = current_user.daily_todos.for_day(day).ordered.to_a

    ActiveRecord::Base.transaction do
      titles.each_with_index do |title, index|
        tag = tags[index].to_s.split(/[,\s]+/).map { |t| t.strip.downcase }.compact_blank.first
        if (todo = existing[index])
          todo.update!(title: title, position: index, aspect_key: aspect, tag: tag)
        else
          current_user.daily_todos.create!(
            title: title,
            aspect_key: aspect,
            scheduled_on: day,
            position: index,
            lp_reward: GameRules::BATTLE_TODO_LP,
            tag: tag
          )
        end
      end

      existing.drop(titles.size).each(&:destroy!)
    end
  end

  def battle_aspect_key
    key = @journey.life_area.key.to_s
    return key if LifeArea::HOME_ASPECT_KEYS.include?(key)

    "career"
  end

  def assign_new_goal_form!(ring:, journey:)
    @rings = LifeArea.creatable_world_rings
    requested = ring.to_s
    @ring = @rings.include?(requested) ? requested : "me"
    @journey = journey
    @area_key = LifeArea.key_for_ring(@ring) || "self"
  end

  def create_new_goal_name_step
    ring = params[:ring].to_s
    goal = params.dig(:onboarding, :goal).to_s.strip
    goal = params[:goal].to_s.strip if goal.blank?
    repair_journey_id = trusted_repair_journey_id

    unless LifeArea.key_for_ring(ring)
      assign_new_goal_form!(ring: ring.presence || "me", journey: current_user.life_journeys.new)
      @step = "goal"
      @setup_step_index = 1
      @setup_step_total = NEW_GOAL_STEPS.size
      @goal_title = goal
      @camp_titles = []
      @repair_journey_id = repair_journey_id
      @draft = new_goal_draft.merge("ring" => @ring, "goal" => goal, "repair_journey_id" => repair_journey_id)
      flash.now[:alert] = t("my_world.rings.unknown")
      render :new, status: :unprocessable_entity
      return
    end

    if goal.blank?
      assign_new_goal_form!(ring: ring.presence || "me", journey: current_user.life_journeys.new)
      @step = "goal"
      @setup_step_index = 1
      @setup_step_total = NEW_GOAL_STEPS.size
      @goal_title = ""
      @camp_titles = []
      @repair_journey_id = repair_journey_id
      @draft = new_goal_draft.merge("ring" => @ring, "repair_journey_id" => repair_journey_id)
      @name_error = t("v2_onboarding.need_goal")
      render :new, status: :unprocessable_entity
      return
    end

    session[NEW_GOAL_SESSION_KEY] = {
      "user_id" => current_user.id,
      "ring" => ring,
      "goal" => goal,
      "camp_titles" => Array(new_goal_draft["camp_titles"]),
      "repair_journey_id" => repair_journey_id
    }.compact
    redirect_to new_life_journey_path({ step: "camps", repair: repair_journey_id }.compact)
  end

  def create_new_goal_camps_step
    draft = new_goal_draft
    ring = (params[:ring].presence || draft["ring"]).to_s
    goal = draft["goal"].to_s.strip
    titles = normalize_new_goal_camp_titles(
      camp_titles_from_params.presence || camp_titles_from_draft(draft)
    )
    claimed_repair_id = claimed_repair_journey_id
    repair_journey_id = trusted_repair_journey_id
    if claimed_repair_id.present? && repair_journey_id.blank?
      session.delete(NEW_GOAL_SESSION_KEY)
      redirect_to world_path, status: :see_other
      return
    end

    area_key = LifeArea.key_for_ring(ring)
    unless area_key
      assign_new_goal_form!(ring: ring.presence || "me", journey: current_user.life_journeys.new)
      @step = "goal"
      @setup_step_index = 1
      @setup_step_total = NEW_GOAL_STEPS.size
      @goal_title = goal
      @camp_titles = titles
      @repair_journey_id = repair_journey_id
      @draft = draft.merge("ring" => @ring, "goal" => goal, "repair_journey_id" => repair_journey_id)
      flash.now[:alert] = t("my_world.rings.unknown")
      render :new, status: :unprocessable_entity
      return
    end

    if goal.blank?
      redirect_to new_life_journey_path(ring: ring.presence, repair: repair_journey_id),
                  alert: t("v2_onboarding.need_goal") and return
    end

    if titles.empty?
      session[NEW_GOAL_SESSION_KEY] = draft.merge(
        "user_id" => current_user.id,
        "ring" => ring,
        "goal" => goal,
        "camp_titles" => [],
        "repair_journey_id" => repair_journey_id
      ).compact
      redirect_to new_life_journey_path(step: "camps", repair: repair_journey_id),
                  alert: t("v2_onboarding.need_camp") and return
    end

    if repair_journey_id.present?
      journey = current_user.life_journeys.find(repair_journey_id)

      if journey_root_goal(journey).present?
        session.delete(NEW_GOAL_SESSION_KEY)
        redirect_to life_journey_path(journey), status: :see_other
        return
      end

      Onboarding::ClimbSpine.call(
        user: current_user,
        goal_title: goal,
        camp_titles: titles,
        journey: journey,
        seed_battle: false,
        celebrate_goal: false,
        include_bootstrap_flag: false,
        first_camp_reveal_status: "done"
      )
      Goals::Current.clear_cache!(user: current_user)
      session.delete(NEW_GOAL_SESSION_KEY)
      redirect_to life_journey_path(journey)
      return
    end

    areas = LifeAreas::Select.call(user: current_user, keys: [ area_key ])
    area = areas.find { |row| row.key == area_key } ||
           current_user.life_areas.where(dream_id: nil).find_by!(key: area_key)

    result = Onboarding::ClimbSpine.call(
      user: current_user,
      goal_title: goal,
      camp_titles: titles,
      life_area: area,
      seed_battle: false,
      celebrate_goal: false,
      include_bootstrap_flag: false,
      first_camp_reveal_status: "done"
    )
    Goals::Current.clear_cache!(user: current_user)
    session.delete(NEW_GOAL_SESSION_KEY)
    redirect_to life_journey_path(result.journey)
  rescue Onboarding::ClimbSpine::Error, LifeAreas::Select::Error, ActiveRecord::RecordNotFound => e
    session[NEW_GOAL_SESSION_KEY] = {
      "user_id" => current_user.id,
      "ring" => ring,
      "goal" => goal,
      "camp_titles" => titles,
      "repair_journey_id" => repair_journey_id
    }.compact
    redirect_to new_life_journey_path(step: "camps", repair: repair_journey_id), alert: e.message
  end

  def new_goal_draft
    draft = (session[NEW_GOAL_SESSION_KEY] || {}).stringify_keys
    if draft["user_id"].present? && draft["user_id"].to_i != current_user.id
      session.delete(NEW_GOAL_SESSION_KEY)
      return {}
    end
    draft
  end

  def begin_empty_goal_repair!(journey)
    ring = journey.life_area&.world_ring.presence || "me"
    session[NEW_GOAL_SESSION_KEY] = {
      "user_id" => current_user.id,
      "repair_journey_id" => journey.id,
      "ring" => ring,
      "goal" => journey.title.to_s.strip,
      "camp_titles" => []
    }
  end

  def seed_empty_goal_repair_draft!
    repair_id = params[:repair].presence || new_goal_draft["repair_journey_id"]
    return if repair_id.blank?

    journey = current_user.life_journeys.find_by(id: repair_id)
    unless journey
      clear_repair_from_draft!
      return
    end

    if journey_root_goal(journey).present?
      session.delete(NEW_GOAL_SESSION_KEY)
      return
    end

    draft = new_goal_draft
    ring = draft["ring"].presence || journey.life_area&.world_ring.presence || "me"
    session[NEW_GOAL_SESSION_KEY] = {
      "user_id" => current_user.id,
      "repair_journey_id" => journey.id,
      "ring" => ring,
      "goal" => draft["goal"].presence || journey.title.to_s.strip,
      "camp_titles" => Array(draft["camp_titles"])
    }
  end

  def claimed_repair_journey_id
    new_goal_draft["repair_journey_id"].presence || params[:repair].presence
  end

  def trusted_repair_journey_id
    claimed = claimed_repair_journey_id
    return if claimed.blank?
    return claimed if current_user.life_journeys.exists?(id: claimed)

    nil
  end

  def clear_repair_from_draft!
    draft = new_goal_draft
    return if draft.blank?

    draft = draft.except("repair_journey_id")
    if draft.except("user_id").values.all?(&:blank?)
      session.delete(NEW_GOAL_SESSION_KEY)
    else
      session[NEW_GOAL_SESSION_KEY] = draft
    end
  end

  def journey_root_goal(journey)
    current_user.strategy_goals.for_kind("goal").roots.find_by(life_journey_id: journey.id)
  end

  def camp_titles_from_params
    from_onboarding = Array(params.dig(:onboarding, :camp_titles)).map(&:to_s).map(&:strip).reject(&:blank?)
    return from_onboarding if from_onboarding.any?

    Array(params[:camp_titles]).map(&:to_s).map(&:strip).reject(&:blank?)
  end

  def camp_titles_from_draft(draft)
    Array(draft["camp_titles"]).map(&:to_s).map(&:strip).reject(&:blank?)
  end

  def normalize_new_goal_camp_titles(camp_titles)
    seen = {}
    Array(camp_titles).map { |t| t.to_s.strip }.reject(&:blank?).each_with_object([]) do |title, list|
      next if seen[title.downcase]

      seen[title.downcase] = true
      list << title
    end.first(Onboarding::Bootstrap::MAX_CAMPS)
  end

  def require_planning_v2
    return if current_user.planning_v2?

    redirect_to life_area_selections_path, alert: t("journeys.need_v2")
  end
end
