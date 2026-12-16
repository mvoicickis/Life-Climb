import { Controller } from "@hotwired/stimulus"

const UNDO_MS = 4000
const SLIDE_MS = 480

// Reveals the camp-done card after the battle undo window, and only once the finale is gone.
export default class extends Controller {
  connect() {
    this.revealTimer = window.setTimeout(() => this.revealWhenQuiet(), UNDO_MS + SLIDE_MS)
  }

  disconnect() {
    window.clearTimeout(this.revealTimer)
    this.observer?.disconnect()
  }

  revealWhenQuiet() {
    if (!this.element.isConnected) return
    if (this.finaleShowing()) {
      this.watchFinale()
      return
    }
    this.show()
  }

  finaleShowing() {
    const finale = document.getElementById("today-finale-host")
    return Boolean(finale && finale.childElementCount > 0)
  }

  watchFinale() {
    const finale = document.getElementById("today-finale-host")
    if (!finale) {
      this.show()
      return
    }
    this.observer = new MutationObserver(() => {
      if (this.finaleShowing()) return
      this.observer.disconnect()
      this.show()
    })
    this.observer.observe(finale, { childList: true })
  }

  show() {
    if (!this.element.isConnected) return
    this.element.hidden = false
    this.element.removeAttribute("hidden")
  }

  addMore(event) {
    event?.preventDefault()
    this.element.hidden = true
    this.element.setAttribute("hidden", "")
    const add = document.querySelector("#today-battlefield-add-host [data-controller~='today-add-battle']")
    if (!add) return
    const controller = this.application.getControllerForElementAndIdentifier(add, "today-add-battle")
    controller?.expand()
  }

  finish(event) {
    event?.preventDefault()
  }
}
