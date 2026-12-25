import { prefersReducedMotion } from "lib/lp_feedback"

// One short film on the mountain: the camera comes closer to a tent, something happens, it goes back.
// lib/camp_landing (a new tent falls), lib/camp_light (its light goes on), lib/camp_packing and lib/camp_finish play in it.
export const CAMERA_MS = 800
const ZOOM = 2.05
const SIGN_SCALE = String(1.15 / ZOOM)
const GLIDE = "cubic-bezier(0.65, 0, 0.35, 1)"

// Returns null when this camp has no tent on the mountain, { still: true } when nothing may move.
export function openScene(root, campId) {
  const camp = root.querySelector(`#trail-camp-${campId}`)
  const world = root.querySelector(".lp-trail__world")
  const scroll = root.querySelector(".lp-trail__scroll")
  if (!camp || !world || !scroll) return null
  if (prefersReducedMotion() || document.hidden) return { still: true, over: Promise.resolve(), finish() {} }

  const moves = []
  const timers = []
  const props = []
  let camera = null
  let done = false
  let tellOver = null
  const over = new Promise((resolve) => { tellOver = resolve })

  const move = (element, frames, options) => {
    const animation = element.animate(frames, { fill: "both", ...options })
    moves.push(animation)
    return animation
  }
  const later = (ms, step) => timers.push(window.setTimeout(step, ms))
  // Something that is only there for this film.
  const prop = (element, place) => {
    place.append(element)
    props.push(element)
    return element
  }
  // The signs stay readable, not giant.
  const signs = [ ...root.querySelectorAll(".lp-trail-camp__caption") ]

  const finish = () => {
    if (done) return
    done = true
    timers.forEach((timer) => window.clearTimeout(timer))
    moves.forEach((animation) => animation.cancel())
    props.forEach((element) => element.remove())
    root.classList.remove("is-landing-camp", "is-landing-done")
    camp.classList.remove("is-in-scene")
    window.removeEventListener("pointerdown", skip, true)
    document.removeEventListener("visibilitychange", finish)
    tellOver()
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

  // Returns how far above the tent the top of the screen is.
  const comeCloser = () => {
    window.addEventListener("pointerdown", skip, true)
    const place = cameraPlace(scroll, world, camp)
    camera = [ { transform: "none" }, { transform: place.transform } ]
    move(world, camera, { duration: CAMERA_MS, easing: GLIDE })
    signs.forEach((one) => move(one, [ { scale: "1" }, { scale: SIGN_SCALE } ], { duration: CAMERA_MS, easing: GLIDE }))
    return place.fall
  }

  // The story is told: from here a tap is a normal tap again. stay: how long the last thing still needs.
  const goBack = ({ stay = 0 } = {}) => {
    window.removeEventListener("pointerdown", skip, true)
    signs.forEach((one) => move(one, [ { opacity: 1, scale: SIGN_SCALE }, { opacity: 1, scale: "1" } ], { duration: CAMERA_MS, easing: GLIDE }))
    root.classList.add("is-landing-done")
    move(world, [ ...camera ].reverse(), { duration: CAMERA_MS, easing: GLIDE })
    later(CAMERA_MS + stay, finish)
  }

  root.classList.add("is-landing-camp")
  camp.classList.add("is-in-scene")
  document.addEventListener("visibilitychange", finish)

  return { camp, move, later, prop, comeCloser, goBack, finish, over, signScale: SIGN_SCALE }
}

// A small picture made of empty tags, "iib" = <i><i><b>, that only the eye needs.
export function extra(className, tags) {
  const box = document.createElement("span")
  box.className = className
  box.setAttribute("aria-hidden", "true")
  box.append(...[ ...tags ].map((tag) => document.createElement(tag)))
  return box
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
