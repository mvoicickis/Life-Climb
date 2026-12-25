# frozen_string_literal: true

require "test_helper"

class AskFirstHelperTest < ActionView::TestCase
  include ClimbTestHelper
  include MountainTrailHelper

  setup do
    @user = users(:one)
    @journey = seed_climb!(@user, today_mission: "Ship auth")
    @goal = @user.strategy_goals.for_kind("goal").roots.find_by!(life_journey_id: @journey.id)
    @plan = @goal.children.for_kind("plan").not_holding.ordered.first
    @camp = @plan.children.create!(
      user: @user, life_area: @journey.life_area, life_journey: @journey,
      horizon: "project", title: "Get strong", position: 9
    )
  end

  test "a camp says what stays" do
    ask = ask_first_delete_camp(@camp)

    assert_equal "Delete “Get strong”?", ask[:turbo_confirm]
    assert_equal "Its open battles stay on Today.\nYour wins stay yours.", ask[:ask_text]
    assert_nil ask[:ask_warning]
    assert_equal @camp.id, ask[:ask_camp]
  end

  test "a counting camp has no undo and says so" do
    @camp.update!(quantity_kind: "up", unit: "pages", target_amount: 100)

    assert_equal "You can not undo this.", ask_first_delete_camp(@camp)[:ask_warning]
  end

  test "finishing a camp is a good thing: yes is the big button" do
    ask = ask_first_finish_camp(@camp)

    assert_equal "Is “Get strong” done?", ask[:turbo_confirm]
    assert_equal "Your flag goes up on the mountain.", ask[:ask_text]
    assert_equal [ "Yes, finish camp", "Not yet", true ], ask.values_at(:ask_yes, :ask_keep, :ask_good)
  end

  test "a goal says that there is no way back" do
    ask = ask_first_delete_goal(@goal)

    assert_equal "All its camps and open battles go too.\nYour wins stay yours.", ask[:ask_text]
    assert_equal "You can not undo this.", ask[:ask_warning]
    assert_equal "Delete goal", ask[:ask_yes]
  end

  test "a battle shows its own name" do
    ask = ask_first_delete_battle(add_battle("Train"))

    assert_equal "Train", ask[:ask_battle]
    assert_equal "You can undo it right after.", ask[:ask_text]
  end

  private

  def add_battle(title)
    @camp.children.create!(
      user: @user, life_area: @journey.life_area, life_journey: @journey,
      horizon: "day", title: title, scheduled_on: Date.current, position: 0
    )
  end
end
