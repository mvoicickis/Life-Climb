import { Controller } from "@hotwired/stimulus"
import { clearWinSaveNotice, lockWinSubmit, turboSubmitOk } from "lib/battle_win_feedback"

const RESTORE_EVENT = "lp-trail-finish-card:restore"

// Stage overlay: finish camp prompt and the card of a finished camp.
export default class extends Controller {
  static targets = [
    "promptCard", "settledCard", "finishForm", "finishButton", "reopenForm", "reopenButton", "saveNotice"
  ]

  static values = {
    qualified: { type: Boolean, default: false },
    finishedSettled: { type: Boolean, default: false },
    projectId: String,
    nextCampId: String,
    winNotSaved: { type: String, default: "" }
  }

  connect() {
    this._dismissed = false
    this._boundRestore = this.onRestore.bind(this)
    document.addEventListener(RESTORE_EVENT, this._boundRestore)

    if (this.finishedSettledValue) {
      this.campSheetController()?.showCampOverlays(this.projectIdValue)
      if (this.sheetOpenForThisCamp()) {
        this.campSheetController()?.syncFinishCardPanelOpen(this.projectIdValue)
      }
    } else {
      this.revealQualifiedOverlay()
      if (this.sheetOpenForThisCamp()) {
        this.campSheetController()?.syncFinishCardPanelOpen(this.projectIdValue)
      }
    }
  }

  disconnect() {
    document.removeEventListener(RESTORE_EVENT, this._boundRestore)
  }

  onRestore(event) {
    const projectId = event.detail?.projectId
    if (!projectId || String(projectId) !== String(this.projectIdValue)) return
    this.restoreIfQualified()
  }

  finishClick(event) {
    if (this.element.dataset.finishInFlight === "1") {
      event.preventDefault()
      event.stopPropagation()
    }
  }

  openNextCampNow(event) {
    event?.preventDefault()
    event?.stopPropagation()
    if (!this.nextCampIdValue) return

    this.campSheetController()?.openCampById(this.nextCampIdValue)
  }

  reopenClick(event) {
    if (this.element.dataset.finishInFlight === "1" || this.element.dataset.reopenInFlight === "1") {
      event.preventDefault()
      event.stopPropagation()
    }
  }

  beginFinish(event) {
    if (this.element.dataset.finishInFlight === "1") {
      event.preventDefault()
      return
    }

    this.clearSaveNotice()
    this.element.dataset.finishInFlight = "1"
    if (this.hasFinishButtonTarget) this.finishButtonTarget.disabled = true
    lockWinSubmit(this.element, true)
  }

  finishEnded(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-camp-finish__form")) return

    lockWinSubmit(this.element, false)
    delete this.element.dataset.finishInFlight
    if (this.hasFinishButtonTarget) this.finishButtonTarget.disabled = false

    if (!turboSubmitOk(event)) {
      const message = this.winNotSavedValue
      if (message) this.showSaveNotice(message)
    }
  }

  addAnotherBattle(event) {
    event.preventDefault()
    this._dismissed = true
    this.element.classList.add("is-hidden")
    this.element.setAttribute("aria-hidden", "true")
    this.campSheetController()?.syncFinishCardPanelOpen(this.projectIdValue)

    const battles = document.getElementById(`trail-battles-${this.projectIdValue}`)
    const controller = this.application.getControllerForElementAndIdentifier(battles, "trail-battles")
    if (!controller) return

    controller.openComposer()
  }

  restoreIfQualified() {
    if (!this.qualifiedValue || !this._dismissed) return
    if (!this.element.querySelector('[data-trail-camp-finish-target="promptCard"]')) return

    this._dismissed = false
    this.element.classList.remove("is-hidden")
    this.clearSaveNotice()
    this.revealQualifiedOverlay()
  }

  revealQualifiedOverlay() {
    if (!this.qualifiedValue || this._dismissed) return
    if (!this.element.querySelector('[data-trail-camp-finish-target="promptCard"]')) return
    if (!this.sheetOpenForThisCamp()) return

    this.campSheetController()?.showCampOverlays(this.projectIdValue)
  }

  campSheetController() {
    const sheet = document.querySelector("[data-controller~='trail-camp-sheet']")
    if (!sheet) return null

    return this.application.getControllerForElementAndIdentifier(sheet, "trail-camp-sheet")
  }

  sheetOpenForThisCamp() {
    const campSheet = this.campSheetController()
    if (!campSheet?.hasSheetTarget) return false

    const sheet = campSheet.sheetTarget
    if (sheet.hidden || !sheet.classList.contains("is-open")) return false

    return String(campSheet._openCampId) === String(this.projectIdValue)
  }

  retryFinish(event) {
    event.preventDefault()
    if (!this.hasSaveNoticeTarget || this.saveNoticeTarget.hidden) return
    if (!this.hasFinishFormTarget) return
    this.clearSaveNotice()
    this.finishFormTarget.requestSubmit()
  }

  beginReopen(event) {
    if (this.element.dataset.finishInFlight === "1") {
      event.preventDefault()
      return
    }
    if (this.element.dataset.reopenInFlight === "1") {
      event.preventDefault()
      return
    }

    this.clearSaveNotice()
    this.element.dataset.reopenInFlight = "1"
    if (this.hasReopenButtonTarget) this.reopenButtonTarget.disabled = true
    lockWinSubmit(this.element, true)
  }

  reopenEnded(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-camp-finish__reopen-form")) return

    lockWinSubmit(this.element, false)
    delete this.element.dataset.reopenInFlight
    if (this.hasReopenButtonTarget) this.reopenButtonTarget.disabled = false

    if (!turboSubmitOk(event)) {
      const message = this.winNotSavedValue
      if (message) this.showSaveNotice(message)
    }
  }

  retryReopen(event) {
    event.preventDefault()
    if (!this.hasSaveNoticeTarget || this.saveNoticeTarget.hidden) return
    if (!this.hasReopenFormTarget) return
    this.clearSaveNotice()
    this.reopenFormTarget.requestSubmit()
  }

  showSaveNotice(message) {
    if (!this.hasSaveNoticeTarget) return
    this.saveNoticeTarget.textContent = message
    this.saveNoticeTarget.hidden = false
    this.saveNoticeTarget.removeAttribute("hidden")
    this.element.classList.add("has-win-save-notice")
  }

  clearSaveNotice() {
    if (this.hasSaveNoticeTarget) {
      this.saveNoticeTarget.textContent = ""
      this.saveNoticeTarget.hidden = true
      this.saveNoticeTarget.setAttribute("hidden", "")
    }
    this.element.classList.remove("has-win-save-notice")
    clearWinSaveNotice(this.element)
  }
}

export { RESTORE_EVENT }
