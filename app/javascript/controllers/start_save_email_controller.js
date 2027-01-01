import { Controller } from "@hotwired/stimulus"

// One tap saves the climb. Later taps wait. After an error or Back, the button works again.
export default class extends Controller {
  static targets = [ "submit" ]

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

  wakeAfterFailure = (event) => {
    if (!event.detail?.success) this.wake()
  }

  sleep() {
    this.leaving = true
    this.submitTarget.disabled = true
  }

  wake() {
    this.leaving = false
    this.submitTarget.disabled = false
  }
}
