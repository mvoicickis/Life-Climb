# frozen_string_literal: true

require "test_helper"

class OnboardingAutofocusControllerContractTest < ActiveSupport::TestCase
  setup do
    @source = Rails.root.join("app/javascript/controllers/onboarding_autofocus_controller.js").read
  end

  test "connect focuses input with preventScroll and caret at end" do
    connect = @source[/connect\(\) \{[\s\S]*?\n  \}/m]
    assert connect
    assert_includes connect, "focusInput()"
    assert_includes connect, "setSubmitEnabled()"

    focus_fn = @source[/focusInput\(\) \{[\s\S]*?\n  \}/m]
    assert focus_fn
    assert_includes focus_fn, "requestAnimationFrame"
    assert_includes focus_fn, "preventScroll: true"
    assert_includes focus_fn, "setSelectionRange(end, end)"
  end

  test "skips autofocus when another input textarea or select is active" do
    focus_fn = @source[/focusInput\(\) \{[\s\S]*?\n  \}/m]
    assert_includes focus_fn, "document.activeElement"
    assert_includes focus_fn, "active !== this.inputTarget"
    assert_includes focus_fn, "isFormField(active)"
    assert_includes @source, 'tag === "INPUT"'
    assert_includes @source, 'tag === "TEXTAREA"'
    assert_includes @source, 'tag === "SELECT"'
  end

  test "submit target disables until input has non-blank text" do
    assert_includes @source, 'static targets = ["input", "submit"]'
    enable_fn = @source[/setSubmitEnabled\(\) \{[\s\S]*?\n  \}/m]
    assert enable_fn
    assert_includes enable_fn, "submitTarget.disabled"
    assert_includes enable_fn, "inputTarget.value.trim()"
  end
end
