import { Controller } from "@hotwired/stimulus"
import { hapticTap, prefersReducedMotion, sound } from "lib/lp_feedback"
import { typeClick } from "lib/camp_form_feel"
import { hasNoInternet, noInternetWinNote } from "lib/no_internet"
import { fitNumber, readNumber, stayAboveKeyboard } from "lib/ask_number"

const CLOSE_MS = 220

// "How many pages today?": one question, everything else steps back. One window for the whole Mountain.
// Opened by trail-canvas#openLog. Any number wins the battle.
export default class extends Controller {
  static targets = ["title", "question", "amount", "unit", "last", "error", "save", "projectId", "battleId"]
  static values = {
    question: String,
    questionBare: String,
    last: String,
    win: String,
    save: String,
    needNumber: String,
    notSaved: String
  }

  connect() {
    if (this.element.open) this.element.close()
  }

  disconnect() {
    this.stopFollowing()
    window.clearTimeout(this._closeTimer)
    if (this.element.open) this.element.close()
  }

  open(battle) {
    if (this.element.open) return

    const unit = battle.unit || ""
    this.projectIdTarget.value = battle.projectId || ""
    this.battleIdTarget.value = battle.battleId || ""
    this.titleTarget.textContent = battle.projectTitle || ""
    this.questionTarget.textContent = unit ? this.questionValue.replace("%{unit}", unit) : this.questionBareValue
    this.unitTarget.textContent = unit
    this.saveTarget.textContent = battle.battleId ? this.winValue : this.saveValue
    const last = Number.parseFloat(battle.lastLog)
    this.lastTarget.hidden = !Number.isFinite(last)
    this.lastTarget.textContent = Number.isFinite(last) ? this.lastValue.replace("%{amount}", String(last)) : ""
    this.amountTarget.value = ""
    fitNumber(this.amountTarget)
    this.showError("")
    this.setSaving(false)

    this.element.classList.remove("is-closing")
    this.element.showModal()
    this._stopFollowing = stayAboveKeyboard(this.element)
    hapticTap()
    sound("page_open")
    this.amountTarget.focus({ preventScroll: true })
  }

  close(event) {
    event?.preventDefault()
    if (!this.element.open || this._closing) return

    this._closing = true
    sound("page_close")
    this.element.classList.add("is-closing")
    this._closeTimer = window.setTimeout(() => this.element.close(), prefersReducedMotion() ? 0 : CLOSE_MS)
  }

  // Also runs when the phone closes the window without asking.
  closed() {
    window.clearTimeout(this._closeTimer)
    this._closing = false
    this.element.classList.remove("is-closing")
    this.stopFollowing()
  }

  closeOutside(event) {
    if (event.target === this.element) this.close(event)
  }

  // Escape and typing belong to this window, not to the camp underneath.
  keepKeys(event) {
    event.stopPropagation()
  }

  typed() {
    this.showError("")
    fitNumber(this.amountTarget)
    typeClick()
  }

  async save(event) {
    event.preventDefault()
    if (this._saving || this._closing) return

    const amount = readNumber(this.amountTarget.value)
    if (!amount) {
      this.showError(this.needNumberValue)
      this.amountTarget.focus()
      return
    }
    if (hasNoInternet()) {
      this.showError(noInternetWinNote() || this.notSavedValue)
      return
    }

    hapticTap()
    this.showError("")
    this.setSaving(true)

    const form = event.currentTarget
    const body = new FormData(form)
    body.set("amount", String(amount))

    try {
      const response = await fetch(form.action, {
        method: "POST",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || ""
        },
        body,
        credentials: "same-origin"
      })
      const type = response.headers.get("content-type") || ""
      if (!response.ok || response.redirected || !type.includes("turbo-stream")) throw new Error("number not saved")

      window.Turbo.renderStreamMessage(await response.text())
      this.close()
      this.showWonBar()
    } catch (_error) {
      this.setSaving(false)
      this.showError(this.notSavedValue)
    }
  }

  // The answer just put a new "Won" bar in the open camp. Let the camp show it.
  showWonBar() {
    requestAnimationFrame(() => requestAnimationFrame(() => {
      const mountain = document.getElementById("mountain-trail")
      const camp = mountain && this.application.getControllerForElementAndIdentifier(mountain, "trail-camp-sheet")
      const campId = camp?._openCampId
      if (campId && campId !== "base") camp.showCampOverlays(campId)
    }))
  }

  stopFollowing() {
    this._stopFollowing?.()
    this._stopFollowing = null
  }

  setSaving(on) {
    this._saving = on
    this.saveTarget.disabled = on
    this.saveTarget.classList.toggle("is-saving", on)
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = !message
  }
}
