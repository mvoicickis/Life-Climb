# frozen_string_literal: true

require "test_helper"

class TodayCampDoneContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/today_camp_done_controller.js").read
  end

  test "card waits out undo and the finale, then opens add battle" do
    assert_includes @js, "const UNDO_MS = 4000"
    assert_includes @js, "const SLIDE_MS = 480"
    assert_includes @js, "UNDO_MS + SLIDE_MS"
    assert_includes @js, 'document.getElementById("today-finale-host")'
    assert_includes @js, "childElementCount"
    assert_includes @js, "#today-battlefield-add-host [data-controller~='today-add-battle']"
    assert_includes @js, "expand()"
    refute_includes @js, "fetch("
    refute_includes @js, "requestSubmit"
  end
end
