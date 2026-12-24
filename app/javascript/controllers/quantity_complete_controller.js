import { Controller } from "@hotwired/stimulus"
import { dismissDialogAnimated } from "lib/lp_today_sheet_dismiss"
import {
  lockWinSubmit,
  rollbackTodayWinRow,
  showWinSaveNotice,
  winSubmitHostFromForm
} from "lib/battle_win_feedback"
import { enqueueTodayWin, snapshotTodayWinForm } from "lib/today_win_queue"
import { hasNoInternet, noInternetWinNote } from "lib/no_internet"
import { fitNumber, readNumber, stayAboveKeyboard } from "lib/ask_number"

// Intercepts checkbox complete for quantified battles, asks for an amount, then submits.
export default class extends Controller {
  static targets = ["form", "dialog", "amount", "error"]

  connect() {
    this.readyToSubmit = false
  }

  disconnect() {
    this.closed()
  }

  intercept(event) {
    if (hasNoInternet()) {
      event.preventDefault()
      event.stopPropagation()
      const rowHost = winSubmitHostFromForm(this.formTarget || this.element)
      const note = noInternetWinNote()
      if (note && rowHost) showWinSaveNotice(rowHost, note)
      return
    }

    if (this.readyToSubmit) {
      if (this.formTarget?.closest(".lp-today-v2-row")) {
        event.preventDefault()
        this.queueTodayWin()
      }
      return
    }

    event.preventDefault()
    event.stopPropagation()

    if (!this.hasDialogTarget) return

    this.showError(false)
    this.dialogTarget.showModal()
    this._stopFollowing = stayAboveKeyboard(this.dialogTarget)
    if (this.hasAmountTarget) {
      this.amountTarget.value = ""
      this.fit()
      this.amountTarget.focus()
    }
  }

  confirm(event) {
    event.preventDefault()
    if (!this.hasAmountTarget || !this.hasFormTarget) return

    const amount = readNumber(this.amountTarget.value)
    if (!amount) {
      this.showError(true)
      this.amountTarget.focus()
      return
    }

    let input = this.formTarget.querySelector("input[name='amount']")
    if (!input) {
      input = document.createElement("input")
      input.type = "hidden"
      input.name = "amount"
      this.formTarget.appendChild(input)
    }
    input.value = String(amount)

    const submitAfterClose = () => {
      this.readyToSubmit = true
      if (typeof this.formTarget.requestSubmit === "function") {
        this.formTarget.requestSubmit()
      } else {
        this.formTarget.submit()
      }
    }

    if (this.hasDialogTarget && this.dialogTarget.open) {
      dismissDialogAnimated(this.dialogTarget, { onAfterClose: submitAfterClose })
    } else {
      submitAfterClose()
    }
  }

  typed() {
    this.showError(false)
    this.fit()
  }

  // Only the big number grows. Older windows on Today have a normal field.
  fit() {
    if (this.amountTarget.classList.contains("lp-ask-number__amount")) fitNumber(this.amountTarget)
  }

  showError(on) {
    if (this.hasErrorTarget) this.errorTarget.hidden = !on
    else if (on) this.amountTarget.reportValidity()
  }

  closed() {
    this._stopFollowing?.()
    this._stopFollowing = null
  }

  close(event) {
    event?.preventDefault?.()
    if (!this.hasDialogTarget || !this.dialogTarget.open) return
    dismissDialogAnimated(this.dialogTarget)
  }

  backdropClose(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  queueTodayWin() {
    const form = this.formTarget
    const rowHost = winSubmitHostFromForm(form)
    const snapshot = snapshotTodayWinForm(form)
    const message = form.dataset.todayWinNotSaved || ""
    lockWinSubmit(rowHost, true)
    enqueueTodayWin({
      ...snapshot,
      onSuccess: () => lockWinSubmit(rowHost, false),
      onFailure: (info) => {
        lockWinSubmit(rowHost, false)
        rollbackTodayWinRow(rowHost)
        const notice = info?.networkFailed ? noInternetWinNote() : message
        if (notice && rowHost) showWinSaveNotice(rowHost, notice)
      },
      onAbort: () => lockWinSubmit(rowHost, false)
    })
  }
}