import { CAMERA_MS, extra, openScene } from "lib/camp_scene"
import { hapticTap, sound } from "lib/lp_feedback"

// The first battle of a camp, like in the film: a small star flies up into the tent,
// little stars burst out and the light flickers on. A tap skips to the end.
const WAIT_MS = 200
const SPARK_MS = 600
const LIGHT_MS = 750
const LOOK_MS = 450

// Returns { finish }, or null when this camp has no tent on the mountain.
export function startLight(root, campId) {
  const scene = openScene(root, campId)
  if (!scene || scene.still) return scene

  const { camp, move, later, prop } = scene
  const light = camp.querySelector(".lp-trail-camp__light")
  if (!light) {
    scene.finish()
    return null
  }
  move(light, [ { opacity: 0 }, { opacity: 0 } ], { duration: 1 })

  later(WAIT_MS, () => {
    scene.comeCloser()

    later(CAMERA_MS, () => {
      sound("camp_spark")
      const size = light.offsetHeight
      const door = -size * 0.4
      ;[ 1, 0.5, 0.35, 0.25 ].forEach((scale, index) => {
        const star = prop(extra("lp-camp-spark", index ? "b" : "ib"), camp)
        move(star, sparkWay(door, scale), { duration: SPARK_MS, delay: index * 45, easing: "ease-in-out" })
      })

      later(SPARK_MS, () => {
        sound("camp_light")
        hapticTap()
        burst(scene, door, size)
        move(light, [ 0, 0.6, 0.2, 0.8, 0.5, 1 ].map((opacity) => ({ opacity })), { duration: LIGHT_MS, easing: "ease-out" })
        later(LIGHT_MS + LOOK_MS, scene.goBack)
      })
    })
  })

  return scene
}

// Up from below, around the right side of the tent and in through the door.
function sparkWay(door, scale) {
  const from = [ -6, 62 ]
  const over = [ 58, 8 ]
  const steps = 14
  return Array.from({ length: steps + 1 }, (_, step) => {
    const t = step / steps
    const at = (index, end) => (1 - t) ** 2 * from[index] + 2 * t * (1 - t) * over[index] + t ** 2 * end
    return {
      opacity: step === 0 || step === steps ? 0 : 1,
      transform: `translate(${at(0, 2).toFixed(1)}px, ${at(1, door).toFixed(1)}px) scale(${scale})`
    }
  })
}

function burst({ camp, move, prop }, door, size) {
  const stars = prop(extra("lp-camp-spark is-burst", "bbbbbbbbbbbb"), camp)
  ;[ ...stars.children ].forEach((star, index) => {
    const turn = (index / stars.children.length) * Math.PI * 2
    const at = (far) => `translate(${(Math.cos(turn) * far + 2).toFixed(1)}px, ${(Math.sin(turn) * far + door).toFixed(1)}px)`
    move(star, [
      { opacity: 1, transform: `${at(size * 0.2)} scale(0.5)` },
      { opacity: 1, transform: `${at(size * 0.65)} scale(0.45)`, offset: 0.45 },
      { opacity: 0, transform: `${at(size)} scale(0.2)` }
    ], { duration: 520, easing: "ease-out" })
  })
}
