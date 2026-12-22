# frozen_string_literal: true

require "test_helper"

class DashNavControllerContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/dash_nav_controller.js").read
  end

  test "pointercancel restores the original tab" do
    cancel = @js[/cancel\(\) \{[\s\S]*?\n  \}/m]
    assert cancel, "expected cancel()"
    assert_includes cancel, "restoreOriginal()"
  end

  test "before-cache restores the original tab synchronously" do
    assert_includes @js, 'document.addEventListener("turbo:before-cache", this.boundBeforeCache)'
    assert_includes @js, "this.boundBeforeCache = this.restoreOriginal.bind(this)"
    restore = @js[/restoreOriginal\(\) \{[\s\S]*?\n  \}/m]
    assert restore, "expected restoreOriginal()"
    assert_includes restore, "link === this.original"
    refute_includes restore, "requestAnimationFrame"
    refute_includes restore, "setTimeout"
    refute_includes restore, "holdWaiting"
    refute_includes restore, "holdTimer"
    refute_includes restore, "clearHeldVisit"
  end

  test "does not buzz or undo on pointerleave" do
    refute_includes @js, "hapticTap"
    refute_includes @js, "stopPropagation"
    refute_includes @js, "pointerleave"
  end

  test "preventDefault only behind the Android app check" do
    assert_includes @js, 'from "push_subscription"'
    assert_includes @js, "isHotwireNativeAndroid"
    hold = @js[/shouldHoldVisit\(event, link\) \{[\s\S]*?\n  \}/m]
    assert hold, "expected shouldHoldVisit()"
    assert_includes hold, "isHotwireNativeAndroid()"
    click = @js[/click\(event\) \{[\s\S]*?\n  \}/m]
    assert click, "expected click()"
    assert_includes click, "shouldHoldVisit(event, link)"
    assert_includes click, "preventDefault()"
    assert_operator click.index("shouldHoldVisit(event, link)"), :<, click.index("preventDefault()")
    without_click = @js.sub(click, "")
    refute_includes without_click, "preventDefault"
  end

  test "Android visit hold waits 120 ms so the lit tab is in the snapshot" do
    assert_match(/ANDROID_VISIT_HOLD_MS = 120/, @js)
    assert_includes @js, "Android snapshots the page as the visit starts"
    assert_includes @js, "window.setTimeout(startHeldVisit, ANDROID_VISIT_HOLD_MS)"
    start = @js[/function startHeldVisit\(\) \{[\s\S]*?\n\}/m]
    assert start, "expected startHeldVisit()"
    assert_includes start, "holdWaiting = false"
    assert_operator start.index("holdWaiting = false"), :<, start.index("Turbo.visit")
  end

  test "last tap wins the held visit" do
    schedule = @js[/function scheduleHeldVisit\(link\) \{[\s\S]*?\n\}/m]
    assert schedule, "expected scheduleHeldVisit()"
    assert_includes schedule, "clearHeldVisit()"
    assert_operator schedule.index("clearHeldVisit()"), :<, schedule.index("holdHref = link.href")
    clear = @js[/function clearHeldVisit\(\) \{[\s\S]*?\n\}/m]
    assert clear, "expected clearHeldVisit()"
    assert_includes clear, "window.clearTimeout(holdTimer)"
  end

  test "another visit cancels the held tab visit" do
    assert_includes @js, 'document.addEventListener("turbo:before-visit", cancelHeldVisitOnOtherVisit)'
    assert_includes @js, 'document.addEventListener("turbo:visit", cancelHeldVisitOnOtherVisit)'
    cancel = @js[/function cancelHeldVisitOnOtherVisit\(\) \{[\s\S]*?\n\}/m]
    assert cancel, "expected cancelHeldVisitOnOtherVisit()"
    assert_includes cancel, "if (!holdWaiting) return"
    assert_includes cancel, "clearHeldVisit()"
  end

  test "failed visit restore only runs while a tab visit is pending" do
    fetch_error = @js[/onFetchError\(\) \{[\s\S]*?\n  \}/m]
    assert fetch_error, "expected onFetchError()"
    assert_includes fetch_error, "if (!this.pendingVisit) return"
    assert_includes fetch_error, "restoreOriginal()"
    assert_includes @js, 'document.addEventListener("turbo:fetch-request-error", this.boundFetchError)'
  end

  test "disconnect leaves a waiting visit timer running" do
    disconnect = @js[/disconnect\(\) \{[\s\S]*?\n  \}/m]
    assert disconnect, "expected disconnect()"
    refute_includes disconnect, "holdTimer"
    refute_includes disconnect, "clearHeldVisit"
    refute_includes disconnect, "holdWaiting"
  end
end
