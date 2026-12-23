import { hapticTap, sound } from "lib/lp_feedback"

// How the "New camp" and "Edit camp" pages feel: typing clicks and the frame that slides to a tent.
const KEY_SOUND_GAP_MS = 45
let lastKeySound = 0

export function typeClick() {
  const now = performance.now()
  if (now - lastKeySound < KEY_SOUND_GAP_MS) return
  lastKeySound = now
  sound("key")
}

export function placeTentFrame(tents) {
  const index = [ ...tents.querySelectorAll("input[type='radio']") ].findIndex((input) => input.checked)
  tents.style.setProperty("--pick", Math.max(0, index))
}

export function calmTents(tents) {
  tents.querySelectorAll(".is-picked").forEach((tile) => tile.classList.remove("is-picked"))
}

export function bounceTent(input, tents) {
  const tile = input.parentElement
  calmTents(tents)
  void tile.offsetWidth
  tile.classList.add("is-picked")
  placeTentFrame(tents)
  hapticTap()
  sound("tent_pick")
}
