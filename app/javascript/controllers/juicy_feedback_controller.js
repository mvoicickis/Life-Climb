import { Controller } from "@hotwired/stimulus"
import {
  lockWinSubmit,
  rollbackTodayWinRow,
  showWinSaveNotice,
  clearWinSaveNotice,
  turboSubmitOk,
  turboSubmitNetworkFailed,
  winSubmitHostFromForm,
  storeWinTickOrigin
} from "lib/battle_win_feedback"
import { enqueueTodayWin, snapshotTodayWinForm } from "lib/today_win_queue"
import { hasNoInternet, noInternetWinNote } from "lib/no_internet"
import { burst, hapticSuccess, markTapBurst, prefersReducedMotion } from "lib/lp_feedback"

// Click-time bounce + flat particle burst. No "+N Battle strength" float on win.
// When suppressReloadCelebrate is true (battle Win), set sessionStorage so
// battle_day skips post-reload celebrate.
const SUPPRESS_KEY = "lpJuicySuppressCelebrate"

export default class extends Controller {
  static values = {
    suppressReloadCelebrate: { type: Boolean, default: false },
    deferReward: { type: Boolean, default: false },
    winNotSaved: { type: String, default: "" },
    delay: { type: Number, default: 500 },
    popAmount: { type: Number, default: 0 }
  }

  play(event) {
    if (this.allowNextSubmit) {
      this.allowNextSubmit = false
      if (this.queuesTodayBattleWin()) {
        event.preventDefault()
        this.queueTodayBattleWin()
      }
      return
    }

    if (hasNoInternet()) {
      event.preventDefault()
      const rowHost = winSubmitHostFromForm(this.element)
      const note = noInternetWinNote()
      if (note && rowHost) showWinSaveNotice(rowHost, note)
      return
    }

    // Quantified objective: first submit opens the amount dialog — don't delay.
    const qtyHost = this.element.closest("[data-controller~='quantity-complete']")
    if (qtyHost) {
      const qty = this.application.getControllerForElementAndIdentifier(qtyHost, "quantity-complete")
      if (qty && !qty.readyToSubmit) return
    }

    const rowHost = winSubmitHostFromForm(this.element)
    if (this.deferRewardValue && rowHost?.dataset?.winInFlight === "1") {
      event.preventDefault()
      return
    }

    event.preventDefault()
    if (this.playing) return
    this.playing = true

    const host = this.element.closest(".lp-dash-tcard, .lp-dash-checklist__obj, .lp-today-v2-row") || this.element
    const popAmount = this.resolvedPopAmount()
    const reduceMotion = prefersReducedMotion()
    const battleWin = this.deferRewardValue

    if (battleWin) hapticSuccess()

    if (!reduceMotion) {
      this.bounce(host)
      burst(host, { density: "juicy" })
      if (battleWin) {
        markTapBurst()
        const tick =
          rowHost?.querySelector(".lp-today-v2-row__box") ||
          rowHost?.querySelector(".lp-today-v2-row__check") ||
          host
        storeWinTickOrigin(tick)
      }
      if (popAmount > 0) this.floatHabitPop(host, popAmount)
    }

    if (battleWin) {
      clearWinSaveNotice(rowHost)
      lockWinSubmit(rowHost, true)
      rowHost?.classList.add("is-struck")
      rowHost?.querySelector(".lp-today-v2-row__box")?.classList.add("is-won")
      this.allowNextSubmit = true
      this.playing = false
      window.requestAnimationFrame(() => {
        if (this.queuesTodayBattleWin()) {
          this.allowNextSubmit = false
          this.queueTodayBattleWin()
        } else if (typeof this.element.requestSubmit === "function") {
          this.element.requestSubmit()
        } else {
          this.element.submit()
        }
      })
      return
    }

    if (this.suppressReloadCelebrateValue) {
      try {
        window.sessionStorage.setItem(SUPPRESS_KEY, "1")
      } catch (_err) {
        // storage unavailable — reload may double-celebrate once
      }
    }

    const wait = reduceMotion ? 0 : this.delayValue
    window.setTimeout(() => {
      this.allowNextSubmit = true
      this.playing = false
      if (typeof this.element.requestSubmit === "function") {
        this.element.requestSubmit()
      } else {
        this.element.submit()
      }
    }, wait)
  }

  winSubmitEnd(event) {
    if (!this.deferRewardValue) return
    if (this.queuesTodayBattleWin()) return

    this.finishWinSubmit(
      winSubmitHostFromForm(event.target),
      turboSubmitOk(event),
      turboSubmitNetworkFailed(event)
    )
  }

  queuesTodayBattleWin() {
    return this.deferRewardValue && Boolean(this.element.closest(".lp-today-v2-row"))
  }

  queueTodayBattleWin() {
    const form = this.element
    const rowHost = winSubmitHostFromForm(form)
    const snapshot = snapshotTodayWinForm(form)
    enqueueTodayWin({
      ...snapshot,
      onSuccess: () => this.finishWinSubmit(rowHost, true),
      onFailure: (info) => this.finishWinSubmit(rowHost, false, info?.networkFailed),
      onAbort: () => {
        lockWinSubmit(rowHost, false)
        this.playing = false
      }
    })
  }

  finishWinSubmit(rowHost, ok, networkFailed = false) {
    lockWinSubmit(rowHost, false)
    this.playing = false

    if (ok) {
      if (this.suppressReloadCelebrateValue) {
        try {
          window.sessionStorage.setItem(SUPPRESS_KEY, "1")
        } catch (_err) {
          // storage unavailable
        }
      }
      return
    }

    rollbackTodayWinRow(rowHost)
    const message = networkFailed ? noInternetWinNote() : this.winNotSavedValue
    if (message && rowHost) showWinSaveNotice(rowHost, message)
  }

  resolvedPopAmount() {
    if (this.popAmountValue > 0) return this.popAmountValue
    const raw = this.element.dataset.popAmount || "0"
    const n = Number.parseFloat(raw)
    return Number.isFinite(n) && n > 0 ? n : 0
  }

  floatHabitPop(host, amount) {
    const chip = document.createElement("span")
    chip.className = "lp-habit-pop"
    chip.setAttribute("aria-hidden", "true")
    const label = Number.isInteger(amount) ? amount.toLocaleString() : String(amount)
    chip.textContent = `+${label}`
    host.appendChild(chip)
    window.setTimeout(() => chip.remove(), 900)
  }

  bounce(host) {
    host.classList.remove("is-juicy")
    void host.offsetWidth
    host.classList.add("is-juicy")
    window.setTimeout(() => host.classList.remove("is-juicy"), 700)
  }
}
