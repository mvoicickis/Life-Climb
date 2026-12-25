import { CAMERA_MS, openScene } from "lib/camp_scene"
import { throwConfetti } from "lib/confetti"
import { haptic, sound } from "lib/lp_feedback"

// The big finish: the camera comes closer, the ring gets full and fades, the flag goes up with
// confetti, and the camera goes back. It starts only after the server saved it. A tap skips.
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
  later(up - DRUMS_MS, () => sound("camp_finish"))
  later(FLAG_AT, () => {
    const flag = prop(flagPicture(tent.offsetHeight), camp)
    move(flag, [ { transform: "scale(0.1)" }, { transform: "none" } ], { duration: FLAG_MS, easing: POP })
    move(flag.querySelector("g"), [ { transform: "skewY(0deg)" }, { transform: "skewY(-7deg)" }, { transform: "skewY(5deg)" }, { transform: "skewY(0deg)" } ],
      { duration: 1100, iterations: 4, easing: "ease-in-out" })
    later(FLAG_MS, () => {
      haptic(60)
      writeSign(camp, sign)
      const top = flag.getBoundingClientRect()
      throwConfetti(prop(document.createElement("canvas"), document.body), { x: top.left + top.width / 2, y: top.top + top.height * 0.25 })
    })
  })

  later(up + LOOK_MS, () => {
    scene.goBack({ stay: LEAVE_MS })
    // The camp has its flag. Now the mountain gets ready for the next one.
    later(CAMERA_MS, () => {
      move(camp, [ { opacity: 1 }, { opacity: 0 } ], { duration: LEAVE_MS })
      if (card) move(card, [ { transform: "none" }, { transform: "translateY(130%)" } ], { duration: LEAVE_MS, easing: "ease-in" })
    })
  })

  // Until the new mountain is drawn nothing of the old camp may blink up.
  scene.over.then(() => {
    camp.style.visibility = "hidden"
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

// Green with a white tick, on top of the tent.
function flagPicture(tentHeight) {
  const flag = document.createElement("span")
  flag.className = "lp-camp-flag"
  flag.setAttribute("aria-hidden", "true")
  flag.style.height = `${Math.round(tentHeight * 1.7)}px`
  flag.style.bottom = `${Math.round(tentHeight * 0.74)}px`
  flag.innerHTML = `
    <svg viewBox="0 0 60 100">
      <g>
        <path d="M5 4H58L51 20.5 58 37H5Z" fill="#57d35b"/>
        <path d="M17 21l8 8 15-16" fill="none" stroke="#fff" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>
      </g>
      <rect width="5" height="100" rx="2.5" fill="#f5e6c8"/>
    </svg>`
  return flag
}
