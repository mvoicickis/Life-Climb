import { Controller } from "@hotwired/stimulus"
import { dayName, daysLeft, inDays, inOneMonth, weekdayName } from "lib/aim_date"
import { stayAboveKeyboard } from "lib/ask_number"
import { hapticTap, prefersReducedMotion } from "lib/lp_feedback"

const CLOSE_MS = 220

// The quiet line "Aim for a date" in New camp and Edit camp, and its small window with one question.
// The page around it reads the hidden field, and fills it with the event "aim-date:fill".
// "Your day is here!" uses only the window: it sends "aim-date:open" and hears "aim-date:picked".
export default class extends Controller {
  static targets = [ "field", "name", "hint", "ask", "camp", "question", "choice", "calendar", "none" ]
  static values = { words: Object }

  connect() {
    if (this.askTarget.open) this.askTarget.close()
  }

  disconnect() {
    this.close(0)
  }

  fill(event) {
    this.setDay(event.detail || "")
  }

  setDay(iso) {
    this.fieldTarget.value = iso
    if (!this.hasNameTarget) return

    this.nameTarget.textContent = iso ? dayName(iso) : this.wordsValue.empty
    this.hintTarget.textContent = iso ? daysLeft(iso, this.wordsValue) : this.wordsValue.empty_hint
  }

  open() {
    hapticTap()
    const name = this.element.closest("form")?.querySelector("input[type='text']")
    if (name) this.campTarget.textContent = name.value.trim()
    this.showChoices()
    window.clearTimeout(this._closeTimer)
    this.askTarget.classList.remove("is-closing")
    if (!this.askTarget.open) this.askTarget.showModal()
    this._stopFollowing?.()
    this._stopFollowing = stayAboveKeyboard(this.askTarget)
    // Nothing to type here: the focus on the question puts the keyboard away.
    this.questionTarget.focus({ preventScroll: true })
  }

  showChoices() {
    const days = { week: inDays(7), two_weeks: inDays(14), month: inOneMonth() }
    const picked = this.fieldTarget.value
    let found = false

    this.choiceTargets.forEach((choice) => {
      const day = days[choice.dataset.choice]
      const isOther = !day
      const on = Boolean(picked) && (isOther ? !found : day === picked)
      found ||= on
      choice.dataset.day = day || ""
      choice.classList.toggle("is-picked", on)
      const hint = choice.querySelector("small")
      if (day) hint.textContent = `${weekdayName(day)}, ${dayName(day)}`
      else hint.textContent = on ? `${weekdayName(picked)}, ${dayName(picked)}` : hint.dataset.words
    })

    this.calendarTarget.min = inDays(1)
    this.calendarTarget.value = picked
    this.noneTarget.hidden = !picked
  }

  pick(event) {
    this.choose(event.currentTarget.dataset.day)
  }

  // The phone's own calendar. "Clear" in it, or a day that is over, changes nothing.
  pickFromCalendar() {
    const day = this.calendarTarget.value
    if (day && day >= this.calendarTarget.min) this.choose(day)
  }

  clear() {
    this.choose("")
  }

  choose(day) {
    hapticTap()
    this.setDay(day)
    this.close()
    this.dispatch("picked", { detail: { day } })
  }

  back(event) {
    event.preventDefault()
    this.close()
  }

  // Escape closes this window, not the page or the camp behind it.
  keepKeys(event) {
    event.stopPropagation()
  }

  outside(event) {
    if (event.target === this.askTarget) this.close()
  }

  close(wait = prefersReducedMotion() ? 0 : CLOSE_MS) {
    window.clearTimeout(this._closeTimer)
    if (!this.askTarget.open) return
    if (wait === 0) return this.askTarget.close()

    this.askTarget.classList.add("is-closing")
    this._closeTimer = window.setTimeout(() => this.askTarget.close(), wait)
  }

  closed() {
    window.clearTimeout(this._closeTimer)
    this.askTarget.classList.remove("is-closing")
    this._stopFollowing?.()
    this._stopFollowing = null
    this.dispatch("closed")
  }
}
