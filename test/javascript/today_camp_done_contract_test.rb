# frozen_string_literal: true

require "test_helper"

class TodayCampDoneContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/today_camp_done_controller.js").read
    @card = Rails.root.join("app/views/dashboard/_today_camp_done_card.html.erb").read
  end

  test "card waits out undo and the finale, then opens add battle" do
    assert_includes @js, "const UNDO_MS = 4000"
    assert_includes @js, "const SLIDE_MS = 480"
    assert_includes @js, "UNDO_MS + SLIDE_MS"
    assert_includes @js, 'document.getElementById("today-finale-host")'
    assert_includes @js, "childElementCount"
    assert_includes @js, "#today-battlefield-add-host [data-controller~='today-add-battle']"
    assert_includes @js, "expand()"
    assert_includes @card, 'strategy_goal_manual_completion_path(camp, from: "today")'
    assert_includes @card, "method: :post"
    assert_includes @card, "method: :delete"
    assert_includes @js, "requestReview()"
    assert_includes @js, "const REVIEW_MS = 5000"
    assert_includes @js, "cancelReview()"
    assert_includes @js, "button.textContent = this.reopenLabelValue"
    refute_includes @js, "finish("
    refute_includes @js, "fetch("
    refute_includes @js, "settleFinished"
  end
end
