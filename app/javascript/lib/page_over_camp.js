import { Controller } from "@hotwired/stimulus"
import { prefersReducedMotion, sound } from "lib/lp_feedback"

const CLOSE_MS = 380

// A full-screen <dialog> on top of an open camp ("Edit camp", "Add a battle"):
// it slides in and out, and Back closes only this page, not the camp underneath.
export default class PageOverCamp extends Controller {
  connect() {
    if (this.element.open) this.element.close()
    this._onPopState = () => this.backPressed()
    window.addEventListener("popstate", this._onPopState)
  }

  disconnect() {
    window.removeEventListener("popstate", this._onPopState)
    window.clearTimeout(this._closeTimer)
    window.clearTimeout(this._releaseTimer)
    if (this.element.open) this.element.close()
  }

  // Call it when the page is filled in and ready to be seen.
  showOver(campId) {
    this._campId = String(campId)
    this.element.classList.remove("is-closing")
    this.element.showModal()
    this.markCampStep()
    history.pushState({ lpTrailPageOverCamp: this._campId }, "", window.location.href)
    this._pushed = true
    window.clearTimeout(this._releaseTimer)
    this.element.dataset.ownsBack = "true"
    sound("page_open")
  }

  close(event) {
    event?.preventDefault()
    if (!this.element.open || this._closing) return

    this._closing = true
    this.dropHistoryStep()
    sound("page_close")
    this.element.classList.add("is-closing")
    this._closeTimer = window.setTimeout(() => this.element.close(), prefersReducedMotion() ? 0 : CLOSE_MS)
  }

  cancel(event) {
    this.close(event)
  }

  // Also runs when the phone closes the page without asking.
  closed() {
    window.clearTimeout(this._closeTimer)
    this._closing = false
    this.element.classList.remove("is-closing")
    this.dropHistoryStep()
  }

  // Closed with a button: also take away the step that Back would have used.
  dropHistoryStep() {
    if (!this._pushed) return

    this._pushed = false
    history.back()
    this.releaseBack(1000)
  }

  backPressed() {
    if (!this.element.dataset.ownsBack) return

    window.setTimeout(() => this.markCampStep(), 0)
    this.releaseBack(0)
    if (!this._pushed) return
    this._pushed = false
    this.close()
  }

  // The history step of the open camp. Turbo marks a step as its own after Back, and would
  // load the page again the next time we come back to it, so we put our own mark on it.
  markCampStep() {
    history.replaceState({ lpTrailCampSheet: this._campId }, "", window.location.href)
  }

  // While data-owns-back is set, the camp underneath ignores Back (trail-camp-sheet#onPopState).
  // Always let go a moment later, because either page can hear Back first.
  releaseBack(wait) {
    window.clearTimeout(this._releaseTimer)
    this._releaseTimer = window.setTimeout(() => { delete this.element.dataset.ownsBack }, wait)
  }

  // Escape and typing belong to this page, not to the camp underneath.
  keepKeys(event) {
    event.stopPropagation()
  }
}
