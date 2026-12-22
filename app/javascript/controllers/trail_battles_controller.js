import { Controller } from "@hotwired/stimulus"
import { TITLE_MAX, attachTitleLimit } from "lib/title_limit"
import {
  clearWinSaveNotice,
  lockWinSubmit,
  rollbackTrailWinRow,
  showWinSaveNotice,
  turboSubmitOk,
  turboSubmitNetworkFailed
} from "lib/battle_win_feedback"
import { hasNoInternet, noInternetWinNote } from "lib/no_internet"
import { RESTORE_EVENT } from "controllers/trail_camp_finish_controller"
// Daily toggle + title parsing + camp rename + session win toasts inside trail battle sheet.
export default class extends Controller {
  static targets = [
    "titleField", "repeatField", "dailyToggle", "quantityField", "quantityToggle",
    "unitField", "unitMirrorField", "unitWrap", "renameDialog", "renameField",
    "descriptionDialog", "descriptionField", "sessionToast", "addRow",
    "pickDaysDialog", "weekdaysRow", "pickDaysError",
    "composer", "composerTrigger", "composerForm", "composerAddBtn", "dailyHint",
    "winToast", "idleFinishForm", "idleFinishButton", "idleFinishNotice"
  ]

  static values = {
    sessionWins: { type: Number, default: 0 },
    keepDaily: { type: Boolean, default: false },
    createUrl: String,
    lifeAreaId: Number,
    lifeJourneyId: Number,
    parentId: Number,
    atMaxTemplate: { type: String, default: "%{count} of %{max} letters used" },
    needDays: String,
    openComposerOnConnect: { type: Boolean, default: false },
    winNotSaved: { type: String, default: "" }
  }

  connect() {
    this._pickDays = new Set()
    this._pickDaysUrl = null
    this.styleDailyRow()
    this.syncDailyHint()
    if (this.hasQuantityToggleTarget && this.quantityToggleTarget.checked) {
      this.syncQuantityFields()
    }
    this.styleQuantityRow()
    if (this.openComposerOnConnectValue) {
      this.openComposerOnConnectValue = false
      delete this.element.dataset.trailBattlesOpenComposerOnConnectValue
      this.openComposer()
    }
  }

  parseDraft(event) {
    if (!this.hasTitleFieldTarget) return

    if (this.hasRepeatFieldTarget) {
      const raw = this.titleFieldTarget.value || ""
      const match = raw.trim().match(/^(.*?)\s*(?:,?\s*)(daily|every day)$/i)
      if (match) {
        this.titleFieldTarget.value = match[1].trim()
        this.repeatFieldTarget.value = "daily"
        if (this.hasDailyToggleTarget) this.dailyToggleTarget.checked = true
      } else if (this.hasDailyToggleTarget && this.dailyToggleTarget.checked) {
        this.repeatFieldTarget.value = "daily"
      } else {
        this.repeatFieldTarget.value = "none"
      }
    }

    this.syncQuantityFields()
    this.syncDailyHint()

    if (!this.titleFieldTarget.value.trim()) {
      event.preventDefault()
      this.titleFieldTarget.focus()
    }
  }

  toggleDaily() {
    if (!this.hasRepeatFieldTarget || !this.hasDailyToggleTarget) return
    this.repeatFieldTarget.value = this.dailyToggleTarget.checked ? "daily" : "none"
    this.styleDailyRow()
    this.syncDailyHint()
  }

  syncDailyHint() {
    if (!this.hasDailyHintTarget || !this.hasDailyToggleTarget) return

    const hint = this.dailyHintTarget
    const on = this.dailyToggleTarget.checked
    const text = on ? hint.dataset.onText : hint.dataset.offText
    if (text) hint.textContent = text
  }

  toggleQuantity() {
    this.syncQuantityFields()
    this.styleQuantityRow()
  }

  fillStarterExample(event) {
    const example = event.params.example
    if (!this.hasTitleFieldTarget || !example) return
    this.titleFieldTarget.value = example
    this.titleFieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.titleFieldTarget.focus()
  }

  syncQuantityFields() {
    const on = this.hasQuantityToggleTarget && this.quantityToggleTarget.checked
    if (this.hasQuantityFieldTarget) this.quantityFieldTarget.value = on ? "1" : "0"
    if (this.hasUnitFieldTarget) {
      if (on) {
        const mirror = this.hasUnitMirrorFieldTarget ? this.unitMirrorFieldTarget.value.trim() : ""
        this.unitFieldTarget.value = mirror || "pages"
      } else {
        this.unitFieldTarget.value = "times"
      }
    }
    if (this.hasUnitMirrorFieldTarget && on && !this.unitMirrorFieldTarget.value.trim()) {
      this.unitMirrorFieldTarget.value = "pages"
    }
    if (this.hasUnitWrapTarget) this.unitWrapTarget.hidden = !on
  }

  syncUnitMirror() {
    if (!this.hasUnitFieldTarget || !this.hasUnitMirrorFieldTarget) return

    this.unitFieldTarget.value = this.unitMirrorFieldTarget.value.trim() || "pages"
  }

  styleDailyRow() {
    if (!this.hasAddRowTarget || !this.hasDailyToggleTarget) return
    this.addRowTarget.classList.toggle("is-daily-on", this.dailyToggleTarget.checked)
  }

  styleQuantityRow() {
    if (!this.hasAddRowTarget) return
    const on = this.hasQuantityToggleTarget && this.quantityToggleTarget.checked
    this.addRowTarget.classList.toggle("is-qty-on", on)
  }

  editCamp(event) {
    event?.preventDefault()
    event?.stopPropagation()
    if (!this.hasRenameDialogTarget) return
    if (this.hasRenameFieldTarget) {
      this.renameFieldTarget.value = this.element.dataset.projectTitle || ""
    }
    this.renameDialogTarget.showModal?.() || (this.renameDialogTarget.open = true)
  }

  closeRename(event) {
    event?.preventDefault()
    this.renameDialogTarget?.close?.()
  }

  editCampDescription(event) {
    event?.preventDefault()
    event?.stopPropagation()
    if (!this.hasDescriptionDialogTarget) return
    if (this.hasDescriptionFieldTarget) {
      this.descriptionFieldTarget.value = this.element.dataset.projectDescription || ""
    }
    this.descriptionDialogTarget.showModal?.() || (this.descriptionDialogTarget.open = true)
  }

  closeDescription(event) {
    event?.preventDefault()
    this.descriptionDialogTarget?.close?.()
  }

  openPickDays(event) {
    event?.preventDefault()
    event?.stopPropagation()
    if (!this.hasPickDaysDialogTarget) return

    const button = event.currentTarget
    this._pickDaysUrl = button.dataset.updateUrl
    this._pickDays = new Set()
    const preset = (button.dataset.weekdays || "").split(",").filter((day) => day !== "")
    preset.forEach((day) => this._pickDays.add(day))

    this.weekdaysRowTarget.querySelectorAll(".lp-first-camp-setup__weekday").forEach((el) => {
      const on = this._pickDays.has(el.dataset.day)
      el.classList.toggle("is-on", on)
    })

    this.clearPickDaysError()
    event.currentTarget.closest("details")?.removeAttribute("open")
    this.pickDaysDialogTarget.showModal?.() || (this.pickDaysDialogTarget.open = true)
  }

  closePickDays(event) {
    event?.preventDefault()
    this.pickDaysDialogTarget?.close?.()
  }

  togglePickDay(event) {
    event?.preventDefault()
    event?.stopPropagation()
    const button = event.currentTarget
    const day = button.dataset.day
    if (this._pickDays.has(day)) {
      this._pickDays.delete(day)
      button.classList.remove("is-on")
    } else {
      this._pickDays.add(day)
      button.classList.add("is-on")
    }
  }

  async savePickDays(event) {
    event.preventDefault()
    const url = this._pickDaysUrl
    if (!url) return

    if (this._pickDays.size === 0) {
      this.showPickDaysError(this.needDaysValue || "Pick at least one day.")
      return
    }

    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new URLSearchParams()
    body.set("repeat", "weekly")
    body.set("authenticity_token", token || "")
    this._pickDays.forEach((day) => body.append("repeat_weekdays[]", day))

    const response = await fetch(url, {
      method: "PATCH",
      headers: {
        Accept: "text/vnd.turbo-stream.html, text/html",
        "X-CSRF-Token": token || ""
      },
      body,
      credentials: "same-origin"
    })

    this.closePickDays()
    if (response.redirected) {
      window.location.href = response.url
      return
    }
    if (response.ok) {
      const html = await response.text()
      if (html.includes("turbo-stream")) {
        window.Turbo?.renderStreamMessage?.(html)
        return
      }
    }
    window.location.reload()
  }

  showPickDaysError(message) {
    if (!this.hasPickDaysErrorTarget) return
    this.pickDaysErrorTarget.textContent = message
    this.pickDaysErrorTarget.hidden = false
    this.pickDaysErrorTarget.removeAttribute("hidden")
  }

  clearPickDaysError() {
    if (!this.hasPickDaysErrorTarget) return
    this.pickDaysErrorTarget.textContent = ""
    this.pickDaysErrorTarget.hidden = true
    this.pickDaysErrorTarget.setAttribute("hidden", "")
  }

  async saveCamp(event) {
    event.preventDefault()
    const url = this.element.dataset.updateUrl
    const title = this.hasRenameFieldTarget ? this.renameFieldTarget.value.trim() : ""
    if (!url || !title) return

    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new URLSearchParams()
    body.set("title", title)
    body.set("authenticity_token", token || "")

    const response = await fetch(url, {
      method: "PATCH",
      headers: {
        Accept: "text/vnd.turbo-stream.html, text/html",
        "X-CSRF-Token": token || ""
      },
      body,
      credentials: "same-origin"
    })

    this.closeRename()
    if (response.redirected) {
      window.location.href = response.url
      return
    }
    window.location.reload()
  }

  async saveCampDescription(event) {
    event.preventDefault()
    const url = this.element.dataset.updateUrl
    if (!url) return

    const description = this.hasDescriptionFieldTarget ? this.descriptionFieldTarget.value.trim() : ""
    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new URLSearchParams()
    body.set("description", description)
    body.set("authenticity_token", token || "")

    const response = await fetch(url, {
      method: "PATCH",
      headers: {
        Accept: "text/vnd.turbo-stream.html, text/html",
        "X-CSRF-Token": token || ""
      },
      body,
      credentials: "same-origin"
    })

    this.closeDescription()
    if (response.redirected) {
      window.location.href = response.url
      return
    }
    window.location.reload()
  }

  stashCampDelete() {
    // Session stash is written server-side in destroy; toast handled by turbo stream.
  }

  battleWon(event) {
    const { success } = event.detail || {}
    if (!success) return

    this.sessionWinsValue += 1
    this.showSessionToast(this.sessionWinsValue)
  }

  optimisticTick(event) {
    const form = event.currentTarget
    if (!form?.classList?.contains("lp-trail-battles__tick-form")) return

    const row = form.closest?.(".lp-trail-battles__row")
    if (!row) return

    if (hasNoInternet()) {
      event.preventDefault()
      const note = noInternetWinNote()
      if (note) showWinSaveNotice(row, note)
      return
    }

    if (row.dataset.winInFlight === "1") {
      event.preventDefault()
      return
    }

    clearWinSaveNotice(row)
    lockWinSubmit(row, true)
    row.classList.add("is-ticking")
    row.querySelector(".lp-trail-battles__box")?.classList.add("is-won")
  }

  prepareWin(event) {
    const form = event.currentTarget
    if (!form?.classList?.contains("lp-trail-battles__tick-form")) return

    const row = form.closest(".lp-trail-battles__row.is-open")
    if (!row) return

    if (hasNoInternet()) {
      event.preventDefault()
      const note = noInternetWinNote()
      if (note) showWinSaveNotice(row, note)
      return
    }

    if (row.dataset.winInFlight === "1") {
      event.preventDefault()
      return
    }

    clearWinSaveNotice(row)
    lockWinSubmit(row, true)
    row.querySelector(".lp-trail-battles__box")?.classList.add("is-won")
  }

  winSubmitted(event) {
    const form = event.target.closest?.(".lp-trail-battles__tick-form") || event.target
    if (!form?.classList?.contains("lp-trail-battles__tick-form")) return

    const row = form.closest(".lp-trail-battles__row")
    lockWinSubmit(row, false)

    if (!turboSubmitOk(event)) {
      rollbackTrailWinRow(row)
      const message = turboSubmitNetworkFailed(event) ? noInternetWinNote() : this.winNotSavedValue
      if (message && row) showWinSaveNotice(row, message)
      return
    }

    this.scheduleWinToastDismiss()
    this.scheduleCampOverlayResync()
  }

  scheduleCampOverlayResync() {
    if (this._pendingOverlayResync) return
    this._pendingOverlayResync = true

    let finished = false
    const finish = () => {
      if (finished) return
      finished = true
      this._pendingOverlayResync = false
      if (!this.shouldResyncCampOverlays()) return
      this.resyncCampOverlaysAfterWin()
    }

    requestAnimationFrame(() => requestAnimationFrame(finish))
  }

  shouldResyncCampOverlays() {
    const campSheet = this.campSheetController()
    if (!campSheet?.hasSheetTarget) return false

    const sheet = campSheet.sheetTarget
    if (sheet.hidden || !sheet.classList.contains("is-open")) return false

    return String(campSheet._openCampId) === String(this.projectId())
  }

  resyncCampOverlaysAfterWin() {
    const projectId = this.projectId()
    const campSheet = this.campSheetController()
    if (!projectId || !campSheet) return

    this.syncWonTodayState(true)
    campSheet.showCampOverlays(projectId)
  }

  campSheetController() {
    const root = this.element.closest("[data-controller~='trail-camp-sheet']")
    if (!root) return null

    return this.application.getControllerForElementAndIdentifier(root, "trail-camp-sheet")
  }

  syncWonTodayState(on) {
    const doneSlot = this.doneSlotElement()
    const panel = this.sheetPanelElement()
    doneSlot?.classList.toggle("has-won-today", on)
    panel?.classList.toggle("has-won-today", on)
    if (on) {
      doneSlot?.removeAttribute("hidden")
      doneSlot?.setAttribute("aria-hidden", "false")
      this.winToastSlotElement()?.removeAttribute("hidden")
    }
  }

  projectId() {
    return this.element.dataset.projectId
  }

  sheetPanelElement() {
    return this.element.closest(".lp-trail-sheet__panel")
  }

  doneSlotElement() {
    const id = this.projectId()
    return id ? document.getElementById(`trail-battles-done-slot-${id}`) : null
  }

  winToastSlotElement() {
    const id = this.projectId()
    return id ? document.getElementById(`trail-camp-win-toast-slot-${id}`) : null
  }

  wonStripElement() {
    const id = this.projectId()
    return id ? document.getElementById(`trail-battles-won-strip-${id}`) : null
  }

  wonPanelElement() {
    const id = this.projectId()
    return id ? document.getElementById(`trail-battles-won-panel-${id}`) : null
  }

  scheduleWinToastDismiss() {
    window.clearTimeout(this._winToastTimer)
    this._winToastTimer = window.setTimeout(() => this.clearWinToast(), 5000)
  }

  clearWinToast() {
    window.clearTimeout(this._winToastTimer)
    const slot = this.winToastSlotElement()
    if (slot) slot.innerHTML = ""
  }

  dismissWinToast() {
    this.clearWinToast()
  }

  battleReopened(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-battles__reopen-form")) return
    if (!event.detail?.success) return

    this.closeWonPanel()
  }

  openComposer() {
    if (!this.hasComposerTarget) {
      if (!this.hasTitleFieldTarget) return

      requestAnimationFrame(() => {
        this.titleFieldTarget.focus()
      })
      return
    }
    this.composerTarget.classList.add("is-open")
    if (this.hasComposerTriggerTarget) this.composerTriggerTarget.hidden = true
    if (this.hasComposerFormTarget) {
      this.composerFormTarget.hidden = false
      this.composerFormTarget.removeAttribute("hidden")
    }
    this.syncComposer()
    requestAnimationFrame(() => {
      this.titleFieldTarget?.focus()
      this.growComposer()
    })
  }

  closeComposer() {
    if (!this.hasComposerTarget) return
    this.composerTarget.classList.remove("is-open")
    if (this.hasComposerTriggerTarget) this.composerTriggerTarget.hidden = false
    if (this.hasComposerFormTarget) {
      this.composerFormTarget.hidden = true
      this.composerFormTarget.setAttribute("hidden", "")
    }
    if (this.hasTitleFieldTarget) {
      this.titleFieldTarget.value = ""
      this.syncComposer()
      this.growComposer()
    }
    if (this.hasDailyToggleTarget) {
      this.dailyToggleTarget.checked = false
      this.toggleDaily()
    }
    document.dispatchEvent(
      new CustomEvent(RESTORE_EVENT, { detail: { projectId: this.projectId() } })
    )
  }

  syncComposer() {
    if (!this.hasComposerAddBtnTarget || !this.hasTitleFieldTarget) return
    this.composerAddBtnTarget.disabled = !this.titleFieldTarget.value.trim()
  }

  growComposer() {
    if (!this.hasTitleFieldTarget) return
    const field = this.titleFieldTarget
    field.style.height = "auto"
    field.style.height = `${field.scrollHeight}px`
  }

  composerKeydown(event) {
    if (event.key !== "Enter" || event.shiftKey) return
    event.preventDefault()
    if (!this.composerAddBtnTarget?.disabled) {
      event.target.closest("form")?.requestSubmit()
    }
  }

  composerBlur() {
    window.setTimeout(() => {
      if (!this.hasTitleFieldTarget) return
      if (document.activeElement === this.composerAddBtnTarget) return
      if (!this.titleFieldTarget.value.trim()) this.closeComposer()
    }, 0)
  }

  toggleWonPanel() {
    const wonPanel = this.wonPanelElement()
    if (!wonPanel) return
    if (wonPanel.classList.contains("is-open")) {
      this.closeWonPanel()
    } else {
      this.openWonPanel()
    }
  }

  openWonPanel() {
    const wonPanel = this.wonPanelElement()
    const panel = this.sheetPanelElement()
    const wonStrip = this.wonStripElement()
    if (!wonPanel) return
    wonPanel.classList.add("is-open")
    wonPanel.setAttribute("aria-hidden", "false")
    panel?.classList.add("is-won-panel-open")
    wonStrip?.setAttribute("aria-expanded", "true")
  }

  closeWonPanel() {
    const wonPanel = this.wonPanelElement()
    const panel = this.sheetPanelElement()
    const wonStrip = this.wonStripElement()
    if (!wonPanel) return
    wonPanel.classList.remove("is-open")
    wonPanel.setAttribute("aria-hidden", "true")
    panel?.classList.remove("is-won-panel-open")
    wonStrip?.setAttribute("aria-expanded", "false")
  }

  beginAddSubmit(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-battles__add")) return

    if (this._submitting) {
      event.preventDefault()
      return
    }
    this._submitting = true

    window.setTimeout(() => {
      form.querySelectorAll(".lp-trail-battles__submit, .lp-trail-battles__composer-add").forEach((el) => {
        if (el.disabled) return
        el.disabled = true
        el.classList.add("is-pending")
        el.setAttribute("aria-busy", "true")
      })
    }, 0)
  }

  endAddSubmit(form) {
    this._submitting = false
    const root = form || this.element.querySelector(".lp-trail-battles__add")
    if (!root) return

    root.querySelectorAll(".lp-trail-battles__submit, .lp-trail-battles__composer-add").forEach((el) => {
      el.disabled = false
      el.classList.remove("is-pending")
      el.removeAttribute("aria-busy")
    })
  }

  battleAdded(event) {
    this.endAddSubmit(event.target)

    const { success } = event.detail || {}
    if (!success) return

    if (this.hasTitleFieldTarget) {
      this.titleFieldTarget.value = ""
      this.syncComposer()
      this.growComposer()
      this.titleFieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
      if (this.keepDailyValue) {
        this.closeComposer()
      } else {
        this.titleFieldTarget.focus()
      }
    }
    if (this.hasDailyToggleTarget) {
      this.dailyToggleTarget.checked = this.keepDailyValue
      this.toggleDaily()
    }
    if (this.hasQuantityToggleTarget) {
      this.quantityToggleTarget.checked = false
      this.toggleQuantity()
    }
  }

  stashBattleDelete() {
    // Session stash is written server-side in destroy; undo toast handled by turbo stream.
  }

  showSessionToast(count) {
    if (!this.hasSessionToastTarget || count <= 0) return

    const template =
      this.sessionToastTarget.dataset.template ||
      this.element.dataset.sessionWinTemplate ||
      "%{count} won this session"
    this.sessionToastTarget.textContent = template.replace("%{count}", String(count))
    this.sessionToastTarget.hidden = false

    window.clearTimeout(this._sessionToastTimer)
    this._sessionToastTimer = window.setTimeout(() => {
      if (this.hasSessionToastTarget) this.sessionToastTarget.hidden = true
    }, 3200)
  }

  disconnect() {
    if (this._sessionToastTimer) window.clearTimeout(this._sessionToastTimer)
    if (this._winToastTimer) window.clearTimeout(this._winToastTimer)
  }

  inlineTitleInput(current) {
    const input = document.createElement("input")
    input.type = "text"
    input.className = "lp-trail-battles__input lp-trail-battles__inline"
    input.maxLength = TITLE_MAX
    input.value = current
    const limit = attachTitleLimit(input, { template: this.atMaxTemplateValue })
    return { input, limit }
  }

  editSuggestion(event) {
    event.preventDefault()
    event.stopPropagation()
    const row = event.currentTarget.closest(".lp-trail-battles__row.is-suggestion")
    if (!row || row.querySelector("input.lp-trail-battles__inline")) return

    const nameBtn = row.querySelector(".lp-trail-battles__name-btn")
    const current = (nameBtn?.textContent || row.dataset.suggestionTitle || "").trim()
    if (!nameBtn) return

    nameBtn.hidden = true
    const { input, limit } = this.inlineTitleInput(current)
    nameBtn.insertAdjacentElement("afterend", input)
    input.focus()
    input.select()

    const commit = async () => {
      const title = input.value.trim()
      limit.detach()
      input.remove()
      nameBtn.hidden = false
      if (!title || title === current) return

      nameBtn.textContent = title
      row.dataset.suggestionTitle = title
      const titleField = row.querySelector('input[name="title"]')
      if (titleField) titleField.value = title

      const token = document.querySelector("meta[name='csrf-token']")?.content
      const body = new URLSearchParams()
      body.set("life_area_id", String(this.lifeAreaIdValue || ""))
      body.set("life_journey_id", String(this.lifeJourneyIdValue || ""))
      body.set("parent_id", String(this.parentIdValue || ""))
      body.set("horizon", "day")
      body.set("scheduled_on", new Date().toISOString().slice(0, 10))
      body.set("repeat", "none")
      body.set("title", title)
      body.set("authenticity_token", token || "")

      const response = await fetch(this.createUrlValue || "/strategy_goals", {
        method: "POST",
        headers: {
          Accept: "text/vnd.turbo-stream.html, text/html",
          "X-CSRF-Token": token || ""
        },
        body,
        credentials: "same-origin"
      })

      const html = await response.text()
      const contentType = response.headers.get("content-type") || ""
      if (response.ok && contentType.includes("turbo-stream") && window.Turbo?.renderStreamMessage) {
        window.Turbo.renderStreamMessage(html)
      }
    }

    input.addEventListener("blur", commit, { once: true })
    input.addEventListener("keydown", (keyEvent) => {
      if (keyEvent.key === "Enter") {
        keyEvent.preventDefault()
        input.blur()
      }
      if (keyEvent.key === "Escape") {
        keyEvent.preventDefault()
        input.value = current
        input.blur()
      }
    })
  }

  idleFinishClick(event) {
    if (this.element.dataset.idleFinishInFlight === "1") {
      event.preventDefault()
      event.stopPropagation()
    }
  }

  beginIdleFinish(event) {
    if (this.element.dataset.idleFinishInFlight === "1") {
      event.preventDefault()
      return
    }

    this.clearIdleFinishNotice()
    this.element.dataset.idleFinishInFlight = "1"
    if (this.hasIdleFinishButtonTarget) this.idleFinishButtonTarget.disabled = true
    lockWinSubmit(this.element, true)
  }

  idleFinishEnded(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-camp-idle__finish-form")) return

    lockWinSubmit(this.element, false)
    delete this.element.dataset.idleFinishInFlight
    if (this.hasIdleFinishButtonTarget) this.idleFinishButtonTarget.disabled = false

    if (!turboSubmitOk(event)) {
      const message = this.winNotSavedValue
      if (message) this.showIdleFinishNotice(message)
    }
  }

  retryIdleFinish(event) {
    event.preventDefault()
    if (!this.hasIdleFinishNoticeTarget || this.idleFinishNoticeTarget.hidden) return
    if (!this.hasIdleFinishFormTarget) return
    this.clearIdleFinishNotice()
    this.idleFinishFormTarget.requestSubmit()
  }

  showIdleFinishNotice(message) {
    if (!this.hasIdleFinishNoticeTarget) return
    this.idleFinishNoticeTarget.textContent = message
    this.idleFinishNoticeTarget.hidden = false
    this.idleFinishNoticeTarget.removeAttribute("hidden")
  }

  clearIdleFinishNotice() {
    if (!this.hasIdleFinishNoticeTarget) return
    this.idleFinishNoticeTarget.textContent = ""
    this.idleFinishNoticeTarget.hidden = true
    this.idleFinishNoticeTarget.setAttribute("hidden", "")
  }

}
