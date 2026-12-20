# frozen_string_literal: true

module Dashboard
  # Shared Today battle-surface assigns for DashboardController#show_v2 and
  # commitment_gap turbo refreshes — keeps plan-route / timeline / anytime in sync.
  module TodaySurface
    extend ActiveSupport::Concern

    private

    # Assumes @journey is already set. When reconcile: true, runs streak/shield/miss
    # settlement then reloads todos (full Today page). Stream refreshes pass false
    # for a lighter rebuild from current DB state after a local create.
    def habits_local_day
      current_user.local_today
    end

    def assign_today_battle_surface!(reconcile: true)
      sync_today_battles! unless read_only_impersonation?

      current_user.association(:daily_todos).reset

      @mission = @journey.missions.for_day(Date.current).primary.incomplete.order(:id).first ||
                 @journey.missions.for_day(Date.current).primary.order(:id).first
      @strategy_goal = Goals::Current.goal_for(user: current_user, journey: @journey)
      @daily_todos = load_focused_day_todos(
        includes: { strategy_goal: [ :practice_tasks, :parent ] }
      )
      @open_todos = @daily_todos.reject(&:completed?)
      @done_todos = @daily_todos.select(&:completed?)
      @goal_card_camp = Today::CampProgress.call(
        user: current_user,
        journey: @journey,
        goal: @strategy_goal
      )
      assign_today_top_card!
      retire_plan_route_if_needed!
      @first_climb_needed = @strategy_goal.present? && @strategy_goal.children.for_kind("plan").not_holding.none?
      @show_plan_route = @first_climb_needed || plan_route_pending?
      @today_photo_basics = !@show_plan_route
      # Daily missions are not battles: photo Today lists and counts todos only.
      # @mission stays for the plan-route coach (plan_route_pending?).
      @battle_reward = @open_todos.sum { |t| t.lp_reward.to_i }
      @battle_open_count = @open_todos.size
      @battle_day_full = @open_todos.size >= GameRules::MAX_DAILY_TODOS
      @targets = @journey.journey_targets.active.ordered.to_a
      @closer =
        if @strategy_goal
          @strategy_goal.progress_percent.to_i
        else
          @journey.closer_percent.round
        end
      @mountain = Strategy::Mountain.for(goal: @strategy_goal)
      @strategy_handoff = Strategy::Handoff.for(user: current_user, journey: @journey)
      @empty_battle_cta = Today::EmptyBattleCta.for(journey: @journey, handoff: @strategy_handoff)
      @upcoming_battle = Strategy::UpcomingBattle.for(user: current_user, journey: @journey)
      @battle_total_count = @daily_todos.size
      @adventure_year = (@strategy_goal&.due_on || Strategy::YearCycle.default_goal_due).year

      if reconcile && !read_only_impersonation?
        Climb::Streak.reconcile!(user: current_user)
        Today::DayShield.reconcile!(user: current_user)
        Today::MissSettlement.apply!(user: current_user)
        @daily_todos = load_focused_day_todos(
          includes: [ :life_point_ledgers, { strategy_goal: [ :practice_tasks, :parent ] } ]
        )
        @open_todos = @daily_todos.reject(&:completed?)
        @done_todos = @daily_todos.select(&:completed?)
        @battle_open_count = @open_todos.size
        @battle_total_count = @daily_todos.size
      end

      assign_battles_waiting_count!
      assign_other_mountains!
      @partner_day_wins = ClimbTogether::PartnerDayWins.call(viewer: current_user)
      @today_cheer = HighFive.unseen_received_today(to_user: current_user)

      @timeline = Today::Timeline.build(user: current_user, todos: @open_todos)
      @habits = current_user.habits.active.on_home.ordered.includes(:daily_logs, :completions)
    end

    def load_focused_day_todos(includes:)
      Today::FocusedDayTodos.relation(
        user: current_user,
        journey: @journey,
        goal: @strategy_goal,
        on: Date.current
      ).includes(includes).ordered.to_a
    end

    # Finish-prompt camp for GET Today and the win stream: the focused current
    # open camp, not the camp of the battle just won.
    def today_camp_done_prompt_camp
      return if current_user.blank?

      journey = @journey || current_user.primary_focused_journey
      return if journey.blank?

      camp = Strategy::PathProject.resolve(user: current_user, journey: journey)
      return if camp.blank?

      camp = current_user.strategy_goals.find_by(id: camp.id)
      return if camp.blank? || camp.pages_mode? || camp.quantified?
      return unless helpers.mountain_trail_finish_camp_card?(camp, user: current_user)

      camp
    end

    def assign_today_camp_done_prompt!
      @camp_done_card = today_camp_done_prompt_camp
    end

    # Trail + lifetime stats for the Today top card. Camp-done line still reads
    # @camp_done_card, which GET Today and win streams assign after this.
    def assign_today_top_card!
      wins = Stats::BattleWins.call(user: current_user)
      @today_days_climbed = wins.days_won_total
      @today_battles_won = wins.all_time_total
      @today_camps_finished = Stats::FinishedPathCamps.total_count(user: current_user)
      @today_top_plan = today_top_card_plan
      @today_top_trail =
        if @today_top_plan.present?
          Strategy::Trail.for(plan: @today_top_plan)
        end
    end

    def today_top_card_plan
      return if @strategy_goal.blank?

      plans = @strategy_goal.children.select { |child| child.plan? && !child.holding? }
      plans = plans.sort_by { |plan| [ plan.position.to_i, plan.id ] }
      plans.find { |plan| !plan.completed? } || plans.first
    end

    def assign_battlefield_prompt!
      return unless @battlefield_health&.all_clear?

      @battlefield_prompt = Today::BattlefieldPrompt.call(
        health: @battlefield_health,
        battles_waiting_count: @battles_waiting_count,
        upcoming_battle: @upcoming_battle
      )
    end

    def assign_end_of_day!
      habits_gate = GameRules.habits_enabled?
      @end_of_day_ready = Today::EndOfDay.ready?(
        health: @battlefield_health,
        habits: @habits,
        habits_gate_enabled: habits_gate,
        habits_on: habits_local_day
      )
      day_closed = Today::BattlefieldDay.ended?(session)
      return unless @end_of_day_ready || day_closed

      @end_of_day_camps = Today::EndOfDay.open_camps(strategy_goal: @strategy_goal)
      @eod_planning_project = Today::EndOfDay.planning_project(user: current_user, journey: @journey)
      @eod_handoff_only = eod_handoff_only_step?(@strategy_handoff, @eod_planning_project)
      @tomorrow_battles = Today::EndOfDay.tomorrow_battles(user: current_user, journey: @journey)
      @eod_step = Today::EodFlow.step(
        session: session,
        end_of_day_ready: @end_of_day_ready,
        day_closed: day_closed
      )
    end

    def assign_today_habit_stream!
      @journey = current_user.primary_focused_journey
      return if @journey.blank?

      assign_today_battle_surface!(reconcile: false)
      @battlefield_health = Today::BattlefieldHealth.call(
        open_count: @battle_open_count,
        total_count: @battle_total_count,
        habits: @habits,
        habits_on: habits_local_day
      )
      @battlefield_day_ended = Today::BattlefieldDay.ended?(session)
      @climb_streak = Climb::Streak.status(user: current_user)
      assign_end_of_day!
      @recap_share = helpers.end_of_day_share_text(@battlefield_health)
    end

    def sync_today_battles!
      return if @journey.blank?
      return if read_only_impersonation?

      Strategy::CascadeToDaily.call(
        user: current_user,
        life_area: @journey.life_area,
        from: Date.current,
        to: Date.current
      )
    end

    def assign_battles_waiting_count!
      @battles_waiting_count =
        if @journey.blank?
          0
        else
          Today::BattlesWaiting.count(
            user: current_user,
            life_area: @journey.life_area,
            on: Date.current
          )
        end
    end

    def assign_other_mountains!
      @other_mountains = Today::OtherMountainsOpenCounts.call(
        user: current_user,
        focused_journey: @journey,
        date: Battles::WinsOnLocalDate.local_today_for(current_user)
      )
      photo_ids = @other_mountains.journeys.select(&:custom_photo?).map(&:journey_id)
      @other_mountain_journeys =
        if photo_ids.any?
          current_user.life_journeys.where(id: photo_ids).with_attached_mountain_photo.index_by(&:id)
        else
          {}
        end
    end

    def plan_route_pending?
      return false if @journey.blank?
      return false unless @journey.setup_flag(Onboarding::Run::ROUTE_FLAG) == "pending"
      return false if strategy_day_battles?

      @mission.present? && !@mission.completed?
    end

    def strategy_day_battles?
      return true if @daily_todos.any? { |t| t.tag.to_s == "strategy" || t.strategy_goal_id.present? }
      return false if @strategy_goal.blank?

      Strategy::Progress.battles_under(@strategy_goal).any?
    end

    def retire_plan_route_if_needed!
      return if read_only_impersonation?
      return if @journey.blank?
      return unless @journey.setup_flag(Onboarding::Run::ROUTE_FLAG) == "pending"
      return unless strategy_day_battles?

      flags = (@journey.setup_flags.presence || {}).stringify_keys.merge(Onboarding::Run::ROUTE_FLAG => "done")
      @journey.update_columns(setup_flags: flags, updated_at: Time.current)
      @journey.setup_flags = flags

      if @mission.present? && !@mission.completed?
        @mission.update!(status: "replaced")
        @mission = nil
      end
    end

    def eod_handoff_only_step?(handoff, planning_project)
      step = handoff&.dig(:step)
      handoff_steps = %i[summit_next_goal add_project add_plan lock_goal]
      return true if step.in?(handoff_steps)

      planning_project.blank?
    end
  end
end
