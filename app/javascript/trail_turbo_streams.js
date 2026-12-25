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

// A deleted camp: its tent packs up first, then the mountain changes. What changes is inside this stream.
Turbo.StreamActions.pack_trail_camp = function () {
  const campId = this.getAttribute("camp_id")
  const root = this.targetElements?.[0]
  const streams = this.templateContent
  const change = () => document.documentElement.append(streams)
  const mountain = root && application.getControllerForElementAndIdentifier(root, "trail-canvas")

  if (mountain) mountain.packCamp(campId, change)
  else change()
}

// A finished camp: its flag goes up first, then the mountain changes. What changes is inside this stream.
Turbo.StreamActions.finish_trail_camp = function () {
  const root = this.targetElements?.[0]
  const streams = this.templateContent
  const change = () => document.documentElement.append(streams)
  const mountain = root && application.getControllerForElementAndIdentifier(root, "trail-canvas")
  const texts = { words: this.getAttribute("words"), sign: this.getAttribute("sign") }

  if (mountain) mountain.finishCamp(this.getAttribute("camp_id"), texts, change)
  else change()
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

// Without a tent on the mountain (a camp that is not shown there) nothing happens.
Turbo.StreamActions.refresh_trail_tent = function () {
  const tent = this.targetElements?.[0]
  const root = tent?.closest("#mountain-trail")
  if (!root) return

  const [ won, done, total ] = [ "won", "done", "total" ].map((name) => this.getAttribute(name) || "")
  application.getControllerForElementAndIdentifier(root, "trail-stars")
    ?.refresh(tent, { won, done, total, look: this.templateContent })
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
