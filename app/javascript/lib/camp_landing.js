import { CAMERA_MS, extra, openScene } from "lib/camp_scene"
import { haptic, sound } from "lib/lp_feedback"

// A new camp, like in the film: the camera comes closer, the tent falls, dust, the sign pops up,
// the "Next" card slides in and the camera goes back. A tap skips to the end.
const FALL_MS = 450
const SQUASH_MS = 340
const SIGN_AFTER_MS = 450
const SIGN_MS = 350
const LOOK_MS = 550
const CARD_MS = 400

const POP = "cubic-bezier(0.34, 1.56, 0.64, 1)"

// Returns { finish }, or null when this camp has no tent on the mountain.
export function startLanding(root, campId, { wait = 0 } = {}) {
  const scene = openScene(root, campId)
  if (!scene || scene.still) return scene

  const { camp, move, later, prop } = scene
  const tent = camp.querySelector(".lp-trail-camp__peg-visual")
  const sign = camp.querySelector(".lp-trail-camp__caption")
  const card = root.querySelector("#trail-dock")
  move(tent, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })
  move(sign, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })
  if (card) move(card, [ { transform: "translateY(130%)" }, { transform: "translateY(130%)" } ], { duration: 1 })

  later(wait, () => {
    const fall = scene.comeCloser()

    later(CAMERA_MS + 60, () => {
      sound("camp_fall")
      const lines = prop(extra("lp-camp-lines", "iiii"), tent)
      move(tent, [
        { opacity: 1, transform: `translateY(-${fall}px)` },
        { opacity: 1, transform: "translateY(0)" }
      ], { duration: FALL_MS, easing: "cubic-bezier(0.5, 0, 0.9, 0.6)" })

      later(FALL_MS, () => {
        sound("camp_land")
        haptic(40)
        lines.remove()
        move(tent, [
          { opacity: 1, transform: "scale(1.18, 0.72)" },
          { opacity: 1, transform: "scale(0.94, 1.1)", offset: 0.45 },
          { opacity: 1, transform: "scale(1.03, 0.97)", offset: 0.75 },
          { opacity: 1, transform: "none" }
        ], { duration: SQUASH_MS, easing: "ease-out" })
        kickDust(scene)

        later(SIGN_AFTER_MS, () => {
          sound("camp_sign")
          move(sign, [
            { opacity: 1, scale: "0" },
            { opacity: 1, scale: scene.signScale }
          ], { duration: SIGN_MS, easing: POP })

          later(SIGN_MS + LOOK_MS, () => {
            if (card) move(card, [ { transform: "translateY(130%)" }, { transform: "none" } ], { duration: CARD_MS, easing: "ease-out" })
            scene.goBack()
          })
        })
      })
    })
  })

  return scene
}

function kickDust({ camp, move, prop }) {
  const dust = prop(extra("lp-camp-dust", "iiiiiib"), camp)
  const ways = [ [ -31, -6, 1.5 ], [ -21, 0, 1.2 ], [ -12, -5, 0.9 ], [ 12, -5, 0.9 ], [ 21, 0, 1.2 ], [ 31, -6, 1.5 ] ]
  ways.forEach(([ x, y, size ], index) => {
    move(dust.children[index], [
      { opacity: 1, transform: `translate(${x * 0.45}px, 0) scale(0.6)` },
      { opacity: 0.95, transform: `translate(${x * 0.8}px, ${y * 0.5}px) scale(${size * 0.85})`, offset: 0.35 },
      { opacity: 0, transform: `translate(${x}px, ${y}px) scale(${size})` }
    ], { duration: 700, easing: "ease-out" })
  })
  move(dust.lastChild, [ { opacity: 0.8, transform: "scale(0.35)" }, { opacity: 0, transform: "scale(1.5)" } ], { duration: 460, easing: "ease-out" })
}
