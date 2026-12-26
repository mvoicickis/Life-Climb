import { CAMERA_MS, openScene } from "lib/camp_scene"
import { throwConfetti } from "lib/confetti"
import { haptic, sound } from "lib/lp_feedback"

// The big finish: the camera comes closer, the ring gets full and fades, the flag goes up with
// confetti, the camera goes back and the flag stays on the trail. It starts only after the server
// saved it. A tap skips.
const FLAG_AT = 700
const FLAG_MS = 450
const LOOK_MS = 2000
const LEAVE_MS = 320
// The drums in camp_finish.mp3 end after this time. Then the flag is up.
const DRUMS_MS = 920

const POP = "cubic-bezier(0.34, 1.56, 0.64, 1)"

// words: "You did it!" for the card. sign: "Camp finished" under the tent.
// Returns { over, finish }, or null when this camp has no tent on the mountain.
export function startFinish(root, campId, { words, sign }) {
  const scene = openScene(root, campId)
  if (!scene || scene.still) {
    sound("camp_finish")
    return scene
  }

  const { camp, move, later, prop } = scene
  const tent = camp.querySelector(".lp-trail-camp__tent")
  const card = root.querySelector("#trail-dock")
  const face = card?.querySelector(".lp-trail-base-card")
  if (face) {
    const cheer = prop(cheerCard(words), face)
    move(cheer.firstChild, [ { transform: "scale(0.7)" }, { transform: "none" } ], { duration: 320, easing: POP })
  }
  scene.comeCloser()

  const ring = camp.querySelector(".lp-trail-camp__ring")
  const line = ring?.querySelector(".lp-trail-camp__ring-fg")
  if (line) move(line, [ { strokeDashoffset: line.getAttribute("stroke-dashoffset") || 0 }, { strokeDashoffset: 0 } ], { duration: 400 })
  if (ring) move(ring, [ { opacity: 1 }, { opacity: 0 } ], { duration: 300, delay: 450 })

  const up = FLAG_AT + FLAG_MS
  let flag = null
  later(up - DRUMS_MS, () => sound("camp_finish"))
  later(FLAG_AT, () => {
    flag = prop(bigFlag(root, tent.offsetHeight), camp)
    move(flag, [ { transform: "scale(0.1)" }, { transform: "none" } ], { duration: FLAG_MS, easing: POP })
    move(flag.querySelector("g"), [ { transform: "skewY(0deg)" }, { transform: "skewY(-7deg)" }, { transform: "skewY(5deg)" }, { transform: "skewY(0deg)" } ],
      { duration: 1100, iterations: 3, easing: "ease-in-out" })
    later(FLAG_MS, () => {
      haptic(60)
      writeSign(camp, sign)
      const top = flag.getBoundingClientRect()
      throwConfetti(prop(document.createElement("canvas"), document.body), { x: top.left + top.width / 2, y: top.top + top.height * 0.25 })
    })
  })

  later(up + LOOK_MS, () => {
    scene.goBack({ stay: LEAVE_MS })
    // The tent goes and its flag comes down to the trail.
    later(CAMERA_MS, () => {
      const stays = standFlag(root, camp)
      const [ from, to ] = [ flag, stays ].map((one) => one.getBoundingClientRect())
      stays.style.visibility = "hidden"
      move(flag, [
        { transform: "none" },
        { transform: `translate(${to.left - from.left}px, ${to.bottom - from.bottom}px) scale(${to.height / from.height})` }
      ], { duration: LEAVE_MS, easing: "ease-in-out" })
      move(tent, [ { opacity: 1, scale: "1" }, { opacity: 0, scale: "0.6" } ], { duration: LEAVE_MS, easing: "ease-in" })
      move(camp.querySelector(".lp-trail-camp__caption"), [ { opacity: 0 }, { opacity: 1 } ], { duration: LEAVE_MS })
      if (card) move(card, [ { transform: "none" }, { transform: "translateY(130%)" } ], { duration: LEAVE_MS, easing: "ease-in" })
    })
  })

  // Also after a tap that skips: until the new mountain is drawn the camp already looks finished.
  scene.over.then(() => {
    standFlag(root, camp).style.visibility = ""
    tent.remove()
    if (card) card.style.visibility = "hidden"
  })

  return scene
}

function cheerCard(words) {
  const cheer = document.createElement("div")
  cheer.className = "lp-camp-cheer"
  cheer.setAttribute("role", "status")
  const text = document.createElement("span")
  text.textContent = words
  cheer.append(text)
  return cheer
}

function writeSign(camp, words) {
  let line = camp.querySelector(".lp-trail-camp__status")
  if (!line) {
    line = document.createElement("span")
    line.className = "lp-trail-camp__status"
    camp.querySelector(".lp-trail-camp__caption")?.append(line)
  }
  line.textContent = words
}

// The same picture as on the trail (_trail_camp_flag).
function flagPicture(root) {
  return root.querySelector("#trail-camp-flag").content.firstElementChild.cloneNode(true)
}

// On top of the tent.
function bigFlag(root, tentHeight) {
  const flag = flagPicture(root)
  flag.style.height = `${Math.round(tentHeight * 1.7)}px`
  flag.style.bottom = `${Math.round(tentHeight * 0.74)}px`
  return flag
}

// The camp looks as the server draws a finished one. Returns its flag.
function standFlag(root, camp) {
  const place = camp.querySelector(".lp-trail-camp__peg-visual")
  const old = place.querySelector(".lp-camp-flag")
  if (old) return old

  camp.classList.remove("is-current", "is-locked", "is-in-scene")
  camp.classList.add("is-done")
  camp.querySelectorAll(".lp-trail-camp__ring, .lp-trail-camp__fire, .lp-trail-camp__status").forEach((part) => part.remove())
  const flag = flagPicture(root)
  place.append(flag)
  return flag
}
