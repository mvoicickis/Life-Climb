import { Controller } from "@hotwired/stimulus"
import { hapticTap, prefersReducedMotion, sound } from "lib/lp_feedback"

const CLOSE_MS = 380
const KEY_SOUND_GAP_MS = 45

// "Edit camp": one full-screen page for the name, the tent and why it matters.
// Opened by trail-camp-sheet#editCamp. Saving never reloads the page.
export default class extends Controller {
  static targets = ["name", "tents", "tent", "more", "moreToggle", "description", "error", "save", "saved"]
  static values = { notSaved: String, needName: String }

  connect() {
    if (this.element.open) this.element.close()
    this._onPopState = () => this.backPressed()
    window.addEventListener("popstate", this._onPopState)
  }

  disconnect() {
    window.removeEventListener("popstate", this._onPopState)
    window.clearTimeout(this._closeTimer)
    window.clearTimeout(this._releaseTimer)
    if (this.element.open) this.element.close()
  }

  open(campId, { more = false } = {}) {
    const camp = document.getElementById(`trail-battles-${campId}`)
    if (!camp || this.element.open) return

    this._campId = String(campId)
    this._url = camp.dataset.updateUrl
    this._tent = camp.dataset.projectTent
    this.nameTarget.value = camp.dataset.projectTitle || ""
    this.descriptionTarget.value = camp.dataset.projectDescription || ""
    this.tentTargets.forEach((input) => {
      input.checked = input.value === this._tent
      input.parentElement.classList.remove("is-picked")
    })
    this.placePick()
    this.showError("")
    this.setSaving(false)
    this.setMore(more)

    this.element.classList.remove("is-closing")
    this.element.showModal()
    this.markCampStep()
    history.pushState({ lpTrailCampEdit: this._campId }, "", window.location.href)
    this._pushed = true
    window.clearTimeout(this._releaseTimer)
    this.element.dataset.ownsBack = "true"
    sound("page_open")
    if (more) this.descriptionTarget.focus()
  }

  close(event) {
    event?.preventDefault()
    if (!this.element.open || this._closing) return

    this._closing = true
    this.dropHistoryStep()
    sound("page_close")
    this.element.classList.add("is-closing")
    this._closeTimer = window.setTimeout(() => this.element.close(), prefersReducedMotion() ? 0 : CLOSE_MS)
  }

  cancel(event) {
    this.close(event)
  }

  // Also runs when the phone closes the page without asking.
  closed() {
    window.clearTimeout(this._closeTimer)
    this._closing = false
    this.element.classList.remove("is-closing")
    this.dropHistoryStep()
  }

  // Closed with a button: also take away the step that Back would have used.
  dropHistoryStep() {
    if (!this._pushed) return

    this._pushed = false
    history.back()
    this.releaseBack(1000)
  }

  backPressed() {
    if (!this.element.dataset.ownsBack) return

    window.setTimeout(() => this.markCampStep(), 0)
    this.releaseBack(0)
    if (!this._pushed) return
    this._pushed = false
    this.close()
  }

  // The history step of the open camp. Turbo marks a step as its own after Back, and would
  // load the page again the next time we come back to it, so we put our own mark on it.
  markCampStep() {
    history.replaceState({ lpTrailCampSheet: this._campId }, "", window.location.href)
  }

  // While data-owns-back is set, the camp underneath ignores Back (trail-camp-sheet#onPopState).
  // Always let go a moment later, because either page can hear Back first.
  releaseBack(wait) {
    window.clearTimeout(this._releaseTimer)
    this._releaseTimer = window.setTimeout(() => { delete this.element.dataset.ownsBack }, wait)
  }

  // Escape and typing belong to this page, not to the camp underneath.
  keepKeys(event) {
    event.stopPropagation()
  }

  typed() {
    this.showError("")
    const now = performance.now()
    if (now - (this._lastKeySound || 0) < KEY_SOUND_GAP_MS) return
    this._lastKeySound = now
    sound("key")
  }

  pickTent(event) {
    const tile = event.currentTarget.parentElement
    this.tentTargets.forEach((input) => input.parentElement.classList.remove("is-picked"))
    void tile.offsetWidth
    tile.classList.add("is-picked")
    this.placePick()
    hapticTap()
    sound("tent_pick")
  }

  placePick() {
    const index = this.tentTargets.findIndex((input) => input.checked)
    this.tentsTarget.style.setProperty("--pick", Math.max(0, index))
  }

  toggleMore() {
    const open = this.moreTarget.hidden
    this.setMore(open)
    hapticTap()
    if (open) this.descriptionTarget.focus()
  }

  setMore(open) {
    this.moreTarget.hidden = !open
    this.moreToggleTarget.setAttribute("aria-expanded", open ? "true" : "false")
  }

  async save(event) {
    event.preventDefault()
    if (this._saving || this._closing) return

    const title = this.nameTarget.value.trim()
    if (!title) {
      this.showError(this.needNameValue)
      this.nameTarget.focus()
      return
    }

    hapticTap()
    this.showError("")
    this.setSaving(true)

    const token = document.querySelector("meta[name='csrf-token']")?.content || ""
    const body = new URLSearchParams()
    body.set("camp_edit", "1")
    body.set("title", title)
    body.set("description", this.descriptionTarget.value.trim())
    const tent = this.tentTargets.find((input) => input.checked)
    if (tent && tent.value !== this._tent) {
      body.set("color_key", tent.value)
      body.set("accent_hex", tent.dataset.hex)
    }

    try {
      const response = await fetch(this._url, {
        method: "PATCH",
        headers: { Accept: "text/vnd.turbo-stream.html", "X-CSRF-Token": token },
        body,
        credentials: "same-origin"
      })
      const html = await response.text()
      if (!response.ok || response.redirected || !html.includes('data-trail-camp-edit-target="saved"')) {
        throw new Error("camp not saved")
      }
      window.Turbo.renderStreamMessage(html)
    } catch (_error) {
      this.setSaving(false)
      this.showError(this.notSavedValue)
    }
  }

  // The server's answer landed in this page: show it on the camp and close.
  savedTargetConnected(saved) {
    const data = { ...saved.dataset }
    saved.remove()
    this.updateCamp(data)
    this.setSaving(false)
    if (data.campId === this._campId) this.close()
  }

  updateCamp(data) {
    const battles = document.getElementById(`trail-battles-${data.campId}`)
    if (battles) {
      battles.dataset.projectTitle = data.title
      battles.dataset.projectDescription = data.description
      battles.dataset.projectTent = data.tent
      battles.style.setProperty("--lp-trail-accent", data.accent)
      battles.querySelectorAll("[data-project-title]").forEach((el) => { el.dataset.projectTitle = data.title })
    }

    const panel = document.getElementById(`trail-sheet-camp-${data.campId}`)
    if (!panel) return
    panel.dataset.campTitle = data.title
    panel.dataset.campSheetTitle = data.sheetTitle
    panel.dataset.campDescription = data.description
    panel.dataset.accent = data.fill

    const mountain = document.getElementById("mountain-trail")
    const sheet = mountain && this.application.getControllerForElementAndIdentifier(mountain, "trail-camp-sheet")
    sheet?.refreshHeader(panel)
  }

  setSaving(on) {
    this._saving = on
    this.saveTarget.disabled = on
    this.saveTarget.classList.toggle("is-saving", on)
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = !message
  }
}
