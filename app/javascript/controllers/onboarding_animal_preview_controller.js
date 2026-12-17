import { Controller } from "@hotwired/stimulus"

// Flash a green ring, then save the tapped animal.
export default class extends Controller {
  pick(event) {
    event.preventDefault()
    if (this.leaving) return

    const button = event.currentTarget
    const form = button.closest("form")
    if (!form) return

    this.leaving = true
    button.classList.add("is-picked")
    window.setTimeout(() => {
      form.requestSubmit()
    }, 420)
  }
}
