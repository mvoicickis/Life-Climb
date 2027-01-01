import { Controller } from "@hotwired/stimulus"

// Keeps the white sheet in the visible screen when the keyboard opens.
// Chrome shrinks the visual viewport. The Android app resizes the window.
// Either way, a short screen hides the animal, the bubble and the ideas.
// The sign sits on the mountain picture, fills in while typing, and hops
// when the guest taps an idea.
export default class extends Controller {
  static targets = [ "scene", "sign", "signWords", "animal" ]
  static values = { fallback: String }

  connect() {
    this.restHeight = 0
    this.onViewport = () => this.syncViewport()
    window.visualViewport?.addEventListener("resize", this.onViewport)
    window.visualViewport?.addEventListener("scroll", this.onViewport)
    window.addEventListener("resize", this.onViewport)
    this.syncViewport()
    this.typed()
  }

  disconnect() {
    window.visualViewport?.removeEventListener("resize", this.onViewport)
    window.visualViewport?.removeEventListener("scroll", this.onViewport)
    window.removeEventListener("resize", this.onViewport)
    this.element.classList.remove("is-short")
    this.element.style.removeProperty("height")
    this.element.style.removeProperty("top")
  }

  typed() {
    this.showSign(this.liveWords())
  }

  party() {
    this.showSign(this.liveWords())
    if (this.reduceMotion()) return

    this.replay(this.signTarget, "is-hop")
    this.replay(this.animalTarget, "is-jump")
    this.flyStars()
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

  liveWords() {
    const field = this.element.querySelector("input[name='goal']")
    return field ? field.value.trim() : ""
  }

  showSign(words) {
    if (!this.hasSignWordsTarget) return

    const shown = words || this.fallbackValue.trim() || "?"
    this.signWordsTarget.textContent = shown
    if (this.hasSignTarget) this.signTarget.classList.toggle("is-long", shown.length > 20)
  }

  replay(node, name) {
    node.classList.remove(name)
    void node.offsetWidth
    node.classList.add(name)
  }

  flyStars() {
    if (!this.hasSceneTarget) return

    this.sceneTarget.querySelectorAll(".lp-start-frame__star").forEach((star) => star.remove())
    for (let i = 0; i < 9; i++) {
      const star = document.createElement("i")
      star.className = "lp-start-frame__star"
      star.setAttribute("aria-hidden", "true")
      star.style.left = "49%"
      star.style.top = "9%"
      star.style.setProperty("--x", `${Math.cos(i * 0.7) * 80}px`)
      star.style.setProperty("--y", `${Math.sin(i * 0.7) * 52}px`)
      this.sceneTarget.append(star)
      setTimeout(() => star.remove(), 850)
    }
  }

  reduceMotion() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}
