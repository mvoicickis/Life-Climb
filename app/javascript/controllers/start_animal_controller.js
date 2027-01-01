import { Controller } from "@hotwired/stimulus"

// One tap picks an animal. Later taps do nothing until the answer is back.
// If the internet drops, or the climber comes back to this page, the cards work again.
export default class extends Controller {
  static values = { cutUrls: Array }

  connect() {
    this.wake = this.wake.bind(this)
    this.element.addEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.addEventListener("turbo:fetch-request-error", this.wake)
    window.addEventListener("pageshow", this.wake)
    this.wake()
    this.quietCuts()
  }

  disconnect() {
    this.element.removeEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.removeEventListener("turbo:fetch-request-error", this.wake)
    window.removeEventListener("pageshow", this.wake)
    this.wake()
  }

  pick(event) {
    if (this.leaving) {
      event.preventDefault()
      return
    }

    this.leaving = true
    const chosen = event.currentTarget
    this.cards.forEach((card) => {
      if (card !== chosen) card.disabled = true
    })
  }

  wakeAfterFailure = (event) => {
    if (!event.detail?.success) this.wake()
  }

  wake() {
    this.leaving = false
    this.cards.forEach((card) => {
      card.disabled = false
    })
  }

  get cards() {
    return this.element.querySelectorAll("button[name=avatar_key]")
  }

  quietCuts() {
    if (!this.hasCutUrlsValue) return

    const load = () => {
      this.cutUrlsValue.forEach((url) => {
        const image = new Image()
        image.src = url
      })
    }

    if (document.readyState === "complete") load()
    else window.addEventListener("load", load, { once: true })
  }
}
