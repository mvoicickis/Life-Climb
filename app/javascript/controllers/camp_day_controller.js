import { Controller } from "@hotwired/stimulus"
import { dayName } from "lib/aim_date"
import { hapticSuccess, hapticTap, prefersReducedMotion, sound } from "lib/lp_feedback"
import { enqueue, release } from "lib/lp_overlay_queue"

const TURN = "camp_day"
const SETTLE_MS = 600
const CLOSE_MS = 220
const MOVED_MS = 1900
// A page that comes back from memory must not ask again after the climber closed the window.
const asked = new Set()

// "Your day is here!": the day the climber picked for a camp has come.
// As a window it comes up on any tab until the climber closes it or answers.
// Showing it is not enough: a tap on the notification opens Today twice, and the second page
// takes the window away before anyone can read it.
// Closed, the same question waits as a card in the camp.
export default class extends Controller {
  static targets = [ "window", "stage", "bubble", "question", "button", "error", "moreTime" ]
  static values = {
    id: Number,
    key: String,
    url: String,
    finishUrl: String,
    partyUrl: String,
    movedBubble: String,
    moved: String
  }

  connect() {
    // Turbo can bring back a picture of the page with the window still open in it.
    if (this.hasWindowTarget && this.windowTarget.open) this.windowTarget.close()
    if (!this.hasWindowTarget || asked.has(this.keyValue)) return
    if (document.documentElement.hasAttribute("data-turbo-preview") || !navigator.onLine) return

    enqueue(TURN, {
      open: () => { this._showTimer = window.setTimeout(() => this.show(), SETTLE_MS) },
      onFail: () => release(TURN)
    })
  }

  disconnect() {
    window.clearTimeout(this._showTimer)
    window.clearTimeout(this._closeTimer)
    if (!this.hasWindowTarget) return
    if (this.windowTarget.open) this.windowTarget.close()
    release(TURN)
  }

  // --- The window ---

  show() {
    // Never in the way of someone who is already doing something. It comes on the next page.
    if (!this.element.isConnected || this.busy()) return release(TURN)

    this.windowTarget.showModal()
    this.questionTarget.focus({ preventScroll: true })
    sound("page_open")
  }

  busy() {
    const field = document.activeElement
    const typing = field?.matches("input, textarea") && field.value !== ""
    return typing || Boolean(document.querySelector("dialog[open]"))
  }

  // The climber closed it: this date is not asked about again.
  close() {
    if (!this.hasWindowTarget || !this.windowTarget.open || this._saving) return

    if (!this._moved) {
      asked.add(this.keyValue)
      this.send(this.urlValue, "POST").catch(() => {})
    }
    this.hide()
  }

  hide() {
    if (!this.windowTarget.open) return

    window.clearTimeout(this._closeTimer)
    this.windowTarget.classList.add("is-closing")
    this._closeTimer = window.setTimeout(() => this.windowTarget.close(), prefersReducedMotion() ? 0 : CLOSE_MS)
  }

  cancel(event) {
    event.preventDefault()
    this.close()
  }

  closed() {
    window.clearTimeout(this._closeTimer)
    this.windowTarget.classList.remove("is-closing")
    release(TURN)
  }

  // Escape closes this window, not the camp behind it.
  keepKeys(event) {
    event.stopPropagation()
  }

  // --- "Yes, I made it" ---

  async finish() {
    if (this._saving) return
    hapticTap()
    this.setSaving(true)

    try {
      await this.send(this.finishUrlValue, "POST")
      hapticSuccess()
      window.Turbo.visit(this.partyUrlValue)
    } catch (_error) {
      this.failed()
    }
  }

  // --- "Give me more time" ---

  more() {
    if (this._saving) return
    this.showError(false)
    if (this.hasStageTarget) this.stageTarget.classList.add("is-behind")
    this.moreTimeTarget.dispatchEvent(new CustomEvent("aim-date:open"))
  }

  askClosed() {
    if (this.hasStageTarget) this.stageTarget.classList.remove("is-behind")
  }

  async picked({ detail: { day } }) {
    this.setSaving(true)
    try {
      await this.send(this.urlValue, "PATCH", new URLSearchParams({ aim_on: day }))
      this.setSaving(false)
      this.movedTo(day)
    } catch (_error) {
      this.moreTimeTarget.dispatchEvent(new CustomEvent("aim-date:fill", { detail: "" }))
      this.failed()
    }
  }

  movedTo(day) {
    if (this.hasWindowTarget) {
      this._moved = true
      this.bubbleTarget.textContent = this.movedBubbleValue
      this.questionTarget.textContent = this.movedValue.replace("%{day}", () => dayName(day))
      this.stageTarget.classList.add("is-moved")
      window.clearTimeout(this._closeTimer)
      this._closeTimer = window.setTimeout(() => this.hide(), MOVED_MS)
    }
    this.refreshCamp(day)
  }

  // The Mountain may be open behind it: the camp shows the new day right away.
  refreshCamp(day) {
    const camp = document.getElementById(`trail-battles-${this.idValue}`)
    if (!camp) return

    const mountain = document.getElementById("mountain-trail")
    const sheet = mountain && this.application.getControllerForElementAndIdentifier(mountain, "trail-camp-sheet")
    camp.dataset.projectAim = day
    camp.querySelector("[data-controller='camp-day']")?.remove()
    sheet?.refreshAim(this.idValue)
  }

  // --- Saving ---

  async send(url, method, body = null) {
    const response = await fetch(url, {
      method,
      body,
      headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" },
      credentials: "same-origin",
      keepalive: true
    })
    if (response.status !== 204) throw new Error("camp day not saved")
  }

  failed() {
    this.setSaving(false)
    this.showError(true)
  }

  setSaving(on) {
    this._saving = on
    if (on) this.showError(false)
    this.buttonTargets.forEach((button) => {
      button.disabled = on
      button.classList.toggle("is-saving", on)
    })
  }

  showError(on) {
    this.errorTarget.hidden = !on
  }
}
