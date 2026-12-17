import { Controller } from "@hotwired/stimulus"

// Dev preview only: show a green ring, then open the name screen.
export default class extends Controller {
  pick(event) {
    event.preventDefault()
    if (this.leaving) return

    this.leaving = true
    event.currentTarget.classList.add("is-picked")
    const href = event.currentTarget.href
    window.setTimeout(() => {
      window.location.assign(href)
    }, 420)
  }
}
