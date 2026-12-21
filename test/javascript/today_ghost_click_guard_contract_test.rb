# frozen_string_literal: true

require "test_helper"

class TodayGhostClickGuardContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/lib/today_ghost_click_guard.js").read
  end

  test "module exports armTodayGhostClickGuard with default 700" do
    assert_includes @js, "export function armTodayGhostClickGuard(ms = 700)"
  end

  test "listener is on window with capture true" do
    assert_includes @js, 'window.addEventListener("click"'
    assert_match(/window\.addEventListener\(\s*"click",\s*\w+,\s*true\s*\)/, @js)
  end

  test "armed click uses preventDefault and stopImmediatePropagation" do
    assert_includes @js, "preventDefault()"
    assert_includes @js, "stopImmediatePropagation()"
  end

  test "disarms after swallowing one click" do
    listener = @js[/function onGhostClick\(event\) \{[\s\S]*?\n\}/]
    assert listener.present?, "onGhostClick missing"
    assert_includes listener, "preventDefault()"
    assert_includes listener, "stopImmediatePropagation()"
    assert_includes listener, "window.__lpGhostClickUntil = 0"
  end
end
