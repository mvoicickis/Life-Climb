import PageOverCamp from "lib/page_over_camp"
import { hapticTap } from "lib/lp_feedback"
import { bounceTent, calmTents, placeTentFrame, typeClick } from "lib/camp_form_feel"

// "Edit camp": one full-screen page for the name, the tent and why it matters.
// Opened by trail-camp-sheet#editCamp. Saving never reloads the page.
export default class extends PageOverCamp {
  static targets = ["name", "tents", "tent", "more", "moreToggle", "description", "error", "save", "saved"]
  static values = { notSaved: String, needName: String }

  open(campId, { more = false } = {}) {
    const camp = document.getElementById(`trail-battles-${campId}`)
    if (!camp || this.element.open) return

    this._url = camp.dataset.updateUrl
    this._tent = camp.dataset.projectTent
    this._aim = camp.dataset.projectAim || ""
    this.nameTarget.value = camp.dataset.projectTitle || ""
    this.descriptionTarget.value = camp.dataset.projectDescription || ""
    this.tentTargets.forEach((input) => { input.checked = input.value === this._tent })
    this.aimLine.dispatchEvent(new CustomEvent("aim-date:fill", { detail: this._aim }))
    calmTents(this.tentsTarget)
    placeTentFrame(this.tentsTarget)
    this.showError("")
    this.setSaving(false)
    this.setMore(more)

    this.showOver(campId)
    if (more) this.descriptionTarget.focus()
  }

  get aimLine() {
    return this.element.querySelector("[data-controller='aim-date']")
  }

  // Back can close this page while the date window is still open on top of it.
  close(event) {
    this.aimLine.querySelector("dialog[open]")?.close()
    super.close(event)
  }

  typed() {
    this.showError("")
    typeClick()
  }

  pickTent(event) {
    bounceTent(event.currentTarget, this.tentsTarget)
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
    const aim = this.aimLine.querySelector("[name='aim_on']").value
    if (aim !== this._aim) body.set("aim_on", aim)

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
      if (data.aim !== battles.dataset.projectAim) battles.querySelector("[data-controller='camp-day']")?.remove()
      battles.dataset.projectAim = data.aim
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
