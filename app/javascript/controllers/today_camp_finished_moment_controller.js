import { Controller } from "@hotwired/stimulus"
import { enqueue, release } from "lib/lp_overlay_queue"
import { haptic, sound, prefersReducedMotion } from "lib/lp_feedback"

const OVERLAY_OPEN = "lp-overlay-open"

// Full-screen camp-finished celebration — waits on the overlay queue (preview slice).
export default class extends Controller {
  static targets = [ "battlesCount", "battlesLabel", "daysCount", "daysLabel", "campsLine", "campsLabel" ]
  static values = {
    battlesWon: Number,
    daysClimbed: Number,
    campsDone: Number,
    campsTotal: Number
  }

  connect() {
    this.readLabelValues()
    this.dropLinkParam()
    this.element.hidden = true
    this._onBeforeVisit = () => this.clearOverlayOpen()
    document.addEventListener("turbo:before-visit", this._onBeforeVisit)
    enqueue("camp_finished", {
      open: () => this.reveal(),
      onFail: () => release("camp_finished")
    })
  }

  disconnect() {
    document.removeEventListener("turbo:before-visit", this._onBeforeVisit)
    this.clearOverlayOpen()
    release("camp_finished")
  }

  // Opened with ?camp_finished=ID: loading the page again is not a second party.
  dropLinkParam() {
    const url = new URL(window.location.href)
    if (!url.searchParams.has("camp_finished")) return
    url.searchParams.delete("camp_finished")
    window.history.replaceState(window.history.state, "", `${url.pathname}${url.search}${url.hash}`)
  }

  readLabelValues() {
    this._battlesLabel = this.hasBattlesLabelTarget ? this.battlesLabelTarget.textContent.trim() : ""
    this._daysLabel = this.hasDaysLabelTarget ? this.daysLabelTarget.textContent.trim() : ""
  }

  reveal() {
    if (!this.element.isConnected) {
      release("camp_finished")
      return
    }
    this.element.hidden = false
    this.markOverlayOpen()
    const reduce = prefersReducedMotion()
    this.element.classList.add("is-final")
    if (!reduce) this.element.classList.add("is-impact")
    sound("all_won")
    haptic([ 20, 40, 20 ])
    this.revealStats()
  }

  revealStats() {
    const reduce = prefersReducedMotion()
    if (this.hasBattlesCountTarget) {
      this.revealCountStat(this.battlesCountTarget, this.battlesLabelTarget, this.battlesWonValue, this._battlesLabel, reduce)
    }
    if (this.hasDaysCountTarget) {
      this.revealCountStat(this.daysCountTarget, this.daysLabelTarget, this.daysClimbedValue, this._daysLabel, reduce)
    }
    if (this.hasCampsLineTarget) {
      this.revealCampsLine(reduce)
    }
  }

  revealCampsLine(reduce) {
    const done = this.campsDoneValue || 0
    const total = this.campsTotalValue || 1
    if (reduce) {
      this.campsLineTarget.textContent = `${done} of ${total}`
      return
    }
    const start = performance.now()
    const ms = 700
    const frame = (now) => {
      const t = Math.min(1, (now - start) / ms)
      const current = Math.round((1 - Math.pow(1 - t, 3)) * done)
      this.campsLineTarget.textContent = `${current} of ${total}`
      if (t < 1) requestAnimationFrame(frame)
    }
    requestAnimationFrame(frame)
  }

  revealCountStat(countEl, labelEl, to, label, reduce) {
    if (labelEl && label) labelEl.textContent = label
    if (reduce) {
      countEl.textContent = String(to)
      return
    }
    this.countUp(countEl, to, 700)
  }

  continue(event) {
    event?.preventDefault?.()
    this.clearOverlayOpen()
    release("camp_finished")
    this.element.remove()
  }

  countUp(el, to, ms) {
    const start = performance.now()
    const frame = (now) => {
      const t = Math.min(1, (now - start) / ms)
      el.textContent = String(Math.round((1 - Math.pow(1 - t, 3)) * to))
      if (t < 1) requestAnimationFrame(frame)
    }
    requestAnimationFrame(frame)
  }

  markOverlayOpen() {
    document.body.classList.add(OVERLAY_OPEN)
  }

  clearOverlayOpen() {
    document.body.classList.remove(OVERLAY_OPEN)
  }
}