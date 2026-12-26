import { Controller } from "@hotwired/stimulus"
import { dayName, daysLeft } from "lib/aim_date"
import { startLight } from "lib/camp_light"
import { lockWinSubmit, turboSubmitOk } from "lib/battle_win_feedback"

const AUTO_NEXT_MS = 2000
const FINISH_UNDO_BAR_MS = 5000

// Bottom battle sheet for a trail camp marker.
// Android back closes the sheet (history.pushState) instead of leaving Mountain.
export default class extends Controller {
  static targets = [
    "sheet", "panel", "title", "subtitle", "body", "accent", "terraceSheet", "terraceSheetTitle", "terraceSheetBody",
    "finishUndoBar", "barUndoForm", "barUndoButton", "barSaveNotice"
  ]

  static values = {
    baseTitleFallback: String,
    baseTagline: String,
    dismissUrl: String,
    revealPending: Boolean,
    winNotSaved: { type: String, default: "" }
  }

  connect() {
    this._onKey = (event) => this.onKeydown(event)
    this._onPopState = () => this.onPopState()
    this._onViewportResize = () => {
      this.syncViewportInsets()
      this.ensureFocusedVisible()
    }
    this._onViewportScroll = () => {
      this.syncViewportInsets()
    }
    this._openCampId = null
    this._leaving = false
    this._pushedHistory = false
    this._autoNextTimer = null
    this._barHideTimer = null
    this._finishUndoBarActive = false
    this._finishUndoBarNextCampId = null
    this._finishUndoBarFinishedCampId = null
    this._barUndoInFlight = false
    window.addEventListener("popstate", this._onPopState)
    void this.maybeOpenFromQuery()
  }

  disconnect() {
    window.removeEventListener("popstate", this._onPopState)
    if (this._onTerraceKey) document.removeEventListener("keydown", this._onTerraceKey)
    this.clearFinishCampTimers()
    this._light?.finish()
    this._leaving = true
    this.teardown()
  }

  openFromDock(event) {
    const campId = event.currentTarget?.dataset?.campId
    if (!campId) return

    event.preventDefault()
    event.stopPropagation()
    this.openCampById(campId)
    // "Add your first battle": one tap to the page, with the camp waiting behind it.
    if (event.currentTarget.dataset.addBattle) this.activeTrailBattlesController()?.openComposer()
  }

  openCampById(campId) {
    const camp = campId && this.element.querySelector(`#trail-camp-${campId}`)
    if (camp) {
      this.open({
        currentTarget: camp,
        preventDefault() {},
        stopPropagation() {},
        defaultPrevented: false
      })

      const coach = this.application.getControllerForElementAndIdentifier(this.element, "trail-coach")
      coach?.notePlanted()
      return
    }

    const row = campId && this.element.querySelector(`.lp-trail-terrace-sheet__row[data-camp-id="${campId}"]`)
    if (row) {
      this.openCampFromTerraceSheet({ currentTarget: row, preventDefault() {}, stopPropagation() {} })
      return
    }

    const panel = campId && document.getElementById(`trail-sheet-camp-${campId}`)
    if (panel?.dataset?.campId) {
      this.open({
        currentTarget: panel,
        preventDefault() {},
        stopPropagation() {},
        defaultPrevented: false
      })
    }
  }

  openTerraceSheet(event) {
    event?.preventDefault()
    event?.stopPropagation()
    const btn = event.currentTarget
    this.openTerraceSheetById(btn.dataset.terraceSheetId, btn.dataset.terraceSheetTitle)
  }

  openTerraceSheetById(sheetId, title, campId = null) {
    if (!this.hasTerraceSheetTarget || !this.hasTerraceSheetBodyTarget || !sheetId) return

    if (this.hasSheetTarget && this.sheetTarget.classList.contains("is-open")) {
      this.teardown()
    }

    this.terraceSheetBodyTarget.querySelectorAll(".lp-trail-terrace-sheet__list").forEach((panel) => {
      const match = panel.id === sheetId
      panel.hidden = !match
      panel.toggleAttribute("hidden", !match)
    })

    if (this.hasTerraceSheetTitleTarget) this.terraceSheetTitleTarget.textContent = title || ""

    this.terraceSheetTarget.hidden = false
    this.terraceSheetTarget.classList.add("is-open")
    this.terraceSheetTarget.setAttribute("aria-hidden", "false")

    if (!this._onTerraceKey) {
      this._onTerraceKey = (keyEvent) => {
        if (keyEvent.key === "Escape") this.closeTerraceSheet(keyEvent)
      }
    }
    document.removeEventListener("keydown", this._onTerraceKey)
    document.addEventListener("keydown", this._onTerraceKey)

    if (campId) {
      requestAnimationFrame(() => {
        const row = this.terraceSheetBodyTarget.querySelector(
          `.lp-trail-terrace-sheet__row[data-camp-id="${campId}"]`
        )
        row?.scrollIntoView({ block: "nearest" })
      })
    }
  }

  closeTerraceSheet(event) {
    event?.preventDefault()
    event?.stopPropagation()
    if (!this.hasTerraceSheetTarget || this.terraceSheetTarget.hidden) return

    this.terraceSheetTarget.classList.remove("is-open")
    this.terraceSheetTarget.setAttribute("aria-hidden", "true")
    this.terraceSheetTarget.hidden = true

    if (this._onTerraceKey) {
      document.removeEventListener("keydown", this._onTerraceKey)
    }
  }

  closeTerraceSheetOnBackdrop(event) {
    if (event.target === event.currentTarget || event.target.classList?.contains("lp-trail-terrace-sheet__backdrop")) {
      this.closeTerraceSheet(event)
    }
  }

  openCampFromTerraceSheet(event) {
    event?.preventDefault()
    event?.stopPropagation()
    this.closeTerraceSheet()
    this.open(event)
  }

  openBase(event) {
    if (this.element.classList.contains("is-placing")) return
    if (this.element.classList.contains("is-relocating")) return

    event?.preventDefault()
    event?.stopPropagation()
    if (!this.hasSheetTarget) return

    const alreadyOpen = this.sheetTarget.classList.contains("is-open") && !this.sheetTarget.hidden
    const accent = "#d8892a"
    this.element.style.setProperty("--lp-trail-accent", accent)
    if (this.hasPanelTarget) this.panelTarget.style.setProperty("--lp-trail-accent", accent)
    if (this.hasAccentTarget) {
      this.accentTarget.style.setProperty("--lp-trail-accent", accent)
      this.accentTarget.dataset.accent = accent
    }
    if (this.hasTitleTarget) this.titleTarget.textContent = this.baseTitle()
    this.dressAsCamp(false)
    this.setSubtitle(this.baseTaglineValue || "")

    this.onBeforeCampOpen("base")
    this.revealBodyFor({ dataset: { campId: "base" } })
    this._openCampId = "base"
    this.hideCampMenus()
    this.hideCampOverlays()
    this.sheetTarget.hidden = false
    this.sheetTarget.classList.add("is-open")
    this.sheetTarget.setAttribute("aria-hidden", "false")
    this.bindSheetGuards({ alreadyOpen })
  }

  baseTitle() {
    const card = this.element.querySelector(".lp-trail-base-card")
    return card?.dataset.baseTitle?.trim() || this.baseTitleFallbackValue || ""
  }

  campTitleFor(camp) {
    if (this.element.classList.contains("is-first-camp-reveal")) {
      return camp.dataset.campTitle || camp.getAttribute("aria-label") || ""
    }

    return camp.dataset.campSheetTitle || camp.dataset.campTitle || camp.getAttribute("aria-label") || ""
  }

  paintHeader(camp) {
    const accent = camp.dataset.accent || camp.style.getPropertyValue("--lp-trail-accent") || "#0f9488"
    this.element.style.setProperty("--lp-trail-accent", accent)
    if (this.hasPanelTarget) this.panelTarget.style.setProperty("--lp-trail-accent", accent)
    if (this.hasAccentTarget) {
      this.accentTarget.style.setProperty("--lp-trail-accent", accent)
      this.accentTarget.dataset.accent = accent
    }

    if (this.hasTitleTarget) this.titleTarget.textContent = this.campTitleFor(camp)
    this.dressAsCamp(true)
    this.showAim(camp.dataset.campId)
    this.setSubtitle(camp.dataset.campDescription || "")
  }

  campIsLit(campId) {
    return Boolean(document.getElementById(`trail-camp-hero-${campId}`)?.classList.contains("is-lit"))
  }

  // The tent on the mountain has the same light as the big tent in its camp.
  // Returns true when the first battle has just switched it on.
  lightTent(campId) {
    const tent = campId && this.element.querySelector(`#trail-camp-${campId}`)
    if (!tent || !document.getElementById(`trail-camp-hero-${campId}`)) return false

    const lit = this.campIsLit(campId)
    tent.classList.toggle("is-lit", lit)
    return lit && !this._litBefore
  }

  // The date of the open camp changed without a reload ("Give me more time").
  refreshAim(campId) {
    if (String(this._openCampId) === String(campId)) this.showAim(campId)
  }

  // A camp has the big tent on the mountain at night. Base camp keeps its own look.
  dressAsCamp(on) {
    if (this.hasPanelTarget) this.panelTarget.classList.toggle("is-camp-screen", on)
  }

  // "8 January, 14 days to go", small under the name. Without a date: "2 battles ready, 2 won".
  showAim(campId) {
    const line = document.querySelector(`#trail-camp-hero-${campId} [data-camp-line]`)
    if (!line) return

    const battles = campId && document.getElementById(`trail-battles-${campId}`)
    // A finished camp has nowhere to go.
    const day = battles && !battles.querySelector(".is-camp-completed") && battles.dataset.projectAim
    line.textContent = day
      ? [ dayName(day), daysLeft(day, JSON.parse(line.dataset.words)) ].filter(Boolean).join(", ")
      : line.dataset.summary
  }

  // An older flag can come to the trail after the page was drawn. Then its camp is not in the page yet.
  fetchOldCamp(camp) {
    const { campId } = camp.dataset
    if (!camp.classList.contains("is-done") || document.getElementById(`trail-sheet-camp-${campId}`)) return false

    const url = new URL(window.location.href)
    if (url.searchParams.get("open_camp") === campId) return false

    url.searchParams.set("open_camp", campId)
    window.Turbo.visit(url.toString(), { action: "replace" })
    return true
  }

  open(event) {
    if (event?.defaultPrevented) return
    if (this.element.dataset.trailSuppressOpen === "1") return
    if (this.element.classList.contains("is-placing")) return
    if (this.element.classList.contains("is-relocating")) return

    event?.preventDefault()
    event?.stopPropagation()

    const camp = event?.currentTarget
    if (!camp || !this.hasSheetTarget) return
    if (this.fetchOldCamp(camp)) return

    this.onBeforeCampOpen(camp.dataset.campId)

    const alreadyOpen = this.sheetTarget.classList.contains("is-open") && !this.sheetTarget.hidden

    if (camp.dataset.campId !== this._openCampId) {
      this.lightTent(this._openCampId)
      this._litBefore = this.campIsLit(camp.dataset.campId)
    }
    this.paintHeader(camp)
    this.revealBodyFor(camp)
    this._openCampId = camp.dataset.campId || null
    this.showCampMenu(this._openCampId)
    this.showCampOverlays(this._openCampId)

    this.sheetTarget.hidden = false
    this.sheetTarget.classList.add("is-open")
    this.sheetTarget.setAttribute("aria-hidden", "false")
    this.bindSheetGuards({ alreadyOpen })

    requestAnimationFrame(() => {
      const focusable = this.panelTarget?.querySelector(
        "button, [href], input, textarea, [tabindex]:not([tabindex='-1'])"
      )
      focusable?.focus({ preventScroll: true })
      this.ensureFocusedVisible()
    })
  }

  close(event) {
    event?.preventDefault()
    event?.stopPropagation()
    this.teardown()
  }

  // The open camp is gone: close without its light or stars, another film plays now.
  leave() {
    if (!this._openCampId) return

    this._leaving = true
    this.teardown()
    this._leaving = false
  }

  closeOnBackdrop(event) {
    if (event.target === event.currentTarget || event.target.classList?.contains("lp-trail-sheet__backdrop")) {
      this.close(event)
    }
  }

  onKeydown(event) {
    if (event.key === "Escape") {
      if (this.hasTerraceSheetTarget && this.terraceSheetTarget.classList.contains("is-open")) {
        this.closeTerraceSheet(event)
        return
      }
      this.close(event)
    }
  }

  onPopState() {
    if (!this._pushedHistory) return
    // "Edit camp" or "Add a battle" is open on top: Back closes that page first.
    if (document.querySelector("dialog[data-owns-back]")) return
    this.teardown()
  }

  pushSheetHistory() {
    if (this._pushedHistory) return
    history.pushState({ lpTrailCampSheet: this._openCampId || true }, "", window.location.href)
    this._pushedHistory = true
  }

  bindSheetGuards({ alreadyOpen = false } = {}) {
    document.addEventListener("keydown", this._onKey)
    this.bindViewportGuards()
    if (!alreadyOpen) this.pushSheetHistory()
  }

  bindViewportGuards() {
    this.unbindViewportGuards()
    this.syncViewportInsets()
    window.addEventListener("resize", this._onViewportResize)
    window.visualViewport?.addEventListener("resize", this._onViewportResize)
    window.visualViewport?.addEventListener("scroll", this._onViewportScroll)

    this._onInputFocus = () => this.ensureFocusedVisible()
    if (this.hasPanelTarget) {
      this.panelTarget.querySelectorAll("input, textarea").forEach((input) => {
        input.addEventListener("focus", this._onInputFocus)
      })
    }
  }

  unbindViewportGuards() {
    window.removeEventListener("resize", this._onViewportResize)
    window.visualViewport?.removeEventListener("resize", this._onViewportResize)
    window.visualViewport?.removeEventListener("scroll", this._onViewportScroll)

    if (this._onInputFocus && this.hasPanelTarget) {
      this.panelTarget.querySelectorAll("input, textarea").forEach((input) => {
        input.removeEventListener("focus", this._onInputFocus)
      })
    }
  }

  syncViewportInsets() {
    if (!this.hasSheetTarget) return

    const sheet = this.sheetTarget
    const viewport = window.visualViewport

    let keyboardOpen = false
    let keyboardInset = "0px"
    let sheetVh = null

    if (viewport) {
      // Height gap only — never visualViewport.offsetTop for keyboard detection.
      const heightGap = window.innerHeight - viewport.height
      keyboardOpen = heightGap > 120
      if (keyboardOpen) {
        const inset = Math.max(0, window.innerHeight - viewport.height - viewport.offsetTop)
        keyboardInset = `${inset}px`
        sheetVh = `${viewport.height}px`
      }
    }

    document.body.classList.toggle("is-trail-camp-sheet-keyboard-open", keyboardOpen)

    if (
      this._viewportKeyboardOpen === keyboardOpen &&
      this._viewportKeyboardInset === keyboardInset &&
      this._viewportSheetVh === sheetVh
    ) {
      return
    }

    this._viewportKeyboardOpen = keyboardOpen
    this._viewportKeyboardInset = keyboardInset
    this._viewportSheetVh = sheetVh

    if (keyboardOpen) {
      sheet.style.setProperty("--lp-keyboard-inset", keyboardInset)
      sheet.style.setProperty("--lp-sheet-vh", sheetVh)
    } else {
      sheet.style.setProperty("--lp-keyboard-inset", "0px")
      sheet.style.removeProperty("--lp-sheet-vh")
    }
  }

  resetViewportInsets() {
    document.body.classList.remove("is-trail-camp-sheet-keyboard-open")
    if (!this.hasSheetTarget) return

    this._viewportKeyboardOpen = false
    this._viewportKeyboardInset = "0px"
    this._viewportSheetVh = null
    this.sheetTarget.style.removeProperty("--lp-sheet-vh")
    this.sheetTarget.style.removeProperty("--lp-keyboard-inset")
  }

  ensureFocusedVisible() {
    if (!this.hasPanelTarget || !this.hasSheetTarget) return
    if (!this.sheetTarget.classList.contains("is-open")) return

    const active = document.activeElement
    let input = null

    if (active instanceof HTMLElement && this.panelTarget.contains(active)) {
      input = active.matches("input, textarea") ? active : active.closest("input, textarea")
    }

    input ||= this.panelTarget.querySelector("input:focus, textarea:focus")

    const target =
      input?.closest(".lp-trail-battles__composer.is-dock") ||
      input ||
      this.panelTarget.querySelector(".lp-trail-battles__composer.is-dock")

    if (!target) return

    requestAnimationFrame(() => {
      target.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "smooth" })
    })
  }

  stop(event) {
    event.stopPropagation()
  }

  editCamp(event) {
    event?.preventDefault()
    event?.stopPropagation()
    this.openCampEdit()
  }

  editCampDescription(event) {
    event?.preventDefault()
    event?.stopPropagation()
    this.openCampEdit({ more: true })
  }

  openCampEdit(options) {
    if (!this._openCampId || this._openCampId === "base") return

    const page = document.getElementById("trail-camp-edit")
    const controller = page && this.application.getControllerForElementAndIdentifier(page, "trail-camp-edit")
    controller?.open(this._openCampId, options)
  }

  // Name, note and colour of the open camp, right after they were edited.
  refreshHeader(camp) {
    if (String(this._openCampId) !== camp.dataset.campId) return

    this.paintHeader(camp)
  }

  showCampMenu(campId) {
    if (this.element.classList.contains("is-first-camp-reveal")) return this.hideCampMenus()
    if (!this.hasSheetTarget || !campId) return this.hideCampMenus()

    this.sheetTarget.querySelectorAll("[data-camp-menu-panel]").forEach((menu) => {
      const match = menu.dataset.campMenuPanel === String(campId)
      menu.hidden = !match
      menu.toggleAttribute("hidden", !match)
    })
  }

  showCampOverlays(campId) {
    if (!this.hasSheetTarget) return this.hideCampOverlays()

    let panelHasWon = false
    this.sheetTarget.querySelectorAll("[data-camp-overlay-panel]").forEach((overlay) => {
      const match = campId && overlay.dataset.campOverlayPanel === String(campId)
      overlay.hidden = !match
      overlay.toggleAttribute("hidden", !match)
      overlay.setAttribute("aria-hidden", match ? "false" : "true")
      if (match && overlay.classList.contains("has-won-today")) panelHasWon = true
    })

    if (this.hasPanelTarget) {
      this.panelTarget.classList.toggle("has-won-today", panelHasWon)
      this.panelTarget.classList.remove("is-won-panel-open")
    }

    this.syncFinishCardPanelOpen(campId)
  }

  finishCardVisibleForCamp(campId) {
    if (!campId || !this.hasSheetTarget) return false

    const overlay = this.sheetTarget.querySelector(
      `[data-camp-overlay-panel="${campId}"].lp-trail-camp-finish`
    )
    if (!overlay || overlay.hidden) return false
    if (overlay.classList.contains("is-hidden")) return false
    if (overlay.querySelector("[data-trail-camp-finish-target='promptCard']")) return true
    if (overlay.querySelector("[data-trail-camp-finish-target='undoCard']")) return true
    if (overlay.querySelector("[data-trail-camp-finish-target='settledCard']")) return true

    return false
  }

  syncFinishCardPanelOpen(campId) {
    if (!this.hasPanelTarget) return

    const open =
      campId &&
      String(campId) === String(this._openCampId) &&
      this.finishCardVisibleForCamp(campId)
    this.panelTarget.classList.toggle("is-finish-card-open", open)
  }

  hideCampOverlays() {
    if (!this.hasSheetTarget) return

    this.sheetTarget.querySelectorAll("[data-camp-overlay-panel]").forEach((overlay) => {
      overlay.hidden = true
      overlay.setAttribute("hidden", "")
      overlay.setAttribute("aria-hidden", "true")
    })

    if (this.hasPanelTarget) {
      this.panelTarget.classList.remove("has-won-today", "is-won-panel-open", "is-finish-card-open")
    }
  }

  toggleWonPanel(event) {
    event?.preventDefault()
    this.activeTrailBattlesController()?.toggleWonPanel()
  }

  closeWonPanel(event) {
    event?.preventDefault()
    this.activeTrailBattlesController()?.closeWonPanel()
  }

  dismissWinToast(event) {
    this.activeTrailBattlesController()?.dismissWinToast()
  }

  hideCampMenus() {
    if (!this.hasSheetTarget) return

    this.sheetTarget.querySelectorAll("[data-camp-menu-panel]").forEach((menu) => {
      menu.hidden = true
      menu.setAttribute("hidden", "")
      const controller = this.application.getControllerForElementAndIdentifier(menu, "plan-card-menu")
      controller?.close()
    })
  }

  activeTrailBattlesController() {
    if (!this._openCampId || !this.hasBodyTarget) return null

    const panel = this.bodyTarget.querySelector(`[data-camp-panel="${this._openCampId}"]:not([hidden])`)
    const root = panel?.querySelector("[data-controller~='trail-battles']")
    if (!root) return null

    return this.application.getControllerForElementAndIdentifier(root, "trail-battles")
  }

  setSubtitle(text) {
    if (!this.hasSubtitleTarget) return

    const copy = text.trim()
    if (copy) {
      this.subtitleTarget.textContent = copy
      this.subtitleTarget.hidden = false
      this.subtitleTarget.removeAttribute("hidden")
    } else {
      this.subtitleTarget.textContent = ""
      this.subtitleTarget.hidden = true
      this.subtitleTarget.setAttribute("hidden", "")
    }
  }

  revealBodyFor(camp) {
    if (!this.hasBodyTarget) return

    const campId = camp.dataset.campId
    const panels = this.bodyTarget.querySelectorAll("[data-camp-panel]")
    panels.forEach((panel) => {
      const match = panel.dataset.campPanel === String(campId)
      panel.hidden = !match
      panel.toggleAttribute("hidden", !match)
    })
  }

  startFinishCampAutoNext({ finishedCampId, nextCampId }) {
    if (!finishedCampId || !nextCampId) return

    this.cancelPendingAutoOpen()
    this._pendingAutoNext = { finishedCampId: String(finishedCampId), nextCampId: String(nextCampId) }
    this._autoNextTimer = window.setTimeout(() => {
      this._autoNextTimer = null
      const pending = this._pendingAutoNext
      this._pendingAutoNext = null
      if (!pending) return

      this.openCampById(pending.nextCampId)
      this.showFinishUndoBar(pending.finishedCampId, pending.nextCampId)
    }, AUTO_NEXT_MS)
  }

  startFinishCampAutoClose({ finishedCampId }) {
    if (!finishedCampId) return

    this.cancelPendingAutoOpen()
    this._pendingAutoClose = { finishedCampId: String(finishedCampId) }
    this._autoNextTimer = window.setTimeout(() => {
      this._autoNextTimer = null
      const pending = this._pendingAutoClose
      this._pendingAutoClose = null
      if (!pending) return

      this.close()
    }, AUTO_NEXT_MS)
  }

  openNextCampAfterFinish(nextCampId, finishedCampId) {
    if (!nextCampId || !finishedCampId) return

    this.cancelPendingAutoOpen()
    this.openCampById(nextCampId)
    this.showFinishUndoBar(finishedCampId, nextCampId)
  }

  cancelPendingAutoOpen() {
    if (this._autoNextTimer) {
      window.clearTimeout(this._autoNextTimer)
      this._autoNextTimer = null
    }
    this._pendingAutoNext = null
    this._pendingAutoClose = null
  }

  clearFinishCampTimers() {
    this.cancelPendingAutoOpen()
    if (this._barHideTimer) {
      window.clearTimeout(this._barHideTimer)
      this._barHideTimer = null
    }
  }

  onBeforeCampOpen(campId) {
    this.cancelPendingAutoOpen()
    if (!this._finishUndoBarActive || !this._finishUndoBarNextCampId) return
    if (String(campId) === String(this._finishUndoBarNextCampId)) return

    this.hideFinishUndoBar({ force: false })
  }

  showFinishUndoBar(finishedCampId, nextCampId) {
    if (!this.hasFinishUndoBarTarget) return

    this._finishUndoBarActive = true
    this._finishUndoBarFinishedCampId = String(finishedCampId)
    this._finishUndoBarNextCampId = String(nextCampId)
    this.clearBarSaveNotice()

    this.finishUndoBarTarget.hidden = false
    this.finishUndoBarTarget.removeAttribute("hidden")
    this.finishUndoBarTarget.setAttribute("aria-hidden", "false")

    if (this._barHideTimer) window.clearTimeout(this._barHideTimer)
    this._barHideTimer = window.setTimeout(() => {
      this._barHideTimer = null
      this.hideFinishUndoBar({ force: false })
    }, FINISH_UNDO_BAR_MS)
  }

  hideFinishUndoBar({ force = false } = {}) {
    if (!force && this._barUndoInFlight) return

    if (this._barHideTimer) {
      window.clearTimeout(this._barHideTimer)
      this._barHideTimer = null
    }

    this._finishUndoBarActive = false
    this._finishUndoBarNextCampId = null
    this._finishUndoBarFinishedCampId = null

    if (!this.hasFinishUndoBarTarget) return

    this.finishUndoBarTarget.hidden = true
    this.finishUndoBarTarget.setAttribute("hidden", "")
    this.finishUndoBarTarget.setAttribute("aria-hidden", "true")
    this.clearBarSaveNotice()
  }

  barUndoClick(event) {
    if (this._barUndoInFlight) {
      event.preventDefault()
      event.stopPropagation()
    }
  }

  beginBarUndo(event) {
    if (this._barUndoInFlight) {
      event.preventDefault()
      return
    }

    this.clearBarSaveNotice()
    this._barUndoInFlight = true
    if (this._barHideTimer) {
      window.clearTimeout(this._barHideTimer)
      this._barHideTimer = null
    }
    if (this.hasBarUndoButtonTarget) this.barUndoButtonTarget.disabled = true
    lockWinSubmit(this.finishUndoBarTarget, true)
  }

  barUndoEnded(event) {
    const form = event.target
    if (!form?.classList?.contains("lp-trail-sheet__finish-undo-bar-form")) return

    lockWinSubmit(this.finishUndoBarTarget, false)
    this._barUndoInFlight = false
    if (this.hasBarUndoButtonTarget) this.barUndoButtonTarget.disabled = false

    const finishedCampId = this._finishUndoBarFinishedCampId

    if (!turboSubmitOk(event)) {
      const message = this.winNotSavedValue
      if (message) this.showBarSaveNotice(message)
      if (this._finishUndoBarActive && finishedCampId) {
        if (this._barHideTimer) window.clearTimeout(this._barHideTimer)
        this._barHideTimer = window.setTimeout(() => {
          this._barHideTimer = null
          this.hideFinishUndoBar({ force: false })
        }, FINISH_UNDO_BAR_MS)
      }
      return
    }

    this.hideFinishUndoBar({ force: true })
    if (finishedCampId) this.openCampById(finishedCampId)
  }

  retryBarUndo(event) {
    event.preventDefault()
    if (!this.hasBarSaveNoticeTarget || this.barSaveNoticeTarget.hidden) return
    if (!this.hasBarUndoFormTarget) return
    this.clearBarSaveNotice()
    this.barUndoFormTarget.requestSubmit()
  }

  showBarSaveNotice(message) {
    if (!this.hasBarSaveNoticeTarget) return
    this.barSaveNoticeTarget.textContent = message
    this.barSaveNoticeTarget.hidden = false
    this.barSaveNoticeTarget.removeAttribute("hidden")
  }

  clearBarSaveNotice() {
    if (!this.hasBarSaveNoticeTarget) return
    this.barSaveNoticeTarget.textContent = ""
    this.barSaveNoticeTarget.hidden = true
    this.barSaveNoticeTarget.setAttribute("hidden", "")
  }

  teardown() {
    const closingId = this._openCampId
    const reveal = this.application.getControllerForElementAndIdentifier(this.element, "first-camp-reveal")

    document.removeEventListener("keydown", this._onKey)
    this.unbindViewportGuards()
    this.resetViewportInsets()
    this.clearFinishCampTimers()
    this.hideFinishUndoBar({ force: true })
    if (!this.hasSheetTarget) return

    const firstCampId = this.element.dataset.firstCampRevealCampIdValue
    const closingFirstCamp =
      closingId &&
      closingId !== "base" &&
      firstCampId &&
      String(closingId) === String(firstCampId)

    if (this.revealPendingValue && this.hasDismissUrlValue && closingFirstCamp) {
      this.dismissFirstCampReveal()
    }

    this.hideCampMenus()
    this.hideCampOverlays()
    this.closeTerraceSheet()
    this.sheetTarget.classList.remove("is-open")
    this.sheetTarget.setAttribute("aria-hidden", "true")
    this.sheetTarget.hidden = true
    this._openCampId = null
    this._pushedHistory = false

    const firstLight = this.lightTent(closingId)
    if (firstLight && !this._leaving && !this.element.classList.contains("is-first-camp-reveal")) {
      this._light?.finish()
      this._light = startLight(this.element, closingId)
    }

    if (closingId && !this._leaving) this.dispatch("closed", { detail: { scene: this._light } })

    if (closingId === "base" && this.revealPendingValue) {
      reveal?.resumeAfterBaseCampClose()
    }
  }

  async dismissFirstCampReveal() {
    const reveal = this.application.getControllerForElementAndIdentifier(this.element, "first-camp-reveal")
    try {
      await fetch(this.dismissUrlValue, {
        method: "PATCH",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "X-CSRF-Token": this.csrfToken()
        },
        credentials: "same-origin"
      })
    } catch (_error) {
      // Keep going — local finish still clears the overlay.
    }
    reveal?.finish()
  }

  csrfToken() {
    return document.querySelector("meta[name='csrf-token']")?.content || ""
  }

  async maybeOpenFromQuery() {
    const params = new URLSearchParams(window.location.search)

    if (params.get("open_base") === "1") {
      // Pending reveal: first-camp-reveal#connect handles open_base after this controller connects.
      if (this.revealPendingValue) return

      this.flagComposerOnConnectFor(this.element.querySelector("#trail-base-sheet"))
      requestAnimationFrame(() => {
        this.openBase()
        this.activeTrailBattlesController()?.openComposer()
        params.delete("open_base")
        const query = params.toString()
        const next = `${window.location.pathname}${query ? `?${query}` : ""}${window.location.hash}`
        history.replaceState(history.state, "", next)
      })
      return
    }

    const campId = params.get("open_camp")
    const openComposer = params.get("open_composer") === "1"
    if (!campId) {
      if (this.revealPendingValue) return
      return
    }

    // Pending reveal + open_camp/open_composer: first-camp-reveal#connect (runs after this controller).
    if (this.revealPendingValue) return

    if (openComposer) {
      this.flagComposerOnConnect(campId)
    }

    requestAnimationFrame(() => {
      this.openCampById(campId)
      params.delete("open_camp")
      params.delete("open_composer")
      const query = params.toString()
      const next = `${window.location.pathname}${query ? `?${query}` : ""}${window.location.hash}`
      history.replaceState(history.state, "", next)
    })
  }

  flagComposerOnConnect(campId) {
    this.flagComposerOnConnectFor(this.element.querySelector(`#trail-battles-${campId}`))
  }

  flagComposerOnConnectFor(battles) {
    if (!battles) return

    battles.dataset.trailBattlesOpenComposerOnConnectValue = "true"
  }
}
