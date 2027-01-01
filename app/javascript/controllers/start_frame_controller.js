import { Controller } from "@hotwired/stimulus"

// Keeps the white sheet in the visible screen when the keyboard opens.
// Chrome shrinks the visual viewport. The Android app resizes the window.
// Either way, a short screen hides the animal, the bubble and the ideas.
export default class extends Controller {
  connect() {
    this.restHeight = 0
    this.onViewport = () => this.syncViewport()
    window.visualViewport?.addEventListener("resize", this.onViewport)
    window.visualViewport?.addEventListener("scroll", this.onViewport)
    window.addEventListener("resize", this.onViewport)
    this.syncViewport()
  }

  disconnect() {
    window.visualViewport?.removeEventListener("resize", this.onViewport)
    window.visualViewport?.removeEventListener("scroll", this.onViewport)
    window.removeEventListener("resize", this.onViewport)
    this.element.classList.remove("is-short")
    this.element.style.removeProperty("height")
    this.element.style.removeProperty("top")
  }

  syncViewport() {
    const view = window.visualViewport
    const visible = view ? view.height : window.innerHeight
    const layout = window.innerHeight
    const typing = this.element.contains(document.activeElement) &&
      document.activeElement?.matches("input, textarea")

    if (!this.restHeight || (!typing && visible >= this.restHeight - 40)) {
      this.restHeight = Math.max(layout, visible)
    }

    const short = visible < this.restHeight - 120
    this.element.classList.toggle("is-short", short)
    this.element.style.height = `${Math.round(visible)}px`
    this.element.style.top = `${Math.round(view ? view.offsetTop : 0)}px`
  }
}
