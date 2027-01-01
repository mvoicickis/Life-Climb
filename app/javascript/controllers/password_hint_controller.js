import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "input", "hint" ]
  static values = {
    min: Number,
    max: Number,
    weak: String,
    good: String
  }

  connect() {
    this.sync()
  }

  sync() {
    const length = this.inputTarget.value.length
    const good = length >= this.minValue && length <= this.maxValue
    this.hintTarget.textContent = good ? this.goodValue : this.weakValue
    this.hintTarget.classList.toggle("is-good", good)
  }
}
