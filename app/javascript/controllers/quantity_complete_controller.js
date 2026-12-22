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

// Intercepts checkbox complete for quantified battles, asks for an amount, then submits.
export default class extends Controller {
  static targets = ["form", "dialog", "amount"]

  connect() {
    this.readyToSubmit = false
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

    this.dialogTarget.showModal()
    if (this.hasAmountTarget) {
      this.amountTarget.value = ""
      this.amountTarget.focus()
    }
  }

  confirm(event) {
    event.preventDefault()
    if (!this.hasAmountTarget || !this.hasFormTarget) return

    const raw = this.amountTarget.value.trim()
    const amount = Number(raw)
    if (!raw || !Number.isFinite(amount) || amount <= 0) {
      this.amountTarget.reportValidity()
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