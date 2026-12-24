import PageOverCamp from "lib/page_over_camp"
import { hapticTap, prefersReducedMotion } from "lib/lp_feedback"
import { typeClick } from "lib/camp_form_feel"
import { RESTORE_EVENT } from "controllers/trail_camp_finish_controller"

// "Read every day" typed in the name means the "Every day" switch.
const EVERY_DAY_WORDS = /^(.*?)\s*,?\s*(?:daily|every day)$/i

// "Add a battle": one full-screen page for every camp. "Just do it" is one tap and done,
// "Count it" comes back every day and asks for a number. Opened by trail-battles#openComposer.
export default class extends PageOverCamp {
  static targets = [
    "name", "choices", "way", "doFields", "countFields", "everyDay", "everyDayHint",
    "unit", "unitEcho", "goal", "amountRow", "single", "amount", "between", "min", "max",
    "moreBox", "moreToggle", "moreChoice", "more", "limit", "error", "save"
  ]

  static values = {
    url: String,
    notSaved: String,
    needName: String,
    needUnit: String,
    needNumber: String,
    needBoth: String,
    wrongOrder: String
  }

  open(campId) {
    const camp = document.getElementById(`trail-battles-${campId}`)
    if (!camp || this.element.open) return

    // Closed by accident? The words are still there. Another camp starts empty.
    if (this._draftFor !== String(campId)) this.reset()
    this._draftFor = String(campId)
    this._added = false
    this._camp = camp.dataset
    // An old camp that counts asks for its own number on every battle.
    this.choicesTarget.hidden = this._camp.quantified === "true"
    if (this.choicesTarget.hidden) this.pick(this.wayTargets, "do")
    this.showError("")
    this.setSaving(false)
    this.sync()

    this.showOver(campId)
    this.nameTarget.focus({ preventScroll: true })
  }

  closed() {
    super.closed()
    if (!this._added) {
      document.dispatchEvent(new CustomEvent(RESTORE_EVENT, { detail: { projectId: this._campId } }))
    }
  }

  reset() {
    ;[ this.nameTarget, this.unitTarget, this.amountTarget, this.minTarget, this.maxTarget ].forEach((field) => {
      field.value = ""
    })
    this.everyDayTarget.checked = false
    this.pick(this.wayTargets, "do")
    this.pick(this.goalTargets, "total")
    this.pick(this.limitTargets, "least")
    this.setMore(false)
  }

  pick(radios, value) {
    radios.forEach((radio) => { radio.checked = radio.value === value })
  }

  picked(radios) {
    return radios.find((radio) => radio.checked)?.value
  }

  get counting() {
    return this.picked(this.wayTargets) === "count"
  }

  // At most and between only make sense for each day.
  get limit() {
    return this.picked(this.goalTargets) === "day" ? this.picked(this.limitTargets) : "least"
  }

  typed() {
    this.showError("")
    this.syncUnit()
    typeClick()
  }

  // The phone's Enter key adds a "Just do it" battle right away. While counting there is more to fill in.
  nameKey(event) {
    if (event.key !== "Enter" || !this.counting) return
    event.preventDefault()
    this.unitTarget.focus()
  }

  fieldKey(event) {
    if (event.key !== "Enter") return
    event.preventDefault()
    event.currentTarget.blur()
  }

  choose() {
    hapticTap()
    this.showError("")
    this.sync()
  }

  toggleMore() {
    hapticTap()
    this.setMore(this.moreTarget.hidden)
    if (!this.moreTarget.hidden) {
      this.moreTarget.scrollIntoView({ block: "nearest", behavior: prefersReducedMotion() ? "auto" : "smooth" })
    }
  }

  setMore(open) {
    this.moreTarget.hidden = !open
    this.moreToggleTarget.setAttribute("aria-expanded", open ? "true" : "false")
    this.syncMoreChoice()
  }

  // A choice that is on stays readable when "More" is folded.
  syncMoreChoice() {
    const picked = this.limitTargets.find((radio) => radio.checked)
    const show = this.moreTarget.hidden && picked && picked.value !== "least"
    this.moreChoiceTarget.textContent = show ? picked.dataset.label : ""
  }

  sync() {
    this.doFieldsTarget.hidden = this.counting
    this.countFieldsTarget.hidden = !this.counting
    this.moreBoxTarget.hidden = this.picked(this.goalTargets) !== "day"
    this.singleTarget.hidden = this.limit === "between"
    this.betweenTarget.hidden = this.limit !== "between"
    const hint = this.everyDayHintTarget.dataset
    this.everyDayHintTarget.textContent = this.everyDayTarget.checked ? hint.onText : hint.offText
    this.syncMoreChoice()
    this.syncUnit()
  }

  syncUnit() {
    const unit = this.unitTarget.value.trim() || this.unitTarget.placeholder
    this.unitEchoTargets.forEach((echo) => { echo.textContent = unit })
  }

  async save(event) {
    event.preventDefault()
    if (this._saving || this._closing) return

    const body = this.battle()
    if (!body) return

    hapticTap()
    this.showError("")
    this.setSaving(true)

    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || ""
        },
        body,
        credentials: "same-origin"
      })
      const type = response.headers.get("content-type") || ""
      if (!response.ok || response.redirected || !type.includes("turbo-stream")) throw new Error("battle not saved")

      const html = await response.text()
      this._added = true
      this._draftFor = null
      window.Turbo.renderStreamMessage(html)
      this.setSaving(false)
      this.close()
    } catch (_error) {
      this.setSaving(false)
      this.showError(this.notSavedValue)
    }
  }

  // Everything the server needs, or null when something is still missing.
  battle() {
    let title = this.nameTarget.value.trim()
    let everyDay = this.everyDayTarget.checked
    const words = this.counting ? null : title.match(EVERY_DAY_WORDS)
    if (words && words[1]) {
      title = words[1]
      everyDay = true
    }
    if (!title) return this.missing(this.nameTarget, this.needNameValue)

    const body = new URLSearchParams()
    body.set("horizon", "day")
    body.set("life_area_id", this._camp.trailBattlesLifeAreaIdValue)
    body.set("life_journey_id", this._camp.trailBattlesLifeJourneyIdValue)
    body.set("parent_id", this._camp.projectId)
    body.set("title", title)
    body.set("repeat", this.counting || everyDay ? "daily" : "none")
    if (this.counting && !this.addNumbers(body)) return null

    return body
  }

  addNumbers(body) {
    const unit = this.unitTarget.value.trim()
    if (!unit) return this.missing(this.unitTarget, this.needUnitValue)

    body.set("track_quantity", "1")
    body.set("unit", unit)
    body.set("quantity_goal", this.picked(this.goalTargets))

    if (this.limit === "between") {
      const min = this.number(this.minTarget, { zero: true })
      const max = this.number(this.maxTarget)
      if (min === null || min === undefined) return this.missing(this.minTarget, this.needBothValue)
      if (max === null || max === undefined) return this.missing(this.maxTarget, this.needBothValue)
      if (min >= max) return this.missing(this.maxTarget, this.wrongOrderValue)
      body.set("quantity_kind", "range")
      body.set("range_min", min)
      body.set("range_max", max)
      return body
    }

    const amount = this.number(this.amountTarget)
    if (amount === undefined) return this.missing(this.amountTarget, this.needNumberValue)
    // Without a number there is nothing to stay under, so the battle just counts.
    body.set("quantity_kind", this.limit === "most" && amount !== null ? "down" : "up")
    if (amount !== null) body.set("target_amount", amount)
    return body
  }

  // null: nothing typed. undefined: not a number. "7,5" is a number too.
  number(field, { zero = false } = {}) {
    const text = field.value.trim().replace(",", ".")
    if (!text) return null
    if (!/^\d+(\.\d+)?$/.test(text)) return undefined
    const value = Math.round(Number(text) * 100) / 100
    return value > 0 || (zero && value === 0) ? value : undefined
  }

  missing(field, message) {
    this.showError(message, field)
    field.focus()
    return null
  }

  setSaving(on) {
    this._saving = on
    this.saveTarget.disabled = on
    this.saveTarget.classList.toggle("is-saving", on)
  }

  // The words land right under the field they are about, so the keyboard can't hide them.
  showError(message, field = null) {
    const spot = field?.closest("[data-error-spot]")
    if (spot) spot.after(this.errorTarget)
    else this.saveTarget.before(this.errorTarget)
    this.errorTarget.textContent = message
    this.errorTarget.hidden = !message
    if (message) this.errorTarget.scrollIntoView({ block: "nearest" })
  }
}
