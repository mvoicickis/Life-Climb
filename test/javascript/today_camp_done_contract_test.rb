# frozen_string_literal: true

require "test_helper"

class TodayCampDoneContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/today_camp_done_controller.js").read
    @card = Rails.root.join("app/views/dashboard/_today_camp_done_card.html.erb").read
  end

  test "card waits out undo and the finale, then opens add battle" do
    assert_includes @js, "const SETTLE_MS = 300"
    assert_includes @js, "revealWhenQuiet(), SETTLE_MS"
    assert_includes @js, "const SAFETY_MS = 1000"
    assert_includes @js, "revealIfStillHidden(), SAFETY_MS"
    assert_includes @js, "watchBlockerLeave()"
    assert_includes @js, "isRevealBlockerNode"
    assert_includes @js, '[data-controller~="today-finale"]'
    assert_includes @js, '[data-controller~="first-tip"]'
    assert_includes @js, "removedNodes"
    refute_includes @js, "UNDO_MS + SLIDE_MS"
    assert_includes @js, "queueIdle()"
    assert_includes @js, 'document.querySelector(\'[data-controller~="today-finale"]\')'
    assert_includes @js, 'document.querySelector(\'[data-controller~="streak-moment"]\')'
    assert_includes @js, "#climb-reward-host dialog[open]"
    assert_includes @js, "#climb-reward-host dialog[hidden]"
    assert_includes @js, "lp-overlay-idle"
    assert_includes @js, "document.body"
    assert_includes @js, "childList: true"
    assert_includes @js, "subtree: true"
    refute_includes @js, "childElementCount"
    assert_includes @js, "#today-battlefield-add-host [data-controller~='today-add-battle']"
    assert_includes @js, "expand()"
    assert_includes @card, 'strategy_goal_manual_completion_path(camp, from: "today")'
    assert_includes @card, "method: :post"
    assert_includes @card, "method: :delete"
    assert_includes @js, "requestReview()"
    assert_includes @js, "const REVIEW_MS = 5000"
    assert_includes @js, "cancelReview()"
    assert_includes @js, "armReviewWhenIdle()"
    assert_includes @js, "queueIdle()"
    assert_includes @js, "lp-overlay-idle"
    assert_includes @js, '[data-controller~="today-camp-finished-moment"]'
    assert_includes @js, "button.textContent = this.reopenLabelValue"
    refute_includes @js, "finish("
    refute_includes @js, "fetch("
    refute_includes @js, "settleFinished"
  end
end
