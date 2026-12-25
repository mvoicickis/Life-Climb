import { application } from "controllers/application"
import { requestReview } from "lib/lp_feedback"

let summitReviewTimer = null

// The new camp's tent falls on the mountain. Without a tent to show, the camp just opens.
Turbo.StreamActions.land_trail_camp = function () {
  const campId = this.getAttribute("camp_id") || this.getAttribute("camp-id")
  const root = this.targetElements?.[0] || document.getElementById(this.target)
  if (!root || !campId) return

  application.getControllerForElementAndIdentifier(root, "trail-canvas")?.landCamp(campId)
}

// Opens a trail camp sheet, for example after "Undo" of a finished camp.
Turbo.StreamActions.open_trail_camp = function () {
  // turbo_stream_action_tag emits camp_id= (underscore); not camp-id.
  const campId = this.getAttribute("camp_id") || this.getAttribute("camp-id")
  const root = this.targetElements?.[0] || document.getElementById(this.target)
  if (!root || !campId) return

  const controller = application.getControllerForElementAndIdentifier(root, "trail-camp-sheet")
  controller?.openCampById(campId)
}

Turbo.StreamActions.turbo_visit = function () {
  const url = this.getAttribute("url")
  if (url) Turbo.visit(url)
}

Turbo.StreamActions.update_mountain_trail_root = function () {
  const root = this.targetElements?.[0] || document.getElementById(this.target)
  if (!root) return

  const summit = this.getAttribute("summit_reached") === "true"
  const dormant = this.getAttribute("dormant") === "true"
  root.classList.toggle("is-summit-reached", summit)
  root.classList.toggle("is-dormant", dormant)

  const glow = this.getAttribute("summit_glow")
  const climb = this.getAttribute("climb_frac")
  const energy = this.getAttribute("trail_energy")
  if (glow) root.style.setProperty("--lp-summit-glow", glow)
  if (climb) root.style.setProperty("--lp-climb-frac", climb)
  if (energy) root.style.setProperty("--lp-trail-energy", energy)

  if (summitReviewTimer) {
    window.clearTimeout(summitReviewTimer)
    summitReviewTimer = null
  }
  if (summit) {
    summitReviewTimer = window.setTimeout(() => {
      summitReviewTimer = null
      requestReview()
    }, 2000)
  }
}
