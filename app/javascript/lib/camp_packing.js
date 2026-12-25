import { CAMERA_MS, openScene } from "lib/camp_scene"
import { haptic, sound } from "lib/lp_feedback"

// A deleted camp packs up: the camera comes closer, the tent folds and rolls up, and the roll
// jumps into the backpack at the campfire while the camera goes back. A tap skips to the end.
const FOLD_MS = 480
const ROLL_MS = 260
const LOOK_MS = 160
const STAY_MS = 350
// The mountain gets smaller while the roll flies, so the roll grows against it.
const ROLL_END = 1.5
const SETTLE_MS = 550

const POP = "cubic-bezier(0.34, 1.56, 0.64, 1)"
// On our own photo the blanket on top of the backpack is here, counted from 0 to 1.
const BACKPACK = [ 0.1, 0.71 ]
// A climber's own photo has no backpack: the roll leaves at the bottom left.
const AWAY = [ 0.06, 1 ]

// Returns { over, finish }, or null when this camp has no tent on the mountain.
export function startPacking(root, campId) {
  const scene = openScene(root, campId)
  if (!scene || scene.still) return scene

  const { camp, move, later, prop } = scene
  const map = camp.parentElement
  const tent = camp.querySelector(".lp-trail-camp__peg-visual")
  const sign = camp.querySelector(".lp-trail-camp__caption")
  const card = root.querySelector("#trail-dock")
  if (card) move(card, [ { transform: "none" }, { transform: "translateY(130%)" } ], { duration: 300, easing: "ease-in" })
  scene.comeCloser()

  later(CAMERA_MS, () => {
    sound("camp_sign")
    move(sign, [ { opacity: 1, scale: scene.signScale }, { opacity: 0, scale: "0" } ], { duration: 180, easing: "ease-in" })
    camp.querySelectorAll(".lp-trail-camp__ring, .lp-trail-camp__light, .lp-trail-camp__shadow, .lp-trail-camp__cleared").forEach((part) => {
      move(part, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })
    })
    move(tent, [
      { opacity: 1, transform: "none" },
      { opacity: 1, transform: "scale(0.92, 1.12)", offset: 0.25 },
      { opacity: 1, transform: "scale(1.12, 0.6)", offset: 0.6 },
      { opacity: 1, transform: "scale(0.7, 0.3)", offset: 0.92 },
      { opacity: 0, transform: "scale(0.6, 0.25)" }
    ], { duration: FOLD_MS, easing: "ease-in-out" })

    later(FOLD_MS - 60, () => {
      const start = [ camp.offsetLeft, camp.offsetTop ]
      const roll = prop(rolledTent(camp, tent), map)
      const size = roll.offsetWidth
      sound("tent_pick")
      move(roll, [ { transform: at(start, 0, 0.4) }, { transform: at(start, 0, 1) } ], { duration: ROLL_MS, easing: POP })

      later(ROLL_MS + LOOK_MS, () => {
        const ours = root.classList.contains("is-builtin-mountain-photos")
        const [ x, y ] = ours ? BACKPACK : AWAY
        const end = [ x * map.offsetWidth, y * map.offsetHeight ]
        // The deleted camp stays out of sight, also when the camera goes back.
        sign.style.visibility = "hidden"
        sound("page_close")
        move(roll, jump(start, end, size), { duration: CAMERA_MS })
        scene.goBack({ stay: STAY_MS })

        later(CAMERA_MS, () => {
          sound("camp_land")
          haptic(40)
          const inside = [ end[0], end[1] + size * 0.45 ]
          move(roll, [
            { opacity: 1, transform: at(end, -360, ROLL_END) },
            { opacity: 1, transform: at([ end[0], end[1] - size * 0.2 ], -360, ROLL_END), offset: 0.35 },
            { opacity: 0, transform: at(inside, -360, ROLL_END * 0.7) }
          ], { duration: STAY_MS - 50, easing: "ease-in" })
        })
      })
    })
  })

  // Until the new mountain is drawn nothing of the old camp may blink up.
  scene.over.then(() => {
    camp.style.visibility = "hidden"
    if (card) card.style.visibility = "hidden"
  })

  return scene
}

export function tentPlaces(root) {
  const places = new Map()
  root.querySelectorAll("#trail-camps .lp-trail-camp").forEach((tent) => places.set(tent.id, [ tent.offsetLeft, tent.offsetTop ]))
  return places
}

// The other tents walk to their new places instead of jumping there, and the "Next" card comes back.
// Turbo draws in the next frame, and this runs right after it.
export function settleTents(root, places) {
  requestAnimationFrame(() => {
    root.querySelectorAll("#trail-camps .lp-trail-camp").forEach((tent) => {
      const old = places.get(tent.id)
      if (!old) return tent.animate([ { opacity: 0 }, { opacity: 1 } ], { duration: SETTLE_MS, easing: "ease-out" })

      const move = `${old[0] - tent.offsetLeft}px ${old[1] - tent.offsetTop}px`
      if (move !== "0px 0px") tent.animate([ { translate: move }, { translate: "0px 0px" } ], { duration: SETTLE_MS, easing: "ease-in-out" })
    })
    root.querySelector("#trail-dock")
      ?.animate([ { transform: "translateY(130%)" }, { transform: "none" } ], { duration: 400, easing: "ease-out" })
  })
}

function at([ x, y ], turn, size) {
  return `translate(${x}px, ${y}px) translate(-50%, -100%) rotate(${turn}deg) scale(${size})`
}

// High up and down again, with one full turn.
function jump(start, end, size) {
  const top = [ start[0] + (end[0] - start[0]) * 0.4, Math.min(start[1], end[1]) - size * 2.2 ]
  const steps = 14
  return Array.from({ length: steps + 1 }, (_, step) => {
    const t = step / steps
    const point = [ 0, 1 ].map((axis) => (1 - t) ** 2 * start[axis] + 2 * (1 - t) * t * top[axis] + t ** 2 * end[axis])
    return { opacity: 1, transform: at(point, -360 * t, 1 + (ROLL_END - 1) * t) }
  })
}

// The rolled tent in the camp's own colour, with two straps.
function rolledTent(camp, tent) {
  const roll = document.createElement("span")
  roll.className = "lp-camp-roll"
  roll.setAttribute("aria-hidden", "true")
  roll.style.width = `${Math.round(tent.offsetWidth * 0.42)}px`
  roll.style.color = camp.dataset.accent || "#22a33a"
  roll.innerHTML = `
    <svg viewBox="0 0 48 28">
      <rect x="4" y="4" width="38" height="20" rx="9" fill="currentColor"/>
      <rect x="6" y="5" width="33" height="8" rx="4" fill="#fff" opacity="0.28"/>
      <ellipse cx="39" cy="14" rx="6.5" ry="10" fill="currentColor"/>
      <ellipse cx="39" cy="14" rx="6.5" ry="10" fill="#0f172a" opacity="0.28"/>
      <path d="M39 7a4 7 0 1 0 3 8 2.4 4 0 1 0-4-2" fill="none" stroke="#fff" stroke-width="1.4" opacity="0.65"/>
      <rect x="11" y="3.4" width="4" height="21.2" rx="1.5" fill="#7a4a22"/>
      <rect x="25" y="3.4" width="4" height="21.2" rx="1.5" fill="#7a4a22"/>
    </svg>`
  return roll
}
