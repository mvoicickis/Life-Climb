import { Controller } from "@hotwired/stimulus"
import { clearWinSaveNotice, showWinSaveNotice, turboSubmitOk } from "lib/battle_win_feedback"
import { hapticTap } from "lib/lp_feedback"

// Mountain dock: tick wins must not open the camp sheet behind the card.
export default class extends Controller {
  // The card and the bright tent always speak about the same camp.
  connect() {
    const campId = this.element.querySelector(".lp-trail-base-card__main")?.dataset.campId
    const camps = this.element.closest("#mountain-trail")?.querySelector("#trail-camps")
    const next = campId && camps?.querySelector(`#trail-camp-${campId}`)
    if (!next || next.classList.contains("is-current")) return

    camps.querySelectorAll(".lp-trail-camp.is-current").forEach((camp) => camp.classList.replace("is-current", "is-locked"))
    next.classList.remove("is-locked")
    next.classList.add("is-current")
  }

  // "Finish camp": the button answers at once, the party comes when it is saved.
  finishSent(event) {
    hapticTap()
    clearWinSaveNotice(event.target.parentElement)
  }

  finishAnswered(event) {
    if (!turboSubmitOk(event)) showWinSaveNotice(event.target.parentElement, event.target.dataset.winNotSaved)
  }

  stopBubble(event) {
    event.stopPropagation()
  }

  keydown(event) {
    if (event.key !== "Enter" && event.key !== " ") return
    if (event.target.closest(".lp-trail-battles__tick-form")) return
    if (event.target.closest(".lp-trail-base-card__fire-btn")) return
    if (event.target.closest(".lp-trail-base-card__base-row")) return

    event.preventDefault()
    event.currentTarget.click()
  }
}
