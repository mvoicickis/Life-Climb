import { Controller } from "@hotwired/stimulus"
import { extra } from "lib/camp_scene"
import { STAR_MS, burst, doorOf, flyStar } from "lib/camp_star"
import { hapticTap, prefersReducedMotion, sound } from "lib/lp_feedback"

const SEEN_KEY = "lp-stars-seen"
const SEEN_MAX = 200
const WAIT_MS = 500
const GAP_MS = 380
const RING_MS = 450
const MOST_STARS = 6

// Every battle won since the climber last saw the mountain flies as a star into its tent,
// and the ring fills. Each win is shown once. It never stops a tap.
export default class extends Controller {
  connect() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    this._timers = []
    this._moves = []
    this._props = []
    this._onClosed = (event) => this.campClosed(event)
    this.element.addEventListener("trail-camp-sheet:closed", this._onClosed)
    // With a camp on top the stars wait until it closes.
    if (/[?&]open_(camp|base)=/.test(window.location.search)) return
    this.play({ wait: WAIT_MS })
  }

  disconnect() {
    if (!this._timers) return
    this.element.removeEventListener("trail-camp-sheet:closed", this._onClosed)
    this._timers.forEach((timer) => window.clearTimeout(timer))
    this.clean()
    this._timers = null
  }

  // The server says how a tent looks after a win, an undo, or a new battle.
  refresh(tent, { won, done, total, look }) {
    const seen = this.seen()
    const gone = keys(tent.dataset.won).filter((key) => !keys(won).includes(key))
    if (gone.length) this.remember(seen.filter((key) => !gone.includes(key)))

    Object.assign(tent.dataset, { won, done, total })
    tent._look = look
    this.play()
  }

  // The light of the first battle goes first.
  async campClosed(event) {
    await event.detail?.scene?.over
    if (this._timers) this.play()
  }

  play({ wait = 0 } = {}) {
    if (document.hidden || this.element.querySelector(".lp-trail-sheet.is-open")) return

    const still = prefersReducedMotion() || this.element.classList.contains("is-first-camp-reveal")
    const seen = this.seen()
    const flights = []
    this.element.querySelectorAll(".lp-trail-camp.is-map-tent[data-won]").forEach((tent) => {
      const fresh = keys(tent.dataset.won).filter((key) => !seen.includes(key))
      seen.push(...fresh)
      const stars = still ? 0 : Math.min(fresh.length, MOST_STARS - flights.length)
      this.dress(tent, { keepWords: stars > 0 })
      for (let star = 1; star <= stars; star += 1) flights.push({ tent, star, stars })
    })
    this.remember(seen)
    if (!flights.length) return

    const rings = new Map()
    flights.forEach((flight, index) => {
      if (!rings.has(flight.tent)) rings.set(flight.tent, this.holdRing(flight.tent, flight.stars))
      this.later(wait + index * GAP_MS, () => this.fly({ ...flight, index, ring: rings.get(flight.tent) }))
    })
    window.clearTimeout(this._cleaning)
    this._cleaning = this.later(wait + flights.length * GAP_MS + STAR_MS + 1200, () => this.clean())
  }

  // Ring and words from the server's answer. The words wait for the last star.
  dress(tent, { keepWords = false } = {}) {
    const look = tent._look
    if (!look) return

    const ring = tent.querySelector(".lp-trail-camp__ring")
    const newRing = look.querySelector(".lp-trail-camp__ring")
    if (ring && newRing) ring.replaceWith(newRing)
    if (keepWords) return

    tent._look = null
    tent.querySelector(".lp-trail-camp__status")?.remove()
    const words = look.querySelector(".lp-trail-camp__status")
    if (words) tent.querySelector(".lp-trail-camp__caption")?.append(words)
  }

  // The ring starts where it was before these wins.
  holdRing(tent, stars) {
    const line = tent.querySelector(".lp-trail-camp__ring-fg")
    const total = Number(tent.dataset.total)
    if (!line || !total) return null

    const length = Number.parseFloat(line.getAttribute("stroke-dasharray"))
    const done = Number(tent.dataset.done)
    const at = (star) => Math.max(0, length * (1 - Math.max(0, done - stars + star) / total))
    this.move(line, [ { strokeDashoffset: at(0) }, { strokeDashoffset: at(0) } ], { duration: 1 })
    return { line, at }
  }

  fly({ tent, star, stars, index, ring }) {
    if (!tent.isConnected) return

    const stage = { camp: tent, move: (...args) => this.move(...args), prop: (...args) => this.prop(...args) }
    tent.classList.add("is-in-scene")
    const picture = tent.querySelector(".lp-trail-camp__peg-visual")
    const size = tent.querySelector(".lp-trail-camp__tent").offsetHeight
    const door = doorOf(size)
    const from = this.startFrom(tent)
    flyStar(stage, { from, over: [ Math.max(from[0], 40), from[1] * 0.35 ], door, big: 1.7 })

    this.later(STAR_MS, () => {
      sound(`win_star_${Math.min(index + 1, 3)}`)
      hapticTap()
      burst(stage, door, size * 1.35)
      this.move(this.prop(extra("lp-camp-glow", ""), tent), [ { opacity: 0.9 }, { opacity: 0 } ], { duration: 700, easing: "ease-out" })
      this.move(picture, [ { scale: "1" }, { scale: "1.14", offset: 0.35 }, { scale: "1" } ], { duration: 380, easing: "ease-out" })
      if (ring) this.move(ring.line, [ { strokeDashoffset: ring.at(star - 1) }, { strokeDashoffset: ring.at(star) } ], { duration: RING_MS, easing: "ease-out" })
      if (star !== stars) return
      this.dress(tent)
      // Only the tent of the "Next" card stays bright.
      this.later(RING_MS + 150, () => tent.classList.remove("is-in-scene"))
    })
  }

  // The stars come from the circle on the "Next" card.
  startFrom(tent) {
    const foot = tent.getBoundingClientRect()
    const card = this.element.querySelector("#trail-dock")?.getBoundingClientRect()
    if (!card?.width) return [ 40, 160 ]

    return [ card.right - 40 - (foot.left + foot.width / 2), card.top + card.height / 2 - foot.bottom ]
  }

  move(element, frames, options) {
    const animation = element.animate(frames, { fill: "both", ...options })
    this._moves.push(animation)
    return animation
  }

  prop(element, place) {
    place.append(element)
    this._props.push(element)
    return element
  }

  later(ms, step) {
    const timer = window.setTimeout(step, ms)
    this._timers.push(timer)
    return timer
  }

  clean() {
    this._moves.forEach((animation) => animation.cancel())
    this._props.forEach((element) => element.remove())
    this.element.querySelectorAll(".lp-trail-camp.is-in-scene").forEach((tent) => tent.classList.remove("is-in-scene"))
    this._moves = []
    this._props = []
  }

  seen() {
    try {
      return JSON.parse(window.localStorage.getItem(SEEN_KEY)) || []
    } catch (_error) {
      return this._seen || []
    }
  }

  remember(list) {
    this._seen = list.slice(-SEEN_MAX)
    try {
      window.localStorage.setItem(SEEN_KEY, JSON.stringify(this._seen))
    } catch (_error) {
      // Private window: remembered until the page closes.
    }
  }
}

function keys(text) {
  return (text || "").split(" ").filter(Boolean)
}
