import { Controller } from "@hotwired/stimulus"

// Onboarding single-field steps: focus the main input on connect; optionally gate submit until text.
export default class extends Controller {
  static targets = ["input", "submit"]

  connect() {
    this.setSubmitEnabled()
    this.focusInput()
  }

  setSubmitEnabled() {
    if (!this.hasSubmitTarget || !this.hasInputTarget) return
    this.submitTarget.disabled = !this.inputTarget.value.trim()
  }

  focusInput() {
    if (!this.hasInputTarget) return

    const active = document.activeElement
    if (active && active !== this.inputTarget && this.isFormField(active)) return

    requestAnimationFrame(() => {
      const input = this.inputTarget
      input.focus({ preventScroll: true })
      const end = input.value.length
      if (typeof input.setSelectionRange === "function") {
        input.setSelectionRange(end, end)
      }
    })
  }

  isFormField(element) {
    const tag = element.tagName
    return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT"
  }
}