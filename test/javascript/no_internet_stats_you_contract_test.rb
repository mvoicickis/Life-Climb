# frozen_string_literal: true

require "test_helper"

# Source contracts: Stats and You stay usable on a saved page without internet.
class NoInternetStatsYouContractTest < ActiveSupport::TestCase
  setup do
    @cache = Rails.root.join("app/javascript/controllers/offline_page_cache_controller.js").read
    @css = Rails.root.join("app/assets/stylesheets/today_v2.css").read
    @trail = Rails.root.join("app/assets/stylesheets/mountain_trail.css").read
    @banner = Rails.root.join("app/views/shared/_offline_snapshot_banner.html.erb").read
    @en = Rails.root.join("config/locales/en.yml").read
    @sound = Rails.root.join("app/javascript/controllers/sound_setting_controller.js").read
    @vibration = Rails.root.join("app/javascript/controllers/vibration_setting_controller.js").read
  end

  test "turbo-false forms stop before sign-out clearing, and only when there is no internet" do
    connect = @cache[/  connect\(\) \{[\s\S]*?\n  \}/]
    assert connect.present?, "connect() missing"
    assert_includes connect, "startNoInternetGuard()"

    start = @cache[/  startNoInternetGuard\(\) \{[\s\S]*?\n  \}/]
    assert start.present?, "startNoInternetGuard() missing"
    assert_includes start, 'document.addEventListener("submit", this.boundGuardSubmit, true)'
    assert_includes start, 'document.addEventListener("click", this.boundGuardClick, true)'

    guard = @cache[/  guardOfflineSubmit\(event\) \{[\s\S]*?\n  \}/]
    assert guard.present?, "guardOfflineSubmit() missing"
    check_at = guard.index("hasNoInternet()")
    turbo_at = guard.index('data-turbo") !== "false"')
    prevent_at = guard.index("preventDefault()")
    stop_at = guard.index("stopImmediatePropagation()")
    note_at = guard.index("showTryAgainNote()")
    assert check_at, "guard must call hasNoInternet()"
    assert turbo_at && check_at < turbo_at
    assert prevent_at && check_at < prevent_at
    assert stop_at && prevent_at < stop_at
    assert note_at && stop_at < note_at
    assert_includes guard, "if (!hasNoInternet()) return"

    sign_out = @cache[/  async clearBeforeSignOut\(event\) \{[\s\S]*?\n  \}/]
    assert sign_out.present?, "clearBeforeSignOut() missing"
    refute_includes sign_out, "hasNoInternet()"
    refute_includes sign_out, "stopImmediatePropagation()"
  end

  test "month arrows stay put and show the try-again note without internet" do
    guard = @cache[/  guardOfflineMonthNav\(event\) \{[\s\S]*?\n  \}/]
    assert guard.present?, "guardOfflineMonthNav() missing"
    assert_includes guard, "if (!hasNoInternet()) return"
    assert_includes guard, "a.lp-stats-cal__nav"
    assert_includes guard, "preventDefault()"
    assert_includes guard, "stopImmediatePropagation()"
    assert_includes guard, "showTryAgainNote()"
  end

  test "try-again note uses the pill, lasts 3 seconds, and starts the saved-page internet check" do
    note = @cache[/  showTryAgainNote\(message\) \{[\s\S]*?\n  \}/]
    assert note.present?, "showTryAgainNote() missing"
    assert_includes note, 'meta[name="lp-no-internet-try-note"]'
    assert_includes note, "isSavedOfflinePage()"
    assert_includes note, "lp:no-internet-note"
    assert_includes note, "TRY_NOTE_MS"
    assert_includes note, 'classList.add("is-short-note")'
    assert_includes @cache, "TRY_NOTE_MS = 3000"
    assert_includes @banner, 'data-offline-page-cache-target="savedText"'
    assert_includes @en, "No internet yet. Try this again when you're back."

    restore = @cache[/  restoreTryAgainNote\(\) \{[\s\S]*?\n  \}/]
    assert restore.present?, "restoreTryAgainNote() missing"
    assert_includes restore, 'classList.remove("is-short-note")'

    hide = @cache[/  hideYouAreBack\(\) \{[\s\S]*?\n  \}/]
    assert hide.present?, "hideYouAreBack() missing"
    assert_includes hide, 'classList.remove("is-youre-back", "is-fading", "is-short-note")'
  end

  test "pill is fixed on every page and saved Stats or You use padding-top" do
    fixed = @css[/\.lp-offline-snapshot-banner:not\(\[hidden\]\) \{[\s\S]*?\n\}/]
    assert fixed, "expected fixed pill rule for all visible banners"
    assert_includes fixed, "position: fixed"
    assert_includes fixed, "z-index: 120"
    other_saved = @css[/\/\* Other saved pages[\s\S]*?\.lp-legacy-host-banner/]
    assert other_saved.present?, "expected Other saved pages block"
    refute_includes other_saved, "display: flex"
    refute_includes other_saved, "flex: 1 1 auto"
    assert_includes other_saved, "padding-top: 3.5rem"
    assert_includes other_saved, ":not(:has(.lp-offline-snapshot-banner.is-short-note))"
    assert_includes other_saved, 'html:has(meta[name="lp-offline-snapshot-at"][content])'
  end

  test "sound and vibration use lp:short-note instead of window.alert" do
    [ @sound, @vibration ].each do |source|
      toggle = source[/  async toggle\(event\) \{[\s\S]*?\n  \}/]
      assert toggle.present?, "toggle() missing"
      refute_includes toggle, "window.alert"
      assert_includes toggle, "hasNoInternet()"
      assert_includes toggle, 'meta[name="lp-no-internet-try-note"]'
      assert_includes toggle, "notSavedValue"
      assert_includes toggle, '"lp:short-note"'
    end

    connect = @cache[/  connect\(\) \{[\s\S]*?\n  \}/]
    assert_includes connect, '"lp:short-note"'
    assert_includes @cache, 'window.removeEventListener("lp:short-note", this.boundShortNote)'
    handler = @cache[/this\.boundShortNote = \(event\) => \{[\s\S]*?\n    \}/]
    assert handler.present?, "boundShortNote handler missing"
    assert_includes handler, "showTryAgainNote(message)"
  end

  test "You're back keeps Today content down until it fades" do
    first_pad = @css.index(".lp-dash.is-today-v2.is-today-photo .lp-today-scroll__pad {")
    back_pad = @css.index(".lp-game:has(.lp-offline-snapshot-banner.is-youre-back:not([hidden]):not(.is-fading)) .lp-dash.is-today-v2.is-today-photo .lp-today-scroll__pad")
    fade_pad = @css.index(".lp-game:has(.lp-offline-snapshot-banner.is-youre-back.is-fading:not([hidden])) .lp-dash.is-today-v2.is-today-photo .lp-today-scroll__pad")
    assert first_pad, "expected the first Today pad rule"
    assert back_pad && first_pad < back_pad, "You're back pad rule must stay below the first pad rule"
    assert fade_pad && back_pad < fade_pad

    show = @cache[/  showYouAreBackIfNeeded\(\) \{[\s\S]*?\n  \}/]
    assert show.present?, "showYouAreBackIfNeeded() missing"
    fade_at = show.index('classList.add("is-fading")')
    hide_at = show.rindex("hideYouAreBack()")
    assert fade_at && hide_at && fade_at < hide_at
    assert_includes @css, "transition: padding-top 320ms var(--lp-ease-out)"
    assert_includes @css, "prefers-reduced-motion: reduce"
    assert_includes @banner, 'sessionStorage.getItem("lpInternetBackAt")'
  end

  test "a short message is cleared before Turbo keeps a copy of the page" do
    assert_includes @cache, 'document.addEventListener("turbo:before-cache", this.boundResetPill)'
    assert_includes @cache, 'document.removeEventListener("turbo:before-cache", this.boundResetPill)'
    reset = @cache[/  resetPillBeforeCache\(\) \{[\s\S]*?\n  \}/]
    assert reset.present?, "resetPillBeforeCache() missing"
    assert_includes reset, "restoreTryAgainNote()"
    assert_includes reset, "hideYouAreBack()"
  end

  test "Mountain photo stays on the real safe top while the pill moves the top buttons" do
    scroll = @trail[/\.lp-trail\.is-v4 \.lp-trail__scroll \{[\s\S]*?\n\}/]
    assert scroll.present?, "expected v4 trail scroll rule"
    assert_includes scroll, "padding-top: var(--lp-safe-top)"
    assert_includes @trail, "padding-top: calc(var(--lp-safe-top) - 3.5rem)"
    assert_includes @css, ".lp-offline-snapshot-banner.is-youre-back:not([hidden]):not(.is-fading)):has(.lp-rpg.is-focus-phase) .lp-main"
  end
end
