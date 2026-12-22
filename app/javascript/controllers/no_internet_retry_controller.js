import { Controller } from "@hotwired/stimulus"

const CHECK_MS = 10000
const PING_MS = 5000
const VISIT_HOLD_MS = 30000

export default class extends Controller {
  static targets = ["button"]

  static values = {
    looking: String,
    retry: String
  }

  connect() {
    this.checking = false
    this.inflight = null
    this.stopped = false
    this.abort = null
    this.timer = null
    this.holdTimer = null
    this.holdUntil = 0
    this.onOnline = () => { this.checkAndOpen() }
    this.onVisibility = () => {
      if (document.visibilityState === "visible") this.checkAndOpen()
    }
    window.addEventListener("online", this.onOnline)
    document.addEventListener("visibilitychange", this.onVisibility)
    this.timer = window.setInterval(() => {
      if (document.visibilityState === "visible") this.checkAndOpen()
    }, CHECK_MS)
  }

  disconnect() {
    this.stopped = true
    window.removeEventListener("online", this.onOnline)
    document.removeEventListener("visibilitychange", this.onVisibility)
    if (this.timer != null) {
      window.clearInterval(this.timer)
      this.timer = null
    }
    this.clearHoldTimer()
    this.abort?.abort()
    this.abort = null
  }

  async tap() {
    this.buttonTarget.classList.add("is-pressed")
    this.buttonTarget.textContent = this.lookingValue
    const opened = await this.checkAndOpen()
    if (!opened && !this.stopped && !this.visitHeld()) this.restoreButton()
  }

  async checkAndOpen() {
    if (this.stopped || this.visitHeld()) return false
    if (this.inflight) return this.inflight

    this.checking = true
    this.inflight = this.runCheck()
    try {
      return await this.inflight
    } finally {
      this.checking = false
      this.inflight = null
    }
  }

  async runCheck() {
    const ok = await this.ping()
    if (this.stopped || !ok) return false
    this.openCurrentAddress()
    return true
  }

  async ping() {
    this.abort?.abort()
    this.abort = new AbortController()
    const timeout = window.setTimeout(() => this.abort?.abort(), PING_MS)
    try {
      const response = await fetch("/up", {
        method: "HEAD",
        cache: "no-store",
        signal: this.abort.signal
      })
      return response.ok
    } catch (_error) {
      return false
    } finally {
      window.clearTimeout(timeout)
    }
  }

  openCurrentAddress() {
    const address = window.location.pathname === "/no-internet"
      ? new URL("/dashboard", window.location.origin).href
      : window.location.href

    this.holdUntil = Date.now() + VISIT_HOLD_MS
    this.clearHoldTimer()
    this.holdTimer = window.setTimeout(() => {
      this.holdTimer = null
      this.holdUntil = 0
      if (this.stopped) return
      this.restoreButton()
      this.checkAndOpen()
    }, VISIT_HOLD_MS)

    if (window.Turbo?.visit) {
      window.Turbo.visit(address, { action: "replace" })
    } else {
      window.location.replace(address)
    }
  }

  visitHeld() {
    return this.holdUntil > Date.now()
  }

  restoreButton() {
    if (!this.hasButtonTarget) return
    this.buttonTarget.classList.remove("is-pressed")
    this.buttonTarget.textContent = this.retryValue
  }

  clearHoldTimer() {
    if (this.holdTimer == null) return
    window.clearTimeout(this.holdTimer)
    this.holdTimer = null
  }
}
