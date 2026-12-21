# frozen_string_literal: true

require "test_helper"

class OnboardingV3BattlesContractTest < ActiveSupport::TestCase
  setup do
    @source = Rails.root.join("app/javascript/controllers/onboarding_v3_battles_controller.js").read
    @view = Rails.root.join("app/views/v2_onboardings/_battles.html.erb").read
  end

  test "beforeSubmit flushes pending add input before the form sends" do
    before_submit = @source[/beforeSubmit\(event\) \{[\s\S]*?\n  \}/m]
    assert before_submit
    assert_includes before_submit, "flushPendingAddInput()"
  end

  test "form wires submit to beforeSubmit" do
    form = @view[/form_with url: v2_onboarding_path\(step: "battles"\)[\s\S]*?do %>/m]
    assert form
    assert_includes form, "submit->onboarding-v3-battles#beforeSubmit"
  end

  test "add input wires input to refresh" do
    data_action = @view[/id="onboarding_battle_add".*?data-action="([^"]*)"/m, 1]
    assert data_action
    assert_includes data_action, "keydown->onboarding-v3-battles#addFromEnter"
    assert_includes data_action, "input->onboarding-v3-battles#refresh"
  end

  test "canSubmit checks pending add text" do
    can_submit = @source[/canSubmit\(\) \{[\s\S]*?\n  \}/m]
    assert can_submit
    assert_includes can_submit, "pendingAddText()"
  end

  test "add and flush use the max battle count" do
    add_fn = @source[/add\(event\) \{[\s\S]*?\n  \}/m]
    flush_fn = @source[/flushPendingAddInput\(\) \{[\s\S]*?\n  \}/m]
    assert add_fn
    assert flush_fn
    assert_includes add_fn, "this.maxValue"
    assert_includes flush_fn, "this.maxValue"
  end
end
