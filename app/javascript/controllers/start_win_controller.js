import { Controller } from "@hotwired/stimulus"

// One tap wins or leaves. Later taps do nothing until the answer is back.
// If the save fails, or the climber comes back to this page, the buttons work again.
export default class extends Controller {
  connect() {
    this.wake = this.wake.bind(this)
    this.leaving = false
    this.element.addEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.addEventListener("turbo:fetch-request-error", this.wake)
    window.addEventListener("pageshow", this.wake)
    this.wake()
  }

  disconnect() {
    this.element.removeEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.removeEventListener("turbo:fetch-request-error", this.wake)
    window.removeEventListener("pageshow", this.wake)
    this.wake()
  }

  send(event) {
    if (this.leaving) {
      event.preventDefault()
      return
    }

    this.sleep()
  }

  leave(event) {
    if (this.leaving) {
      event.preventDefault()
      return
    }

    this.sleep()
  }

  wakeAfterFailure = (event) => {
    if (!event.detail?.success) this.wake()
  }

  sleep() {
    this.leaving = true
    this.buttons.forEach((button) => {
      button.disabled = true
    })
    this.links.forEach((link) => {
      link.setAttribute("aria-disabled", "true")
      link.style.pointerEvents = "none"
    })
  }

  wake() {
    this.leaving = false
    this.buttons.forEach((button) => {
      button.disabled = false
    })
    this.links.forEach((link) => {
      link.removeAttribute("aria-disabled")
      link.style.pointerEvents = ""
    })
  }

  get buttons() {
    return this.element.querySelectorAll("button")
  }

  get links() {
    return this.element.querySelectorAll("a")
  }
}
