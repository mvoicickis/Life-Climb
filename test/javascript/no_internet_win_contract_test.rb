# frozen_string_literal: true

require "test_helper"

# Source contracts: no-internet checks run before a win is painted, buzzed, or sent.
class NoInternetWinContractTest < ActiveSupport::TestCase
  setup do
    @helper = Rails.root.join("app/javascript/lib/no_internet.js").read
    @juicy = Rails.root.join("app/javascript/controllers/juicy_feedback_controller.js").read
    @quantity = Rails.root.join("app/javascript/controllers/quantity_complete_controller.js").read
    @trail = Rails.root.join("app/javascript/controllers/trail_battles_controller.js").read
    @habit = Rails.root.join("app/javascript/controllers/basic_today_client_controller.js").read
    @queue = Rails.root.join("app/javascript/lib/today_win_queue.js").read
    @retry = Rails.root.join("app/javascript/controllers/no_internet_retry_controller.js").read
    @check = Rails.root.join("app/javascript/lib/internet_check.js").read
    @cache = Rails.root.join("app/javascript/controllers/offline_page_cache_controller.js").read
    @banner = Rails.root.join("app/views/shared/_offline_snapshot_banner.html.erb").read
  end

  test "hasNoInternet is true when offline or when the page is a saved snapshot" do
    assert_includes @helper, "export function hasNoInternet()"
    assert_includes @helper, "navigator.onLine === false"
    assert_includes @helper, 'meta[name="lp-offline-snapshot-at"]'
    assert_includes @helper, "export function noInternetWinNote()"
    assert_includes @helper, 'meta[name="lp-no-internet-win-note"]'
  end

  test "Today battle and habit play checks no internet before buzz, paint, or send" do
    play = @juicy[/  play\(event\) \{[\s\S]*?\n  \}/]
    assert play.present?, "play() missing"

    check_at = play.index("hasNoInternet()")
    haptic_at = play.index("hapticSuccess()")
    paint_at = play.index('classList.add("is-won")')
    burst_at = play.index("burst(host")
    lock_at = play.index("lockWinSubmit")
    # The allowNextSubmit path re-sends after a win was already painted.
    send_at = play.index("queueTodayBattleWin()", check_at || 0)

    assert check_at, "play() must call hasNoInternet()"
    assert haptic_at && check_at < haptic_at, "no-internet check must come before hapticSuccess()"
    assert paint_at && check_at < paint_at, "no-internet check must come before painting is-won"
    assert burst_at && check_at < burst_at, "no-internet check must come before burst"
    assert lock_at && check_at < lock_at, "no-internet check must come before lockWinSubmit"
    assert send_at && check_at < send_at, "no-internet check must come before queueTodayBattleWin"
    assert_includes play, "showWinSaveNotice"
    assert_includes play, "noInternetWinNote()"
  end

  test "amount window checks no internet before opening" do
    intercept = @quantity[/  intercept\(event\) \{[\s\S]*?\n  \}/]
    assert intercept.present?, "intercept() missing"

    check_at = intercept.index("hasNoInternet()")
    open_at = intercept.index("showModal()")
    send_at = intercept.index("queueTodayWin()")

    assert check_at, "intercept() must call hasNoInternet()"
    assert open_at && check_at < open_at, "no-internet check must come before opening the amount window"
    assert send_at && check_at < send_at, "no-internet check must come before sending the amount win"
    assert_includes intercept, "showWinSaveNotice"
  end

  test "Mountain optimisticTick and prepareWin check no internet before painting is-won" do
    tick = @trail[/  optimisticTick\(event\) \{[\s\S]*?\n  \}/]
    prepare = @trail[/  prepareWin\(event\) \{[\s\S]*?\n  \}/]
    assert tick.present?, "optimisticTick() missing"
    assert prepare.present?, "prepareWin() missing"

    [ tick, prepare ].each do |fn|
      check_at = fn.index("hasNoInternet()")
      paint_at = fn.index('classList.add("is-won")')
      lock_at = fn.index("lockWinSubmit")
      assert check_at, "Mountain win must call hasNoInternet()"
      assert paint_at && check_at < paint_at, "no-internet check must come before painting is-won"
      assert lock_at && check_at < lock_at, "no-internet check must come before lockWinSubmit"
      assert_includes fn, "preventDefault()"
      assert_includes fn, "showWinSaveNotice"
    end
  end

  test "count habit plus checks no internet before the number goes up" do
    add = @habit[/  addQuick\(event\) \{[\s\S]*?\n  \}/]
    assert add.present?, "addQuick() missing"

    check_at = add.index("hasNoInternet()")
    bump_at = add.index("bump(")
    pop_at = add.index("is-total-pop")

    assert check_at, "addQuick() must call hasNoInternet()"
    assert bump_at && check_at < bump_at, "no-internet check must come before bump"
    assert pop_at && check_at < pop_at, "no-internet check must come before the pop animation"
    assert_includes add, "showWinSaveNotice"
  end

  test "win queue tells a failed request apart from a server error" do
    not_ok = @queue[/if \(!response\.ok\) \{[\s\S]*?return\n    \}/]
    catch_block = @queue[/\} catch \(error\) \{[\s\S]*?\} finally \{/]
    assert not_ok.present?, "response.ok failure branch missing"
    assert catch_block.present?, "fetch catch branch missing"

    assert_includes not_ok, "networkFailed: false"
    refute_includes not_ok, "networkFailed: true"
    assert_includes catch_block, "networkFailed: true"
    refute_includes catch_block, "networkFailed: false"
  end

  test "Looking stays at least 700 ms unless the page opens" do
    tap = @retry[/  async tap\(\) \{[\s\S]*?\n  \}/]
    assert tap.present?, "tap() missing"
    assert_includes @retry, "LOOKING_MIN_MS = 700"
    assert_includes tap, "if (opened) return"
    assert_includes tap, "LOOKING_MIN_MS"
  end

  test "shared internet check is used by the no-internet page and a saved page" do
    assert_includes @check, 'fetch("/up"'
    assert_includes @check, 'method: "HEAD"'
    assert_includes @check, 'cache: "no-store"'
    assert_includes @check, "PING_MS = 5000"
    assert_includes @check, "VISIT_HOLD_MS = 30000"
    assert_includes @check, "if (inflight) return inflight"
    assert_includes @retry, 'from "lib/internet_check"'
    assert_includes @retry, "startInternetWatch"
    assert_includes @retry, "checkAndOpen"
    assert_includes @retry, "stopInternetWatch"
    assert_includes @cache, 'from "lib/internet_check"'
    assert_includes @cache, "startInternetWatch"
    assert_includes @cache, "shouldWatchSavedPage"
    assert_includes @cache, "stopInternetWatch"
    refute_includes @retry, 'fetch("/up"'
    refute_includes @cache, "window.location.reload()"
  end

  test "a fresh page starts no internet timer" do
    connect = @cache[/  connect\(\) \{[\s\S]*?\n  \}/]
    assert connect.present?, "connect() missing"
    assert_includes connect, "shouldWatchSavedPage()"
    watch_at = connect.index("startInternetWatch")
    guard_at = connect.index("shouldWatchSavedPage()")
    assert guard_at && watch_at && guard_at < watch_at
    assert_includes @check, "export function shouldWatchSavedPage()"
    assert_includes @check, "isSavedOfflinePage() && !isNoInternetPage()"
  end

  test "typed text or an open sheet stops a saved page from opening again" do
    assert_includes @cache, "pageHasTypedTextOrOpenSheet"
    busy = @check[/export function pageHasTypedTextOrOpenSheet\(\) \{[\s\S]*?\n\}/]
    assert busy.present?, "pageHasTypedTextOrOpenSheet() missing"
    assert_includes @check[/function fieldHasTypedText[\s\S]*?\n\}/], "field.value !== field.defaultValue"
    assert_includes @check[/function elementIsVisible[\s\S]*?\n\}/], "checkVisibility"
    refute_includes @check, "details[open]"
    assert_includes @check, "if (watchCanOpen && !watchCanOpen()) return false"
    can_open = @check[/async function runCheck\(\) \{[\s\S]*?\n\}/]
    assert can_open.present?, "runCheck() missing"
    ping_at = can_open.index("await ping()")
    busy_at = can_open.index("watchCanOpen")
    open_at = can_open.index("openCurrentAddress()")
    assert ping_at && busy_at && ping_at < busy_at
    assert open_at && busy_at < open_at
  end

  test "You're back shows only on a fresh page, once, and not with an old mark" do
    show = @cache[/  showYouAreBackIfNeeded\(\) \{[\s\S]*?\n  \}/]
    assert show.present?, "showYouAreBackIfNeeded() missing"
    assert_includes show, "isSavedOfflinePage() || isNoInternetPage()"
    assert_includes show, "internetBackMarkIsFresh()"
    assert_includes show, "clearInternetBackMark()"
    assert_includes @check, "BACK_MARK_MAX_MS = 60000"
    assert_includes @check, "markInternetBack()"
    assert_includes @banner, 't("offline.youre_back")'
    assert_includes @banner, 'role="status"'
    en = Rails.root.join("config/locales/en.yml").read
    assert_includes en, "You're back! Your page is fresh."
    fresh_at = show.index("internetBackMarkIsFresh()")
    clear_at = show.index("clearInternetBackMark()")
    assert fresh_at && clear_at && fresh_at < clear_at
  end
end
