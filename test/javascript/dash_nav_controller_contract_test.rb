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
  end

  test "does not buzz, block the link, or undo on pointerleave" do
    refute_includes @js, "hapticTap"
    refute_includes @js, "preventDefault"
    refute_includes @js, "stopPropagation"
    refute_includes @js, "pointerleave"
  end

  test "failed visit restore only runs while a tab visit is pending" do
    fetch_error = @js[/onFetchError\(\) \{[\s\S]*?\n  \}/m]
    assert fetch_error, "expected onFetchError()"
    assert_includes fetch_error, "if (!this.pendingVisit) return"
    assert_includes fetch_error, "restoreOriginal()"
    assert_includes @js, 'document.addEventListener("turbo:fetch-request-error", this.boundFetchError)'
  end
end
