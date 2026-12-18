# frozen_string_literal: true

require "test_helper"

# Source contracts for Today battle win submits (no Node runner in CI).
class TodayWinQueueContractTest < ActiveSupport::TestCase
  setup do
    @queue = Rails.root.join("app/javascript/lib/today_win_queue.js").read
    @juicy = Rails.root.join("app/javascript/controllers/juicy_feedback_controller.js").read
    @quantity = Rails.root.join("app/javascript/controllers/quantity_complete_controller.js").read
    @row = Rails.root.join("app/views/dashboard/_dash_battlefield_row.html.erb").read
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

    failure_handler = @juicy[/onFailure: \(\) => this\.finishWinSubmit\(rowHost, false\)/]
    assert failure_handler.present?, "real failure still rolls back"
    assert_includes @juicy, "showWinSaveNotice"
  end

  test "Today undo uses DELETE complete" do
    assert_includes @row, "complete_method = row_state == :open ? :post : :delete"
    assert_includes @row, "method: complete_method"
  end
end
