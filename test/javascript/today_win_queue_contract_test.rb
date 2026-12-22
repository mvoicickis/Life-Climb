# frozen_string_literal: true

require "test_helper"

# Source contracts for Today battle win submits (no Node runner in CI).
class TodayWinQueueContractTest < ActiveSupport::TestCase
  setup do
    @queue = Rails.root.join("app/javascript/lib/today_win_queue.js").read
    @juicy = Rails.root.join("app/javascript/controllers/juicy_feedback_controller.js").read
    @quantity = Rails.root.join("app/javascript/controllers/quantity_complete_controller.js").read
    @row = Rails.root.join("app/views/dashboard/_dash_battlefield_row.html.erb").read
    @row_js = Rails.root.join("app/javascript/controllers/today_battle_row_controller.js").read
    @pending = Rails.root.join("app/javascript/controllers/today_battle_pending_win_controller.js").read
    @add = Rails.root.join("app/javascript/controllers/today_add_battle_controller.js").read
  end

  test "Today wins queue fetch submits one at a time in tap order" do
    assert_includes @queue, "pending.push(job)"
    assert_includes @queue, "while (pending.length)"
    assert_includes @queue, "await runTodayWin(job)"
    assert_includes @queue, 'Accept: "text/vnd.turbo-stream.html"'
    assert_includes @queue, "X-CSRF-Token"
    assert_includes @queue, "Turbo.renderStreamMessage"
    assert_includes @juicy, "enqueueTodayWin"
    assert_includes @juicy, "queueTodayBattleWin"
    assert_includes @quantity, "enqueueTodayWin"
    assert_includes @add, "enqueueTodayWin"
    assert_includes @add, 'kind: "add"'
    assert_includes @queue, "todayWinUndoQueued"
    assert_includes @queue, "todayWinUndoFinished"
    assert_includes @queue, 'job?.kind === "add"'
  end

  test "add-battle expand after save skips when a win or undo moved since submit" do
    assert_includes @add, "todayWinUndoQueued()"
    assert_includes @add, "todayWinUndoFinished()"
    assert_includes @add, "queuedAtSubmit"
    assert_includes @add, "finishedAtSubmit"
    assert_includes @add, "winUndoSinceAdd"
    assert_includes @add, "requestAnimationFrame"
    refute_includes @add, "await fetch(this.urlValue"
  end

  test "aborted or in-queue Today win does not show win_not_saved" do
    abort_branch = @queue[/if \(error\?\.name === "AbortError"\) \{[\s\S]*?return\n    \}/]
    assert abort_branch.present?, "AbortError branch missing"
    assert_includes abort_branch, "job.onAbort"
    refute_includes abort_branch, "onFailure"
    refute_includes abort_branch, "showWinSaveNotice"
    refute_includes abort_branch, "win_not_saved"

    abort_handler = @juicy[/onAbort: \(\) => \{[\s\S]*?\}/]
    assert abort_handler.present?, "juicy abort handler missing"
    refute_includes abort_handler, "showWinSaveNotice"
    refute_includes abort_handler, "rollbackTodayWinRow"
    refute_includes abort_handler, "finishWinSubmit(rowHost, false)"

    failure_handler = @juicy[/onFailure: \(info\) => this\.finishWinSubmit\(rowHost, false, info\?\.networkFailed\)/]
    assert failure_handler.present?, "real failure still rolls back"
    assert_includes @juicy, "showWinSaveNotice"
    assert_includes @juicy, "rollbackTodayWinRow"
  end

  test "Today undo uses DELETE complete" do
    assert_includes @row, "complete_method = row_state == :open ? :post : :delete"
    assert_includes @row, "method: complete_method"
  end

  test "Today undo goes through today_win_queue" do
    assert_includes @row, "submit->today-battle-row#queueUndo"
    assert_includes @row_js, "enqueueTodayWin"
    assert_includes @row_js, "queueUndo"
    assert_includes @row_js, 'winInFlight === "1"'
    assert_includes @queue, "method: job.method || \"POST\""
    assert_includes @queue, 'body.get("_method")'
    assert_includes @pending, "form.requestSubmit()"
  end

  test "finished-camp won rows lock undo and do not submit" do
    assert_includes @row, "todo.camp_win_locked?"
    assert_includes @row, 'data-undo-locked="1"'
    assert_includes @row, "undo_locked"
    assert_includes @row_js, "undoLocked()"
    assert_includes @row_js, 'dataset.undoLocked === "1"'
  end

  test "slideToWon does not prepend when the id is already in the won list" do
    slide = @pending[/slideToWon\(\) \{[\s\S]*?\n  \}/]
    assert slide.present?, "slideToWon missing"
    assert_includes slide, "wonListHasRow"
    assert_includes slide, "row.remove()"
    assert_includes @pending, "list.querySelector"
    assert_includes @pending, "list.prepend(row)"
    refute_includes slide, "translateY"
    assert_includes @pending, "window.clearTimeout(this.slideTimer)"
    assert_includes @pending, "window.clearTimeout(this.fadeTimer)"
  end
end
