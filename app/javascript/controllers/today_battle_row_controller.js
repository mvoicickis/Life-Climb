import { Controller } from "@hotwired/stimulus"
import { enqueueTodayWin, snapshotTodayWinForm } from "lib/today_win_queue"
import {
  clearWinSaveNotice,
  lockWinSubmit,
  showWinSaveNotice
} from "lib/battle_win_feedback"

// Today V2 — tap anywhere on a battle row to tick (submits the check form).
export default class extends Controller {
  activate(event) {
    if (this.undoLocked()) return

    const target = event.target
    if (target.closest("button, input, a, dialog, .lp-today-v2-row__title-btn, .lp-today-row__undo")) return

    const form = this.element.querySelector("form.lp-today-v2-row__check-form")
    if (!form) return

    if (typeof form.requestSubmit === "function") {
      form.requestSubmit()
    } else {
      form.submit()
    }
  }

  queueUndo(event) {
    event.preventDefault()
    const row = this.element
    if (this.undoLocked()) return
    if (row.dataset.winInFlight === "1") return

    const form = event.target
    const message = form.dataset.todayWinNotSaved || ""
    clearWinSaveNotice(row)
    lockWinSubmit(row, true)
    enqueueTodayWin({
      ...snapshotTodayWinForm(form),
      onSuccess: () => lockWinSubmit(row, false),
      onFailure: () => {
        lockWinSubmit(row, false)
        if (message) showWinSaveNotice(row, message)
      },
      onAbort: () => lockWinSubmit(row, false)
    })
  }

  undoLocked() {
    return this.element.dataset.undoLocked === "1"
  }
}
