import { Controller } from "@hotwired/stimulus"
import { setVibrationEnabled } from "lib/lp_feedback"
import { hasNoInternet } from "lib/no_internet"

// You → App → Vibration toggle. Patches users.vibration_enabled and updates lp_feedback meta.
export default class extends Controller {
  static targets = ["switch"]
  static values = {
    url: String,
    enabled: { type: Boolean, default: true },
    notSaved: { type: String, default: "Not saved. Tap to try again." }
  }

  connect() {
    this.syncSwitch()
    setVibrationEnabled(this.enabledValue)
  }

  async toggle(event) {
    event.preventDefault()
    if (this.saving) return

    const next = !this.enabledValue
    this.enabledValue = next
    this.syncSwitch()
    setVibrationEnabled(next)

    this.saving = true
    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new URLSearchParams()
    body.set("user[vibration_enabled]", next ? "1" : "0")
    body.set("authenticity_token", token || "")

    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        headers: {
          Accept: "application/json",
          "X-CSRF-Token": token || "",
          "X-Requested-With": "XMLHttpRequest"
        },
        body,
        credentials: "same-origin"
      })
      if (!response.ok) throw new Error("not_ok")
    } catch (_err) {
      this.enabledValue = !next
      this.syncSwitch()
      setVibrationEnabled(this.enabledValue)
      const tryNote = document.querySelector('meta[name="lp-no-internet-try-note"]')?.content
      const message = hasNoInternet() ? tryNote : this.notSavedValue
      if (message) {
        window.dispatchEvent(new CustomEvent("lp:short-note", { detail: { message } }))
      }
    } finally {
      this.saving = false
    }
  }

  syncSwitch() {
    if (!this.hasSwitchTarget) return
    this.switchTarget.classList.toggle("is-on", this.enabledValue)
    this.switchTarget.setAttribute("aria-checked", this.enabledValue ? "true" : "false")
  }
}