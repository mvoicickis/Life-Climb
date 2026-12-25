import { extra } from "lib/camp_scene"

// A star flies to a tent and in through its door, with a few small ones behind it.
// "over" is the point that bends the way. All points are pixels from the middle of the tent's foot.
export const STAR_MS = 600
const STEPS = 14

export function doorOf(size) {
  return [ 2, -size * 0.4 ]
}

export function flyStar({ camp, move, prop }, { from, over, door, big = 1 }) {
  ;[ 1, 0.5, 0.35, 0.25 ].forEach((scale, index) => {
    const star = prop(extra("lp-camp-spark", index ? "b" : "ib"), camp)
    move(star, way({ from, over, door, scale: scale * big }), { duration: STAR_MS, delay: index * 45, easing: "ease-in-out" })
  })
}

function way({ from, over, door, scale }) {
  return Array.from({ length: STEPS + 1 }, (_, step) => {
    const t = step / STEPS
    const at = (axis) => ((1 - t) ** 2 * from[axis] + 2 * t * (1 - t) * over[axis] + t ** 2 * door[axis]).toFixed(1)
    return {
      opacity: step === 0 || step === STEPS ? 0 : 1,
      transform: `translate(${at(0)}px, ${at(1)}px) scale(${scale})`
    }
  })
}

// Little stars jump out of the tent.
export function burst({ camp, move, prop }, door, size) {
  const stars = prop(extra("lp-camp-spark is-burst", "bbbbbbbbbbbb"), camp)
  ;[ ...stars.children ].forEach((star, index) => {
    const turn = (index / stars.children.length) * Math.PI * 2
    const at = (far) => `translate(${(Math.cos(turn) * far + door[0]).toFixed(1)}px, ${(Math.sin(turn) * far + door[1]).toFixed(1)}px)`
    move(star, [
      { opacity: 1, transform: `${at(size * 0.2)} scale(0.5)` },
      { opacity: 1, transform: `${at(size * 0.65)} scale(0.45)`, offset: 0.45 },
      { opacity: 0, transform: `${at(size)} scale(0.2)` }
    ], { duration: 520, easing: "ease-out" })
  })
}
