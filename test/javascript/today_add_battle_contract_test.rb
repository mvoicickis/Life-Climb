# frozen_string_literal: true

require "test_helper"

class TodayAddBattleContractTest < ActiveSupport::TestCase
  setup do
    @js = Rails.root.join("app/javascript/controllers/today_add_battle_controller.js").read
    @queue = Rails.root.join("app/javascript/lib/today_win_queue.js").read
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
end
