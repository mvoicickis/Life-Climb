import { Controller } from "@hotwired/stimulus"
import { burst, sound } from "lib/lp_feedback"

// SP / AP juice + camp nudge + optional soft chime on Mountain.
export default class extends Controller {
  static targets = ["spValue", "spBadge", "progressBar", "mountain", "camp"]
  static values = {
    gained: Number,
    apGained: Number,
    boss: Boolean
  }

  connect() {
    this._onWin = (event) => this.battleWon(event.detail || {})
    document.addEventListener("battle-day:celebrate", this._onWin)
    if (this.gainedValue > 0 || this.apGainedValue > 0) this.celebrate()
  }

  disconnect() {
    document.removeEventListener("battle-day:celebrate", this._onWin)
  }

  // A won battle gets the same small party as on Today: on top of the open camp, or at the "Next" card.
  battleWon({ celebrate = false, boss = false }) {
    if (!celebrate) return

    // The number window first slides away.
    const wait = document.querySelector("dialog.lp-ask-number[open]") ? 220 : 0
    window.setTimeout(() => {
      // Found now, because the win draws a new card.
      const place = document.querySelector(".lp-trail-sheet.is-open .lp-trail-sheet__panel") || document.getElementById("trail-dock")
      burst(place || this.element, { density: "dash", boss })
      sound(boss ? "win_boss" : "win", { boss })
    }, wait)
  }

  celebrate() {
    if (this.hasSpBadgeTarget && this.gainedValue > 0) this.spBadgeTarget.classList.add("is-sp-pop")
    if (this.hasProgressBarTarget) {
      this.progressBarTarget.classList.add("is-surge", "is-bounce")
    }
    if (this.hasMountainTarget) {
      this.mountainTarget.classList.add("is-react")
      if (this.bossValue) this.mountainTarget.classList.add("is-boss")
    }
    if (this.hasCampTarget) this.campTarget.classList.add("is-nudge")
    burst(this.element, { density: "strategy", boss: this.bossValue })
    sound(this.bossValue ? "strategy_boss" : "strategy", { boss: this.bossValue })
    window.setTimeout(() => {
      this.spBadgeTarget?.classList.remove("is-sp-pop")
      this.progressBarTarget?.classList.remove("is-surge", "is-bounce")
      this.mountainTarget?.classList.remove("is-react", "is-boss")
      this.campTarget?.classList.remove("is-nudge")
    }, this.bossValue ? 1800 : 1200)
  }

}
