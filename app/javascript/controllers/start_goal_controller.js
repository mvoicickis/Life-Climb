import { Controller } from "@hotwired/stimulus"

// One tap sends the goal. Later taps do nothing until the answer is back.
// If the internet drops, or the climber comes back to this page, Next works again.
export default class extends Controller {
  static targets = [ "field", "next", "left" ]
  static values = { leftTemplate: String }

  connect() {
    this.wake = this.wake.bind(this)
    this.leaving = false
    this.element.addEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.addEventListener("turbo:fetch-request-error", this.wake)
    window.addEventListener("pageshow", this.wake)
    this.sync()
  }

  disconnect() {
    this.element.removeEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.removeEventListener("turbo:fetch-request-error", this.wake)
    window.removeEventListener("pageshow", this.wake)
    this.wake()
  }

  fill(event) {
    if (!this.hasFieldTarget) return

    this.fieldTarget.value = event.currentTarget.dataset.words || ""
    this.sync()
    this.fieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.dispatch("picked")
  }

  typed() {
    this.sync()
  }

  send(event) {
    if (this.leaving) {
      event.preventDefault()
      return
    }

    const keep = event.submitter?.dataset?.keep === "1"
    if (!keep && this.hasFieldTarget && !this.fieldTarget.value.trim()) {
      event.preventDefault()
      this.sync()
      return
    }

    this.leaving = true
    if (this.hasNextTarget) this.nextTarget.disabled = true
    this.keepButtons.forEach((button) => {
      button.disabled = true
    })
    this.showKeep()
  }

  wakeAfterFailure = (event) => {
    if (!event.detail?.success) this.wake()
  }

  wake() {
    this.leaving = false
    this.keepButtons.forEach((button) => {
      button.disabled = false
    })
    this.sync()
    this.showKeep()
  }

  sync() {
    if (!this.hasNextTarget) return

    const words = this.hasFieldTarget ? this.fieldTarget.value.trim() : ""
    this.nextTarget.disabled = this.leaving || words.length === 0
    this.element.querySelectorAll(".lp-start-goal__chip").forEach((chip) => {
      chip.classList.toggle("is-picked", chip.dataset.words === words)
    })
    this.showLeft()
    this.showKeep()
  }

  showKeep() {
    const words = this.hasFieldTarget ? this.fieldTarget.value.trim() : ""
    const hide = words.length > 0
    this.keepButtons.forEach((button) => {
      button.classList.toggle("is-away", hide)
      button.setAttribute("aria-hidden", hide ? "true" : "false")
      if (hide) {
        button.setAttribute("tabindex", "-1")
      } else {
        button.removeAttribute("tabindex")
      }
    })
  }

  showLeft() {
    if (!this.hasLeftTarget || !this.hasFieldTarget) return

    const max = this.fieldTarget.maxLength
    const left = max - this.fieldTarget.value.length
    if (left <= 10 && left >= 0 && max > 0) {
      this.leftTarget.hidden = false
      this.leftTarget.textContent = this.leftTemplateValue.replace("%{count}", String(left))
    } else {
      this.leftTarget.hidden = true
      this.leftTarget.textContent = ""
    }
  }

  get keepButtons() {
    return this.element.querySelectorAll("button[name=keep]")
  }
}
