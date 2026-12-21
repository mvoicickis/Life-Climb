# frozen_string_literal: true

require "test_helper"

class TodayAddBattleContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/today_add_battle_controller.js").read
    @queue = Rails.root.join("app/javascript/lib/today_win_queue.js").read
    @css = Rails.root.join("app/assets/stylesheets/today_v2.css").read
  end

  test "hidden composer row is not shown over flex layout" do
    assert_includes @css,
                     ".lp-dash.is-today-v2.is-today-photo .lp-today-add-battle__row[hidden]"
    assert_match(
      /\.lp-dash\.is-today-v2\.is-today-photo \.lp-today-add-battle__row\[hidden\][^{]*\{\s*display:\s*none !important;/m,
      @css
    )
  end

  test "add battle posts through the today win queue" do
    assert_includes @js, 'from "lib/today_win_queue"'
    assert_includes @js, "enqueueTodayWin"
    assert_includes @js, 'kind: "add"'
    refute_includes @js, "await fetch("
    assert_includes @queue, "pending.push(job)"
    assert_includes @queue, 'job?.kind === "add"'
  end

  test "post-save expand only runs when no win or undo queued or finished since add" do
    assert_includes @js, "todayWinUndoQueued()"
    assert_includes @js, "todayWinUndoFinished()"
    assert_includes @js, "queuedAtSubmit = todayWinUndoQueued()"
    assert_includes @js, "finishedAtSubmit = todayWinUndoFinished()"
    assert_includes @js, "winUndoSinceAdd(queuedAtSubmit, finishedAtSubmit)"
    assert_includes @js, "expandBtn?.click()"
  end

  test "open circle pointerdown with composer open collapses and submits that form once" do
    pointer = @js[/onDocPointer\(event\) \{[\s\S]*?\n  \}/]
    assert pointer.present?, "onDocPointer missing"
    assert_includes pointer, "openBattleCircleForm(event.target)"
    assert_includes pointer, "dismissComposerForCircleWin()"
    assert_includes pointer, "submitOpenBattleCircle(circleForm)"
    assert_includes @js, "this.fieldTarget.blur()"
    assert_includes @js, "form.requestSubmit()"
    assert_includes @js, "lpCircleWinLock"
  end

  test "circle pointerdown arms the ghost click guard before submit" do
    pointer = @js[/onDocPointer\(event\) \{[\s\S]*?\n  \}/]
    assert pointer.present?, "onDocPointer missing"
    arm_at = pointer.index("armTodayGhostClickGuard()")
    submit_at = pointer.index("submitOpenBattleCircle(circleForm)")
    assert arm_at, "armTodayGhostClickGuard missing from onDocPointer"
    assert submit_at, "submitOpenBattleCircle missing from onDocPointer"
    assert_operator arm_at, :<, submit_at
  end

  test "follow-up click on the same circle form inside the window does not submit again" do
    assert_includes @js, "const CIRCLE_WIN_LOCK_MS = 700"
    assert_includes @js, 'form.dataset.lpCircleWinLock = "1"'
    assert_includes @js, "onDocClick(event)"
    assert_includes @js, "onDocSubmit(event)"
    assert_includes @js, "if (!event.submitter) return"
    submit_guard = @js[/onDocSubmit\(event\) \{[\s\S]*?\n  \}/]
    assert submit_guard.present?, "onDocSubmit missing"
    assert_includes submit_guard, "preventDefault()"
    assert_includes submit_guard, "stopImmediatePropagation()"
    click_guard = @js[/onDocClick\(event\) \{[\s\S]*?\n  \}/]
    assert click_guard.present?, "onDocClick missing"
    assert_includes click_guard, "circleWinLocked(event.target)"
    assert_includes click_guard, "preventDefault()"
  end

  test "pointerdown on a title won row or Undo does not submit" do
    finder = @js[/openBattleCircleForm\(target\) \{[\s\S]*?\n  \}/]
    assert finder.present?, "openBattleCircleForm missing"
    assert_includes finder, 'button.closest("form.lp-today-v2-row__check-form")'
    assert_includes finder, 'form.closest(".lp-today-v2-row")'
    assert_includes finder, 'row.dataset.undoLocked === "1"'
    assert_includes finder, 'row.classList.contains("is-struck")'
    assert_includes finder, 'row.classList.contains("is-pending-won")'
    assert_includes finder, 'row.classList.contains("is-won-row")'
    assert_includes finder, 'method !== "post"'
    pointer = @js[/onDocPointer\(event\) \{[\s\S]*?\n  \}/]
    assert_includes pointer, "this.collapse()"
    refute_includes finder, "lp-today-v2-row__title"
    refute_includes finder, "lp-today-row__undo"
  end
end
