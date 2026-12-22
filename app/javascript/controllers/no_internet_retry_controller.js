import { Controller } from "@hotwired/stimulus"
import {
  checkAndOpen,
  startInternetWatch,
  stopInternetWatch,
  visitHeld
} from "lib/internet_check"

const LOOKING_MIN_MS = 700

export default class extends Controller {
  static targets = ["button"]

  static values = {
    looking: String,
    retry: String
  }

  connect() {
    this.stopped = false
    startInternetWatch({
      onHoldEnd: () => { this.restoreButton() }
    })
  }

  disconnect() {
    this.stopped = true
    stopInternetWatch()
  }

  async tap() {
    this.buttonTarget.classList.add("is-pressed")
    this.buttonTarget.textContent = this.lookingValue
    const started = Date.now()
    const opened = await checkAndOpen()
    if (opened) return
    const wait = LOOKING_MIN_MS - (Date.now() - started)
    if (wait > 0) {
      await new Promise((resolve) => window.setTimeout(resolve, wait))
    }
    if (!this.stopped && !visitHeld()) this.restoreButton()
  }

  restoreButton() {
    if (!this.hasButtonTarget) return
    this.buttonTarget.classList.remove("is-pressed")
    this.buttonTarget.textContent = this.retryValue
  }
}
