import { Controller } from "@hotwired/stimulus"
import { campOrderGroups } from "lib/camp_order_groups"
import { createPointerReorder } from "lib/pointer_reorder"

export default class extends Controller {
  static targets = ["scroll", "list", "toast", "saveNotice"]

  static values = {
    url: String,
    openUrl: String,
    reopenUrl: String,
    winNotSaved: String,
    planId: Number,
    csrf: String,
    saved: String,
    openOverlay: Boolean
  }

  connect() {
    this.pointerReorder = null
    this._clearBodyArrangeOpen = this.clearBodyArrangeOpen.bind(this)
    document.addEventListener("turbo:before-visit", this._clearBodyArrangeOpen)
    document.addEventListener("turbo:before-cache", this._clearBodyArrangeOpen)

    const trail = document.getElementById("mountain-trail")
    const shouldBeOpen =
      (this.hasOpenOverlayValue && this.openOverlayValue) ||
      trail?.classList.contains("is-arrange-open")

    if (shouldBeOpen) {
      this.element.hidden = false
      this.element.setAttribute("aria-hidden", "false")
      this.setArrangeOpen(true)
    }
    this.bindDrag()
  }

  disconnect() {
    this.pointerReorder?.destroy()
    document.removeEventListener("turbo:before-visit", this._clearBodyArrangeOpen)
    document.removeEventListener("turbo:before-cache", this._clearBodyArrangeOpen)
    this.clearBodyArrangeOpen()
  }

  clearBodyArrangeOpen() {
    this.setArrangeOpen(false)
  }

  setArrangeOpen(open) {
    document.body.classList.toggle("is-arrange-open", open)
    document.getElementById("mountain-trail")?.classList.toggle("is-arrange-open", open)
  }

  trailCanvas() {
    const trail = document.getElementById("mountain-trail")
    if (!trail) return null
    return this.application.getControllerForElementAndIdentifier(trail, "trail-canvas")
  }

  openPlantFromArrange(event) {
    event?.preventDefault()
    this.trailCanvas()?.openPlantFromArrange()
  }

  closeFromOverlay(event) {
    event?.preventDefault()
    const canvas = this.trailCanvas()
    if (canvas?.isPlantOpen?.()) {
      canvas.closePlant(event)
      return
    }
    if (canvas) {
      canvas.closeArrangeCamps(event)
      return
    }

    this.clearBodyArrangeOpen()
    this.element.hidden = true
    this.element.setAttribute("aria-hidden", "true")
  }

  closeOnEscape(event) {
    if (event.key !== "Escape") return
    if (this.element.hidden) return

    const canvas = this.trailCanvas()
    if (canvas?.isPlantOpen?.()) return

    event.preventDefault()
    this.closeFromOverlay(event)
  }

  // Rename, finish and delete live inside the camp, in its own menu.
  openCamp(event) {
    event.preventDefault()
    const campId = event.currentTarget.dataset.campId
    const trail = document.getElementById("mountain-trail")
    const sheet = trail && this.application.getControllerForElementAndIdentifier(trail, "trail-camp-sheet")
    if (!campId || !sheet) return

    this.closeFromOverlay()
    sheet.openCampById(campId)
  }

  bindDrag() {
    this.pointerReorder?.destroy()
    if (!this.hasListTarget) return

    this.pointerReorder = createPointerReorder({
      listRoots: [this.listTarget],
      scrollRoot: this.hasScrollTarget ? this.scrollTarget : null,
      edgeScrollBandPx: window.matchMedia("(max-width: 360px)").matches ? 48 : 64,
      onReorder: ({ row }) => {
        row.dataset.moved = "true"
        this.saveOrder()
      }
    })
  }

  buildGroups() {
    const rows = [...this.listTarget.querySelectorAll(".lp-pointer-reorder__row")].map((row) => ({
      id: row.dataset.campId,
      stage: Number(row.dataset.stage),
      moved: row.dataset.moved === "true"
    }))
    const finished = [...this.element.querySelectorAll("[data-arrange-finished-list] > [data-camp-id]")].map((row) => ({
      id: row.dataset.campId,
      stage: Number(row.dataset.stage),
      position: Number(row.dataset.position || 0)
    }))
    return campOrderGroups(rows, finished)
  }

  clearSaveNotice() {
    if (!this.hasSaveNoticeTarget) return
    this.saveNoticeTarget.textContent = ""
    this.saveNoticeTarget.hidden = true
    this.element.classList.remove("has-arrange-save-notice")
  }

  // The new order stays on screen, so "try again" saves what the climber chose.
  showSaveFailed() {
    const message = this.winNotSavedValue || "Not saved. Tap to try again."
    if (!this.hasSaveNoticeTarget) {
      this.showToast(message)
      return
    }
    this.saveNoticeTarget.textContent = message
    this.saveNoticeTarget.hidden = false
    this.element.classList.add("has-arrange-save-notice")
  }

  retrySave(event) {
    event?.preventDefault()
    if (!this.hasSaveNoticeTarget || this.saveNoticeTarget.hidden) return
    this.clearSaveNotice()
    this.saveOrder()
  }

  async saveOrder() {
    const token = this.csrfValue || document.querySelector("meta[name='csrf-token']")?.content
    const body = new FormData()
    body.set("plan_id", String(this.planIdValue))
    body.set("authenticity_token", token || "")
    this.buildGroups().forEach((group, index) => {
      group.camp_ids.forEach((id) => body.append(`groups[${index}][camp_ids][]`, id))
    })

    let response
    try {
      response = await fetch(this.urlValue, {
        method: "PATCH",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "X-CSRF-Token": token || ""
        },
        body,
        credentials: "same-origin"
      })
    } catch (_error) {
      this.showSaveFailed()
      return
    }

    if (!response.ok) {
      this.showSaveFailed()
      return
    }

    this.clearSaveNotice()
    const html = await response.text()
    if (html.includes("turbo-stream")) window.Turbo?.renderStreamMessage?.(html)
    this.showToast(this.savedValue, 1600)
  }

  async openAgain(event) {
    event.preventDefault()
    const campId = event.currentTarget.dataset.campId
    if (!campId || !this.reopenUrlValue) return

    const token = this.csrfValue || document.querySelector("meta[name='csrf-token']")?.content
    const body = new FormData()
    body.set("camp_id", campId)
    body.set("authenticity_token", token || "")

    const response = await fetch(this.reopenUrlValue, {
      method: "POST",
      headers: {
        Accept: "text/vnd.turbo-stream.html",
        "X-CSRF-Token": token || ""
      },
      body,
      credentials: "same-origin"
    })

    if (response.ok) {
      const html = await response.text()
      if (html.includes("turbo-stream")) {
        window.Turbo?.renderStreamMessage?.(html)
      }
      return
    }

    window.location.reload()
  }

  showToast(message, visibleMs = 2600) {
    if (!this.hasToastTarget) return
    this.toastTarget.textContent = message
    this.toastTarget.hidden = false
    this.toastTarget.classList.add("is-visible")
    window.clearTimeout(this._toastTimer)
    this._toastTimer = window.setTimeout(() => {
      this.toastTarget.classList.remove("is-visible")
      this.toastTarget.hidden = true
    }, visibleMs)
  }
}
