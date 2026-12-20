# frozen_string_literal: true

require "test_helper"

# Source contracts for Today habit debounced set saves (no Node runner in CI).
class BasicTodaySaveQueueContractTest < ActiveSupport::TestCase
  setup do
    @source = Rails.root.join("app/javascript/lib/basic_today_save_queue.js").read
  end

  test "runSave try does not clear inFlight or flushQueue before finally" do
    run_save = @source[/async function runSave\(q[\s\S]*?\n\}/m]
    assert run_save

    try_block = run_save[/try \{([\s\S]*?)\} finally \{/m, 1]
    assert try_block

    refute_match(/flushQueue/, try_block)
    refute_match(/q\.inFlight = false/, try_block)
  end

  test "runSave finally is the only place that clears inFlight and flushes the next total" do
    run_save = @source[/async function runSave\(q[\s\S]*?\n\}/m]
    assert run_save

    finally_block = run_save[/finally \{([\s\S]*?)\n\}/m, 1]
    assert finally_block

    assert_includes finally_block, "q.inFlight = false"
    assert_includes finally_block, "flushQueue(q"
    assert_match(/q\.localTotal !== q\.confirmedTotal/, finally_block)
  end

  test "failed save keeps localTotal and sets failed without rolling back to confirmedTotal" do
    run_save = @source[/async function runSave\(q[\s\S]*?\n\}/m]
    assert run_save

    refute_includes run_save, "q.localTotal = q.confirmedTotal"
    assert_includes run_save, "q.failed = true"
  end
end
