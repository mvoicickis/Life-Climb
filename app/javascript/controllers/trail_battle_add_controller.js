import PageOverCamp from "lib/page_over_camp"
import { hapticTap, prefersReducedMotion } from "lib/lp_feedback"
import { typeClick } from "lib/camp_form_feel"
import { fitNumber, readNumber, stayAboveKeyboard } from "lib/ask_number"
import { RESTORE_EVENT } from "controllers/trail_camp_finish_controller"

// "Read every day" typed in the name means the "Every day" switch.
const EVERY_DAY_WORDS = /^(.*?)\s*,?\s*(?:daily|every day)$/i
const ASK_CLOSE_MS = 220

// "Add a battle": one full-screen page for every camp. "Just do it" is one tap and done,
// "Count it" comes back every day and asks for a number: a small window then asks one question at a time
// (what do you count, do you want a goal, which kind, how many). Opened by trail-battles#openComposer.
export default class extends PageOverCamp {
  static targets = [
    "name", "choices", "way", "doFields", "everyDay", "everyDayHint", "error", "save",
    "ask", "askTitle", "step", "unit", "unitEcho", "unitWords", "answer", "goalQuestion", "kindQuestion",
    "amountQuestion", "amount", "askError", "askSave"
  ]

  static values = {
    url: String,
    add: String,
    next: String,
    amountDay: String,
    amountTotal: String,
    notSaved: String,
    needName: String,
    needUnit: String,
    needNumber: String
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

  disconnect() {
    this.closeAsk(0)
    super.disconnect()
  }

  close(event) {
    this.closeAsk()
    super.close(event)
  }

  closed() {
    this.closeAsk(0)
    super.closed()
    if (!this._added) {
      document.dispatchEvent(new CustomEvent(RESTORE_EVENT, { detail: { projectId: this._campId } }))
    }
  }

  reset() {
    ;[ this.nameTarget, this.unitTarget, this.amountTarget ].forEach((field) => {
      field.value = ""
    })
    this.everyDayTarget.checked = false
    this.pick(this.wayTargets, "do")
    this._goal = null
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

  typed() {
    this.showError("")
    this.showAskError("")
    fitNumber(this.amountTarget)
    typeClick()
  }

  choose() {
    hapticTap()
    this.showError("")
    this.sync()
  }

  sync() {
    this.doFieldsTarget.hidden = this.counting
    this.saveTarget.textContent = this.counting ? this.nextValue : this.addValue
    const hint = this.everyDayHintTarget.dataset
    this.everyDayHintTarget.textContent = this.everyDayTarget.checked ? hint.onText : hint.offText
  }

  // --- The questions of "Count it" ---

  openAsk() {
    this.askTitleTarget.textContent = this.nameTarget.value.trim()
    window.clearTimeout(this._askTimer)
    this.askTarget.classList.remove("is-closing")
    if (!this.askTarget.open) this.askTarget.showModal()
    this._stopFollowing?.()
    this._stopFollowing = stayAboveKeyboard(this.askTarget)
    this.showStep("unit")
  }

  showStep(step) {
    this._step = step
    this.stepTargets.forEach((part) => { part.hidden = part.dataset.step !== step })
    // These two are answered with one tap, so there is no green button.
    this.askSaveTarget.hidden = step === "goal" || step === "kind"
    this.askSaveTarget.textContent = step === "amount" ? this.addValue : this.nextValue
    this.showAskError("")

    if (step === "amount") {
      this.amountQuestionTarget.textContent = this.withUnit(this._goal === "day" ? this.amountDayValue : this.amountTotalValue)
      this.unitEchoTarget.textContent = this.unitTarget.value.trim()
      fitNumber(this.amountTarget)
    }
    // With nothing to type, the focus on the question puts the keyboard away.
    const spots = {
      unit: this.unitTarget, goal: this.goalQuestionTarget, kind: this.kindQuestionTarget, amount: this.amountTarget
    }
    spots[step].focus({ preventScroll: true })
  }

  // "Do you want a goal for your %{unit}?" with the climber's own word in it.
  withUnit(words) {
    return words.replace("%{unit}", () => this.unitTarget.value.trim())
  }

  askNext(event) {
    event.preventDefault()
    if (this._saving || this._closing) return
    if (this._step === "goal" || this._step === "kind") return

    if (this._step === "unit") {
      if (!this.unitTarget.value.trim()) return this.showAskError(this.needUnitValue, this.unitTarget)
      hapticTap()
      this.unitWordsTargets.forEach((spot) => { spot.textContent = this.withUnit(spot.dataset.words) })
      this.showStep("goal")
      return
    }
    if (!readNumber(this.amountTarget.value)) return this.showAskError(this.needNumberValue, this.amountTarget)
    this.send()
  }

  answer(event) {
    if (this._saving || this._closing) return

    const answer = event.currentTarget.dataset.answer
    if (answer === "yes") {
      hapticTap()
      this.showStep("kind")
    } else if (answer === "no") {
      this._goal = null
      this.send()
    } else {
      hapticTap()
      this._goal = answer
      this.showStep("amount")
    }
  }

  // One question back. From the first one back to the page. What was typed stays.
  askBack(event) {
    event?.preventDefault()
    if (this._saving) return

    const before = { amount: "kind", kind: "goal", goal: "unit" }[this._step]
    if (before) this.showStep(before)
    else this.closeAsk()
  }

  askOutside(event) {
    if (event.target === this.askTarget && !this._saving) this.closeAsk()
  }

  closeAsk(wait = prefersReducedMotion() ? 0 : ASK_CLOSE_MS) {
    window.clearTimeout(this._askTimer)
    if (!this.askTarget.open) return
    if (wait === 0) return this.askTarget.close()

    this.askTarget.classList.add("is-closing")
    this._askTimer = window.setTimeout(() => this.askTarget.close(), wait)
  }

  askClosed() {
    window.clearTimeout(this._askTimer)
    this.askTarget.classList.remove("is-closing")
    this._stopFollowing?.()
    this._stopFollowing = null
  }

  showAskError(message, field = null) {
    this.askErrorTarget.textContent = message
    this.askErrorTarget.hidden = !message
    field?.focus()
  }

  // --- Saving ---

  save(event) {
    event.preventDefault()
    if (this._saving || this._closing) return
    if (!this.nameTarget.value.trim()) return this.missing(this.nameTarget, this.needNameValue)

    if (this.counting) {
      hapticTap()
      this.showError("")
      this.openAsk()
    } else {
      this.send()
    }
  }

  async send() {
    const body = this.battle()
    hapticTap()
    this.showError("")
    this.showAskError("")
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
      if (this.askTarget.open) this.showAskError(this.notSavedValue)
      else this.showError(this.notSavedValue)
    }
  }

  // Everything the server needs.
  battle() {
    let title = this.nameTarget.value.trim()
    let everyDay = this.everyDayTarget.checked
    const words = this.counting ? null : title.match(EVERY_DAY_WORDS)
    if (words && words[1]) {
      title = words[1]
      everyDay = true
    }

    const body = new URLSearchParams()
    body.set("horizon", "day")
    body.set("life_area_id", this._camp.trailBattlesLifeAreaIdValue)
    body.set("life_journey_id", this._camp.trailBattlesLifeJourneyIdValue)
    body.set("parent_id", this._camp.projectId)
    body.set("title", title)
    body.set("repeat", this.counting || everyDay ? "daily" : "none")
    if (this.counting) this.addNumbers(body)
    return body
  }

  addNumbers(body) {
    body.set("track_quantity", "1")
    body.set("quantity_kind", "up")
    body.set("unit", this.unitTarget.value.trim())
    if (!this._goal) return

    body.set("quantity_goal", this._goal)
    body.set("target_amount", readNumber(this.amountTarget.value))
  }

  missing(field, message) {
    this.showError(message, field)
    field.focus()
  }

  setSaving(on) {
    this._saving = on
    ;[ this.saveTarget, this.askSaveTarget, ...this.answerTargets ].forEach((button) => {
      button.disabled = on
      button.classList.toggle("is-saving", on)
    })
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
