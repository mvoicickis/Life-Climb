# frozen_string_literal: true

require "test_helper"

class FirstTipControllerContractTest < ActiveSupport::TestCase
  setup do
    @source = Rails.root.join("app/javascript/controllers/first_tip_controller.js").read
    @layer = Rails.root.join("app/views/shared/_first_tip_layer.html.erb").read
  end

  test "controller supports ack for non-circle give-up paths" do
    assert_includes @source, "ackUrl"
    assert_includes @source, "sendAck"
    assert_includes @source, "ackOnPlainDismiss"
    assert_includes @source, 'keyValue !== "circle"'
    assert_includes @source, "closeWithoutWin"
    assert_includes @source, "queueIdle"
    assert_includes @source, "waitForOverlaysIdle"
    assert_includes @source, "lp-overlay-idle"
    assert_includes @source, "teardownOverlayWait"
    refute_match(/attempt < 600/, @source)
    assert_includes @source, "guideInitial"
    assert_includes @source, 'closest(".lp-dash-nav")'
  end

  test "outside tap nudges every key without dismiss" do
    capture = @source[/captureClick\(event\) \{[\s\S]*?\n  \}/m]
    assert capture
    assert_includes capture, "nudgeRingPulse()"
    refute_includes capture, "dismissWithoutAckForCircle"
    refute_match(/else \{[\s\S]*?dismissSilently/m, capture)
    refute_match(/else \{[\s\S]*?this\.dismiss\(\)/m, capture)
    refute_includes capture, 'else if (this.keyValue === "circle")'
  end

  test "closeWithoutWin keeps circle silent on timeout and missing target" do
    close_without_win = @source[/closeWithoutWin\(\) \{[\s\S]*?\n  \}/m]
    assert close_without_win
    assert_includes close_without_win, 'keyValue === "circle"'
    assert_includes close_without_win, "dismissSilently"
    assert_includes close_without_win, "dismiss()"

    capture = @source[/captureClick\(event\) \{[\s\S]*?\n  \}/m]
    assert_includes capture, "closeWithoutWin()"

    wait_for_target = @source[/async waitForTarget\(\) \{[\s\S]*?\n  \}/m]
    assert_includes wait_for_target, "closeWithoutWin()"
  end

  test "skip is silent for circle and acks for other keys" do
    skip_fn = @source[/skip\(event\) \{[\s\S]*?\n  \}/m]
    assert skip_fn
    assert_includes skip_fn, 'keyValue === "circle"'
    assert_includes skip_fn, "dismissSilently()"
    assert_includes skip_fn, "dismiss()"
    refute_includes skip_fn, "sendAck"
  end

  test "target tap still posts ack via dismissAndAct" do
    section = @source[/captureClick\(event\) \{[\s\S]*?\n  \}/m]
    assert section
    assert_includes section, "dismissAndAct(target)"

    dismiss_and_act = @source[/dismissAndAct\(target\) \{[\s\S]*?\n  \}/m]
    assert dismiss_and_act
    assert_includes dismiss_and_act, "sendAck"
    assert_includes dismiss_and_act, 'key === "camp_sheet"'
    assert_includes dismiss_and_act, "field?.focus()"
    refute_includes dismiss_and_act, "ackOnPlainDismiss"
  end

  test "habit stage two give-up dismisses with ack when add target missing" do
    advance = @source[/async advanceHabitStage\(\) \{[\s\S]*?\n  \}/m]
    assert advance
    assert_includes advance, "stageTwoReady"
    assert_includes advance, "this.dismiss()"
    assert_includes advance, "habitAddRowReady"
    copy_at = advance.index("habitAddCopyValue")
    ready_at = advance.index("habitAddRowReady")
    assert copy_at
    assert ready_at
    assert_operator ready_at, :<, copy_at
  end

  test "habit stage one tap acks habit and sendAck checks response.ok" do
    capture = @source[/captureClick\(event\) \{[\s\S]*?\n  \}/m]
    assert capture
    assert_includes capture, "sendAck({ force: true })"

    send_ack = @source[/async sendAck\([\s\S]*?\n  \}/m]
    assert send_ack
    assert_includes send_ack, "response.ok"
    assert_includes send_ack, "console.warn"
  end

  test "tip repositions on scroll, resize observers, and visualViewport" do
    assert_includes @source, "onScrollReposition"
    assert_includes @source, "ResizeObserver"
    assert_includes @source, "visualViewport"
    assert_includes @source, "teardownLayoutTracking"
    disconnect = @source[/disconnect\(\) \{[\s\S]*?\n  \}/m]
    assert disconnect
    assert_includes disconnect, "teardownLayoutTracking"
  end

  test "open trail sheet counts as overlay except for camp_sheet tip" do
    idle = @source[/overlaysIdle\(\) \{[\s\S]*?\n  \}/m]
    assert idle
    assert_includes idle, ".lp-trail-sheet.is-open"
    assert_includes idle, 'keyValue !== "camp_sheet"'
    assert_includes @source, "syncShowingOverlay"
    assert_includes @source, "watchOverlaysWhileShowing"
  end

  test "light follows a target that only moves" do
    follow = @source[/followTarget\(\) \{[\s\S]*?\n  \}/m]
    assert follow
    assert_includes follow, "requestAnimationFrame"
    assert_includes follow, "targetMoved()"
    assert_includes follow, "this.reposition()"

    bind = @source[/bindLayoutTracking\(\) \{[\s\S]*?\n  \}/m]
    assert_includes bind, "this.followTarget()"

    teardown = @source[/teardownLayoutTracking\(\) \{[\s\S]*?\n  \}/m]
    assert_includes teardown, "cancelAnimationFrame(this.followRaf)"
  end

  test "habit tip scrolls its target out from behind the tabs in both stages" do
    bring = @source[/bringHabitIntoView\(\) \{[\s\S]*?\n  \}/m]
    assert bring
    assert_includes bring, 'keyValue !== "habit"'
    assert_includes bring, "scrollIntoView"

    [ /async startWhenReady\(\) \{[\s\S]*?\n  \}/m, /async advanceHabitStage\(\) \{[\s\S]*?\n  \}/m ].each do |pattern|
      stage = @source[pattern]
      assert stage
      scroll_at = stage.index("this.bringHabitIntoView()")
      assert scroll_at
      assert_operator scroll_at, :<, stage.index("this.reposition()")
    end

    css = Rails.root.join("app/assets/stylesheets/today_v2.css").read
    assert_match(/\.is-today-photo \.lp-today-scroll__pad \{[^}]*scroll-padding-bottom/m, css)
  end

  test "habit tip waits while the battle box is open" do
    idle = @source[/overlaysIdle\(\) \{[\s\S]*?\n  \}/m]
    assert_includes idle, "battleBoxInUse()"

    in_use = @source[/battleBoxInUse\(\) \{[\s\S]*?\n  \}/m]
    assert in_use
    assert_includes in_use, 'keyValue === "habit"'
    assert_includes @source, ".lp-today-add-battle__row:not([hidden])"

    box = Rails.root.join("app/views/dashboard/_dash_battlefield_add_battle.html.erb").read
    assert_includes box, "lp-today-add-battle__row"
    assert_includes box, '"hidden" unless composer_open'
  end

  test "layer passes ack url data value" do
    assert_includes @layer, "data-first-tip-ack-url-value"
    assert_includes @layer, "first_tip_ack_path"
    assert_includes @layer, "data-first-tip-guide-initial-value"
    assert_includes @layer, "first_tip_guide_avatar_url"
  end

  test "layer renders skip control for every tip" do
    refute_includes @layer, 'cfg[:key].to_s == "circle"'
    assert_includes @layer, "lp-first-tip__skip"
    assert_includes @layer, "click->first-tip#skip"
    assert_includes @layer, "first_tips.skip"
  end
end
