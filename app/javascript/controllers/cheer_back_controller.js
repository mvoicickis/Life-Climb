import { Controller } from "@hotwired/stimulus"

// Today opens with ?cheer_back=1, sends one high-five back, then drops the param.
export default class extends Controller {
  static targets = ["status"]
  static values = {
    url: String,
    sent: String,
    already: String,
    notSaved: String
  }

  connect() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    if (!this.consumeCheerBackParam()) return
    this.send()
  }

  disconnect() {
    this.clearTimers()
  }

  retry(event) {
    if (!this._failed || this._inflight) return
    event.preventDefault()
    this._failed = false
    this.send()
  }

  consumeCheerBackParam() {
    const url = new URL(window.location.href)
    if (url.searchParams.get("cheer_back") !== "1") return false
    url.searchParams.delete("cheer_back")
    const next = `${url.pathname}${url.search}${url.hash}`
    window.history.replaceState(window.history.state, "", next)
    return true
  }

  async send() {
    if (this._inflight) return
    this._inflight = true
    this.clearTimers()

    try {
      const token = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")
      const response = await fetch(this.urlValue, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          Accept: "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": token || ""
        },
        body: "{}"
      })

      if (!response.ok) {
        this.showFailure()
        return
      }

      const payload = await response.json().catch(() => ({}))
      if (payload.status === "sent") this.showStatus(this.sentValue)
      else if (payload.status === "already") this.showStatus(this.alreadyValue)
      else this.hideStatus()
    } catch (_error) {
      this.showFailure()
    } finally {
      this._inflight = false
    }
  }

  showStatus(text) {
    if (!this.hasStatusTarget || !text) return
    this._failed = false
    this.statusTarget.classList.remove("is-fading", "is-retry")
    this.statusTarget.textContent = text
    this.statusTarget.hidden = false
    this.element.hidden = false
    this._fadeTimer = window.setTimeout(() => {
      if (!this.reducedMotion()) this.statusTarget.classList.add("is-fading")
      this._hideTimer = window.setTimeout(() => this.hideStatus(), this.reducedMotion() ? 0 : 400)
    }, 4000)
  }

  showFailure() {
    this._failed = true
    if (!this.hasStatusTarget) return
    this.clearTimers()
    this.statusTarget.classList.remove("is-fading")
    this.statusTarget.classList.add("is-retry")
    this.statusTarget.textContent = this.notSavedValue || "Not saved. Tap to try again."
    this.statusTarget.hidden = false
    this.element.hidden = false
  }

  hideStatus() {
    if (this.hasStatusTarget) {
      this.statusTarget.hidden = true
      this.statusTarget.classList.remove("is-fading", "is-retry")
    }
    this.element.hidden = true
  }

  clearTimers() {
    if (this._fadeTimer) window.clearTimeout(this._fadeTimer)
    if (this._hideTimer) window.clearTimeout(this._hideTimer)
    this._fadeTimer = null
    this._hideTimer = null
  }

  reducedMotion() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}
