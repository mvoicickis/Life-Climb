import { Controller } from "@hotwired/stimulus"
import { dayName, daysLeft, inDays } from "lib/aim_date"

// Picks a finish day. One tap on Next sends it. Later taps wait for the answer.
export default class extends Controller {
  static targets = [ "choice", "day", "calendar", "pick", "left", "next" ]
  static values = {
    threeMonths: String,
    year: String,
    words: Object
  }

  connect() {
    this.wake = this.wake.bind(this)
    this.leaving = false
    this.element.addEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.addEventListener("turbo:fetch-request-error", this.wake)
    window.addEventListener("pageshow", this.wake)
    this.calendarTarget.min = inDays(1)
    this.calendarTarget.max = this.maxDay()
    // The hidden fields hold the newest pick, also when the phone's Back shows an older copy of this page.
    if (this.choiceTarget.value) this.mark(this.choiceTarget.value, this.dayTarget.value)
    this.sync()
  }

  disconnect() {
    this.element.removeEventListener("turbo:submit-end", this.wakeAfterFailure)
    this.element.removeEventListener("turbo:fetch-request-error", this.wake)
    window.removeEventListener("pageshow", this.wake)
    this.wake()
  }

  pick(event) {
    this.mark(event.currentTarget.dataset.choice, "")
  }

  pickFromCalendar() {
    const day = this.calendarTarget.value
    if (day && day >= this.calendarTarget.min && day <= this.calendarTarget.max) {
      this.mark("day", day)
    }
  }

  send(event) {
    if (this.leaving || !this.choiceTarget.value) {
      event.preventDefault()
      this.sync()
      return
    }

    this.sleep()
  }

  wakeAfterFailure = (event) => {
    if (!event.detail?.success) this.wake()
  }

  mark(choice, day) {
    this.choiceTarget.value = choice
    this.dayTarget.value = choice === "day" ? day : ""
    this.element.querySelectorAll(".lp-start-date__choice").forEach((button) => {
      button.classList.toggle("is-picked", button.dataset.choice === choice)
    })
    this.pickTarget.textContent = choice === "day" && day ? dayName(day) : this.wordsValue.pick
    this.showLeft(choice, day)
    this.sync()
  }

  showLeft(choice, day) {
    const iso = choice === "three_months" ? this.threeMonthsValue
      : choice === "year" ? this.yearValue
      : choice === "day" ? day
      : ""
    this.leftTarget.textContent = iso ? daysLeft(iso, this.wordsValue) : ""
  }

  sync() {
    this.nextTarget.disabled = this.leaving || !this.choiceTarget.value
  }

  sleep() {
    this.leaving = true
    this.nextTarget.disabled = true
  }

  wake() {
    this.leaving = false
    this.sync()
  }

  maxDay() {
    const today = new Date()
    return inDays(0, new Date(today.getFullYear() + 10, today.getMonth(), today.getDate()))
  }
}
