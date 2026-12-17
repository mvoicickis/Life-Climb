import { Controller } from "@hotwired/stimulus"
import { requestReview } from "lib/lp_feedback"
import { queueIdle } from "lib/lp_overlay_queue"

const UNDO_MS = 4000
const SLIDE_MS = 480
const REVIEW_MS = 5000

// Reveals the camp-done card after the undo window, once the queue and blocking moments are quiet.
export default class extends Controller {
  static values = {
    notSaved: { type: String, default: "" },
    review: { type: Boolean, default: false },
    reopenLabel: { type: String, default: "" }
  }

  connect() {
    if (this.reviewValue) {
      this.armReview()
      return
    }
    this.revealTimer = window.setTimeout(() => this.revealWhenQuiet(), UNDO_MS + SLIDE_MS)
  }

  disconnect() {
    window.clearTimeout(this.revealTimer)
    window.clearTimeout(this.reviewTimer)
    this.stopQuietWatch()
  }

  armReview() {
    window.clearTimeout(this.reviewTimer)
    this.reviewTimer = window.setTimeout(() => {
      this.reviewTimer = null
      if (!this.element.isConnected) return
      const button = this.element.querySelector("button.lp-today-camp-done__quiet")
      if (button && this.reopenLabelValue) button.textContent = this.reopenLabelValue
      requestReview()
    }, REVIEW_MS)
  }

  cancelReview() {
    window.clearTimeout(this.reviewTimer)
    this.reviewTimer = null
  }

  revealWhenQuiet() {
    if (!this.element.isConnected) return
    if (this.blockedByMoment()) {
      this.watchUntilQuiet()
      return
    }
    this.show()
  }

  blockedByMoment() {
    if (!queueIdle()) return true
    if (document.querySelector('[data-controller~="today-finale"]')) return true
    if (document.querySelector('[data-controller~="streak-moment"]')) return true
    if (document.querySelector("#climb-reward-host dialog[open], #climb-reward-host dialog[hidden]")) return true
    return false
  }

  watchUntilQuiet() {
    if (this._quietWatch) return
    this._quietWatch = true
    this._onOverlayIdle = () => this.revealWhenQuiet()
    document.addEventListener("lp-overlay-idle", this._onOverlayIdle)
    this.observer = new MutationObserver(() => this.revealWhenQuiet())
    this.observer.observe(document.body, { childList: true, subtree: true })
  }

  stopQuietWatch() {
    this.observer?.disconnect()
    this.observer = null
    if (this._onOverlayIdle) {
      document.removeEventListener("lp-overlay-idle", this._onOverlayIdle)
      this._onOverlayIdle = null
    }
    this._quietWatch = false
  }

  show() {
    if (!this.element.isConnected) return
    if (this.blockedByMoment()) {
      this.watchUntilQuiet()
      return
    }
    this.stopQuietWatch()
    this.element.hidden = false
    this.element.removeAttribute("hidden")
  }

  addMore(event) {
    event?.preventDefault()
    this.element.hidden = true
    this.element.setAttribute("hidden", "")
    const add = document.querySelector("#today-battlefield-add-host [data-controller~='today-add-battle']")
    if (!add) return
    const controller = this.application.getControllerForElementAndIdentifier(add, "today-add-battle")
    controller?.expand()
  }

  lockSubmit(event) {
    const button = event.target?.querySelector?.("button")
    if (!button || button.disabled) return
    button.disabled = true
    this.clearNotice()
  }

  undoStart(event) {
    this.lockSubmit(event)
    this.cancelReview()
  }

  saveEnded(event) {
    if (event.detail?.success !== false) return
    const button = event.target?.querySelector?.("button")
    if (button) button.disabled = false
    this.showNotSaved()
    if (this.reviewValue) this.armReview()
  }

  showNotSaved() {
    const notice = this.element.querySelector(".lp-today-camp-done__notice")
    if (!notice) return
    notice.textContent = this.notSavedValue
    notice.hidden = false
    notice.removeAttribute("hidden")
  }

  clearNotice() {
    const notice = this.element.querySelector(".lp-today-camp-done__notice")
    if (!notice) return
    notice.textContent = ""
    notice.hidden = true
    notice.setAttribute("hidden", "")
  }
}
