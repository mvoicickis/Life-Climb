import { Controller } from "@hotwired/stimulus"
import { requestReview } from "lib/lp_feedback"
import { queueIdle } from "lib/lp_overlay_queue"

const SETTLE_MS = 300
const SAFETY_MS = 1000
const REVIEW_MS = 5000

// Reveals the camp-done card once streams settle and blocking moments are quiet.
export default class extends Controller {
  static values = {
    notSaved: { type: String, default: "" },
    review: { type: Boolean, default: false },
    reopenLabel: { type: String, default: "" }
  }

  connect() {
    if (this.reviewValue) {
      this.watchUntilQuiet()
      requestAnimationFrame(() => this.armReviewWhenIdle())
      return
    }
    this.revealTimer = window.setTimeout(() => this.revealWhenQuiet(), SETTLE_MS)
    this.safetyTimer = window.setTimeout(() => this.revealIfStillHidden(), SAFETY_MS)
    this.watchBlockerLeave()
  }

  disconnect() {
    window.clearTimeout(this.revealTimer)
    window.clearTimeout(this.safetyTimer)
    window.clearTimeout(this.reviewTimer)
    this.stopBlockerLeaveWatch()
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

  armReviewWhenIdle() {
    if (!this.element.isConnected) return
    if (this.blockedByMoment()) {
      this.cancelReview()
      this.watchUntilQuiet()
      return
    }
    this.stopQuietWatch()
    this.armReview()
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

  revealIfStillHidden() {
    if (!this.element.isConnected) return
    if (!this.element.hidden) return
    this.revealWhenQuiet()
  }

  watchBlockerLeave() {
    if (this._blockerLeaveWatch) return
    this._blockerLeaveWatch = true
    this._blockerObserver = new MutationObserver((records) => {
      for (const record of records) {
        for (const node of record.removedNodes) {
          if (this.isRevealBlockerNode(node)) {
            this.revealWhenQuiet()
            return
          }
        }
      }
    })
    this._blockerObserver.observe(document.body, { childList: true, subtree: true })
  }

  stopBlockerLeaveWatch() {
    this._blockerObserver?.disconnect()
    this._blockerObserver = null
    this._blockerLeaveWatch = false
  }

  isRevealBlockerNode(node) {
    if (!(node instanceof Element)) return false
    if (node.matches('[data-controller~="today-finale"], [data-controller~="first-tip"]')) return true
    return Boolean(node.querySelector('[data-controller~="today-finale"], [data-controller~="first-tip"]'))
  }

  blockedByMoment() {
    if (!queueIdle()) return true
    if (document.querySelector('[data-controller~="today-finale"]')) return true
    if (document.querySelector('[data-controller~="today-camp-finished-moment"]')) return true
    if (document.querySelector('[data-controller~="streak-moment"]')) return true
    if (document.querySelector("#climb-reward-host dialog[open], #climb-reward-host dialog[hidden]")) return true
    return false
  }

  watchUntilQuiet() {
    if (this._quietWatch) return
    this._quietWatch = true
    this._onOverlayIdle = () => this.reviewValue ? this.armReviewWhenIdle() : this.revealWhenQuiet()
    document.addEventListener("lp-overlay-idle", this._onOverlayIdle)
    this.observer = new MutationObserver(() => this.reviewValue ? this.armReviewWhenIdle() : this.revealWhenQuiet())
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
    if (this.reviewValue) this.armReviewWhenIdle()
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
