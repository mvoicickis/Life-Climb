import { Controller } from "@hotwired/stimulus"

const DEFAULT_UNDO_MS = 4000
const SLIDE_MS = 480

export default class extends Controller {
  static targets = [ "undo" ]
  static values = { undoMs: { type: Number, default: DEFAULT_UNDO_MS } }

  connect() {
    if (!this.element.classList.contains("is-pending-won")) return

    if (this.hasUndoTarget) this.undoTarget.hidden = false
    this.slideTimer = window.setTimeout(() => this.slideToWon(), this.undoMsValue)
  }

  disconnect() {
    window.clearTimeout(this.slideTimer)
    window.clearTimeout(this.fadeTimer)
  }

  undo(event) {
    event.preventDefault()
    event.stopPropagation()
    if (this.element.dataset.winInFlight === "1") return
    window.clearTimeout(this.slideTimer)
    window.clearTimeout(this.fadeTimer)
    const form = this.element.querySelector("form.lp-today-v2-row__check-form")
    if (typeof form?.requestSubmit === "function") {
      form.requestSubmit()
    } else {
      form?.submit()
    }
  }

  slideToWon() {
    const row = this.element
    const list = document.getElementById("today-battlefield-won-list")
    const shell = document.getElementById("today-battlefield-won-shell")
    if (!list || !shell) return

    if (this.wonListHasRow(list, row)) {
      row.remove()
      return
    }

    shell.hidden = false
    if (this.hasUndoTarget) this.undoTarget.hidden = true

    row.classList.add("is-sliding")
    row.style.opacity = "0"

    this.fadeTimer = window.setTimeout(() => {
      this.fadeTimer = null
      if (!row.isConnected) return
      if (this.wonListHasRow(list, row)) {
        row.remove()
        return
      }
      row.classList.remove("is-sliding", "is-pending-won")
      row.classList.add("is-won-row")
      row.style.opacity = ""
      list.prepend(row)
    }, SLIDE_MS)
  }

  wonListHasRow(list, row) {
    if (!row.id) return false
    const existing = list.querySelector(`#${CSS.escape(row.id)}`)
    return Boolean(existing && existing !== row)
  }
}
