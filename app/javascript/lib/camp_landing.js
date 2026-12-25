import { haptic, prefersReducedMotion, sound } from "lib/lp_feedback"

// A new camp, like in the film: the camera comes closer, the tent falls, dust, the sign pops up,
// the "Next" card slides in and the camera goes back. A tap skips to the end.
const ZOOM = 2.05
const CAMERA_MS = 800
const FALL_MS = 450
const SQUASH_MS = 340
const SIGN_AFTER_MS = 450
const SIGN_MS = 350
const LOOK_MS = 550
const CARD_MS = 400

const GLIDE = "cubic-bezier(0.65, 0, 0.35, 1)"
const POP = "cubic-bezier(0.34, 1.56, 0.64, 1)"

// Returns { finish }, or null when this camp has no tent on the mountain.
export function startLanding(root, campId, { wait = 0 } = {}) {
  const camp = root.querySelector(`#trail-camp-${campId}`)
  const world = root.querySelector(".lp-trail__world")
  const scroll = root.querySelector(".lp-trail__scroll")
  if (!camp || !world || !scroll) return null
  if (prefersReducedMotion() || document.hidden) return { finish() {} }

  const tent = camp.querySelector(".lp-trail-camp__peg-visual")
  const sign = camp.querySelector(".lp-trail-camp__caption")
  const moves = []
  const timers = []
  let dust = null
  let lines = null
  let done = false

  const move = (element, frames, options) => {
    const animation = element.animate(frames, { fill: "both", ...options })
    moves.push(animation)
    return animation
  }
  const later = (ms, step) => timers.push(window.setTimeout(step, ms))

  const finish = () => {
    if (done) return
    done = true
    timers.forEach((timer) => window.clearTimeout(timer))
    moves.forEach((animation) => animation.cancel())
    dust?.remove()
    lines?.remove()
    root.classList.remove("is-landing-camp", "is-landing-done")
    window.removeEventListener("pointerdown", skip, true)
    document.removeEventListener("visibilitychange", finish)
  }

  // The tap that skips must not also press what lies under the finger.
  const skip = (event) => {
    event.preventDefault()
    event.stopPropagation()
    const swallow = (click) => {
      click.preventDefault()
      click.stopPropagation()
    }
    window.addEventListener("click", swallow, { capture: true, once: true })
    window.setTimeout(() => window.removeEventListener("click", swallow, true), 400)
    finish()
  }

  root.classList.add("is-landing-camp")
  move(tent, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })
  move(sign, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })
  const card = root.querySelector("#trail-dock")
  if (card) move(card, [ { transform: "translateY(130%)" }, { transform: "translateY(130%)" } ], { duration: 1 })
  document.addEventListener("visibilitychange", finish)

  later(wait, () => {
    window.addEventListener("pointerdown", skip, true)
    const place = cameraPlace(scroll, world, camp)
    const camera = [ { transform: "none" }, { transform: place.transform } ]
    move(world, camera, { duration: CAMERA_MS, easing: GLIDE })
    // The signs stay readable, not giant.
    const signs = [ ...root.querySelectorAll(".lp-trail-camp__caption") ]
    signs.forEach((one) => move(one, [ { scale: "1" }, { scale: String(1.15 / ZOOM) } ], { duration: CAMERA_MS, easing: GLIDE }))

    later(CAMERA_MS + 60, () => {
      sound("camp_fall")
      lines = extra("lp-camp-lines", "iiii")
      tent.append(lines)
      move(tent, [
        { opacity: 1, transform: `translateY(-${place.fall}px)` },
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
        dust = kickDust(camp, move)

        later(SIGN_AFTER_MS, () => {
          sound("camp_sign")
          move(sign, [
            { opacity: 1, scale: "0" },
            { opacity: 1, scale: String(1.15 / ZOOM) }
          ], { duration: SIGN_MS, easing: POP })

          later(SIGN_MS + LOOK_MS, () => {
            // The story is told: from here a tap is a normal tap again.
            window.removeEventListener("pointerdown", skip, true)
            if (card) move(card, [ { transform: "translateY(130%)" }, { transform: "none" } ], { duration: CARD_MS, easing: "ease-out" })
            signs.forEach((one) => move(one, [ { opacity: 1, scale: String(1.15 / ZOOM) }, { opacity: 1, scale: "1" } ], { duration: CAMERA_MS, easing: GLIDE }))
            root.classList.add("is-landing-done")
            move(world, [ ...camera ].reverse(), { duration: CAMERA_MS, easing: GLIDE })
            later(CAMERA_MS, finish)
          })
        })
      })
    })
  })

  return { finish }
}

// Where the world has to go so that the tent stands in the middle and no edge of the photo shows.
function cameraPlace(scroll, world, camp) {
  const view = scroll.getBoundingClientRect()
  const nav = document.querySelector(".lp-dash-nav")?.getBoundingClientRect()
  const bottom = nav?.height ? Math.min(view.bottom, nav.top) : view.bottom
  const map = world.getBoundingClientRect()
  const spot = camp.getBoundingClientRect()
  const tentX = spot.left + spot.width / 2 - map.left
  const tentY = spot.bottom - map.top
  const hold = (value, low, high) => Math.min(high, Math.max(low, value))

  const x = hold(view.left + view.width / 2 - map.left - tentX * ZOOM, view.right - map.left - map.width * ZOOM, view.left - map.left)
  const y = hold(view.top + (bottom - view.top) * 0.48 - map.top - tentY * ZOOM, bottom - map.top - map.height * ZOOM, view.top - map.top)
  // From above the screen, counted in the size of the map before the camera came closer.
  const fall = Math.round((map.top + y + tentY * ZOOM - view.top) / ZOOM) + 20

  return { transform: `translate(${Math.round(x)}px, ${Math.round(y)}px) scale(${ZOOM})`, fall }
}

// A small picture made of empty tags, "iib" = <i><i><b>, that only the eye needs.
function extra(className, tags) {
  const box = document.createElement("span")
  box.className = className
  box.setAttribute("aria-hidden", "true")
  box.append(...[ ...tags ].map((tag) => document.createElement(tag)))
  return box
}

function kickDust(camp, move) {
  const dust = extra("lp-camp-dust", "iiiiiib")
  const ways = [ [ -31, -6, 1.5 ], [ -21, 0, 1.2 ], [ -12, -5, 0.9 ], [ 12, -5, 0.9 ], [ 21, 0, 1.2 ], [ 31, -6, 1.5 ] ]
  ways.forEach(([ x, y, size ], index) => {
    move(dust.children[index], [
      { opacity: 1, transform: `translate(${x * 0.45}px, 0) scale(0.6)` },
      { opacity: 0.95, transform: `translate(${x * 0.8}px, ${y * 0.5}px) scale(${size * 0.85})`, offset: 0.35 },
      { opacity: 0, transform: `translate(${x}px, ${y}px) scale(${size})` }
    ], { duration: 700, easing: "ease-out" })
  })
  move(dust.lastChild, [ { opacity: 0.8, transform: "scale(0.35)" }, { opacity: 0, transform: "scale(1.5)" } ], { duration: 460, easing: "ease-out" })
  camp.append(dust)
  return dust
}
