# frozen_string_literal: true

require "test_helper"

class StrategyTrailTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    Onboarding::Run.call(
      user: @user,
      area_key: "career",
      title: "Ship LifePoints",
      ideal_scene: "App in production",
      current_reality: "Still building",
      next_win: "Launch Beta",
      today_mission: "Write one test",
      closer_percent: 20
    )
    @journey = @user.reload.primary_focused_journey
    @area = @journey.life_area
    @goal = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, horizon: "goal", title: "Debt free", position: 0
    )
    @plan = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @goal, horizon: "plan", title: "Legal", position: 0
    )
  end

  test "empty plan has no nodes" do
    trail = Strategy::Trail.for(plan: @plan)
    assert_equal 0, trail.progress
    assert_empty trail.nodes
  end

  test "sequential unlock marks first incomplete project as current" do
    first = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project", title: "Register", position: 0
    )
    second = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project", title: "Tax", position: 1
    )

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal :current, trail.nodes[0].state
    assert_equal :locked, trail.nodes[1].state
    assert_equal first.id, trail.current_node.id

    first.complete!
    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal :done, trail.nodes[0].state
    assert_equal :current, trail.nodes[1].state
    assert_equal second.id, trail.current_node.id
  end

  test "current_camp_for skips tracker-linked camp and returns sequential current" do
    tracker_camp = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Tracker", position: 0
    )
    real_current = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Real", position: 1
    )
    HabitProjectLink.create!(habit: habits(:one), strategy_goal: tracker_camp)

    assert tracker_camp.tracker_linked?
    assert_equal real_current, Strategy::Trail.current_camp_for(plan: @plan.reload)
    assert_equal :current, Strategy::Trail.for(plan: @plan.reload).nodes[1].state
  end

  test "progress mirrors plan percent" do
    a = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project", title: "A", position: 0
    )
    @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project", title: "B", position: 1
    )
    a.complete!
    Strategy::SyncCompletion.call(project: a)

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal @plan.progress_percent.to_i, trail.progress
    assert_operator trail.progress, :>, 0
  end

  test "visible nodes stay focused around current" do
    5.times do |i|
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: "Step #{i}", position: i
      )
    end
    @plan.children.for_kind("project").ordered.limit(2).each(&:complete!)

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_operator trail.visible_nodes.size, :<=, 4
    assert_equal %i[done current locked locked], trail.visible_nodes.map(&:state)
    assert_equal 5, trail.nodes.size
    assert_equal trail.nodes[1..].map(&:id), trail.visible_nodes.map(&:id)
  end

  test "visible window uses array index when position column has gaps" do
    first = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "A", position: 0
    )
    second = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "B", position: 50
    )
    third = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "C", position: 100
    )
    first.complete!

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal [ first.id, second.id, third.id ], trail.visible_nodes.map(&:id)
  end

  test "the last camp stands above the three newest flags" do
    camps = 6.times.map do |i|
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: "Camp #{i}", position: i
      )
    end
    camps.first(5).each(&:complete!)

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal camps[2..5].map(&:id), trail.visible_nodes.map(&:id)
    assert_equal %i[done done done current], trail.visible_nodes.map(&:state)
  end

  test "no flags on the trail when every camp is done, the top has its own screen" do
    camps = 5.times.map do |i|
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: "Camp #{i}", position: i
      )
    end
    camps.each(&:complete!)

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_empty trail.visible_nodes
  end

  test "ensure_visible_id slides window to include newly planted camp" do
    camps = 4.times.map do |i|
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: "Camp #{i}", position: i
      )
    end
    fifth = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Camp 4", position: 4
    )

    default = Strategy::Trail.for(plan: @plan.reload)
    assert_equal camps.map(&:id), default.visible_nodes.map(&:id)

    trail = Strategy::Trail.for(plan: @plan.reload, ensure_visible_id: fifth.id)
    assert_equal [ camps[1].id, camps[2].id, camps[3].id, fifth.id ], trail.visible_nodes.map(&:id)
  end

  test "arranged two steps trail order and map window advance on finish" do
    titles = %w[A B C D E]
    camps = titles.index_with do |title|
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: title, position: titles.index(title), stage: titles.index(title)
      )
    end

    Strategy::ArrangeCamps.call(
      user: @user,
      plan: @plan,
      groups: [
        { camp_ids: [ camps["A"].id, camps["B"].id ] },
        { camp_ids: [ camps["C"].id, camps["D"].id, camps["E"].id ] }
      ]
    )

    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal titles, trail.nodes.map(&:title)
    assert_equal %w[A B C D], trail.visible_nodes.map(&:title)

    camps["A"].manually_complete!
    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal %w[A B C D], trail.visible_nodes.map(&:title)

    camps["B"].manually_complete!
    trail = Strategy::Trail.for(plan: @plan.reload)
    assert_equal %w[B C D E], trail.visible_nodes.map(&:title)
  end

  test "flags: 18 done and 2 left, then 5 more camps" do
    camps = plant_camps!(20)
    finish_in_order!(camps.first(18))
    assert_equal camps[16..19].map(&:title), shown_titles

    plant_camps!(5, from: 20)
    assert_equal camps[17..19].map(&:title) + [ "Camp 20" ], shown_titles
  end

  test "the newest flag is the camp finished last, not the last one in the order" do
    camps = plant_camps!(6)
    finish_in_order!([ camps[2], camps[0] ])
    assert_equal [ "Camp 0", "Camp 1", "Camp 3", "Camp 4" ], shown_titles

    finish_in_order!([ camps[1], camps[3] ], from: 5.minutes.ago)
    assert_equal [ "Camp 1", "Camp 3", "Camp 4", "Camp 5" ], shown_titles
  end

  test "a camp that is open again takes its tent back and the flag before it comes back" do
    camps = plant_camps!(5)
    finish_in_order!(camps.first(2))
    assert_equal [ "Camp 1", "Camp 2", "Camp 3", "Camp 4" ], shown_titles

    camps[1].manually_reopen!
    assert_equal [ "Camp 0", "Camp 1", "Camp 2", "Camp 3" ], shown_titles
  end

  test "a new camp shows its tent next to the newest flag" do
    camps = plant_camps!(6)
    finish_in_order!(camps.first(1))

    shown = Strategy::Trail.for(plan: @plan.reload, ensure_visible_id: camps[5].id).visible_nodes
    assert_equal [ "Camp 0", "Camp 3", "Camp 4", "Camp 5" ], shown.map(&:title)
  end

  test "habit-linked improvement project skips sequential lock" do
    habit = habits(:one)
    first = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Planned camp", position: 0
    )
    improve = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Improve Income", position: 1
    )
    HabitProjectLink.create!(habit: habit, strategy_goal: improve)
    later = @user.strategy_goals.create!(
      life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
      title: "Later camp", position: 2
    )

    trail = Strategy::Trail.for(plan: @plan.reload)
    by_id = trail.nodes.index_by(&:id)

    assert_equal :current, by_id[first.id].state
    assert_equal :current, by_id[improve.id].state
    assert_equal :locked, by_id[later.id].state

    first.complete!
    trail = Strategy::Trail.for(plan: @plan.reload)
    by_id = trail.nodes.index_by(&:id)

    assert_equal :done, by_id[first.id].state
    assert_equal :current, by_id[improve.id].state
    assert_equal :current, by_id[later.id].state
  end

  private

  def plant_camps!(count, from: 0)
    Array.new(count) do |index|
      number = from + index
      @user.strategy_goals.create!(
        life_area: @area, life_journey: @journey, parent: @plan, horizon: "project",
        title: "Camp #{number}", position: number, stage: number
      )
    end
  end

  def finish_in_order!(camps, from: 1.hour.ago)
    camps.each_with_index do |camp, index|
      at = from + index.seconds
      camp.update!(completed_at: at, manually_completed_at: at)
    end
  end

  def shown_titles
    Strategy::Trail.for(plan: @plan.reload).visible_nodes.map(&:title)
  end
end
