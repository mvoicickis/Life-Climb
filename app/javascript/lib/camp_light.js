import { CAMERA_MS, openScene } from "lib/camp_scene"
import { STAR_MS, burst, doorOf, flyStar } from "lib/camp_star"
import { hapticTap, sound } from "lib/lp_feedback"

// The first battle of a camp, like in the film: a small star flies up into the tent,
// little stars burst out and the light flickers on. A tap skips to the end.
const WAIT_MS = 200
const LIGHT_MS = 750
const LOOK_MS = 450

// Returns { finish }, or null when this camp has no tent on the mountain.
export function startLight(root, campId) {
  const scene = openScene(root, campId)
  if (!scene || scene.still) return scene

  const { camp, move, later } = scene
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
      const door = doorOf(size)
      // Up from below and around the right side of the tent.
      flyStar(scene, { from: [ -6, 62 ], over: [ 58, 8 ], door })

      later(STAR_MS, () => {
        sound("camp_light")
        hapticTap()
        burst(scene, door, size)
        move(light, [ 0, 0.6, 0.2, 0.8, 0.5, 1 ].map((opacity) => ({ opacity })), { duration: LIGHT_MS, easing: "ease-out" })
        later(LIGHT_MS + LOOK_MS, () => scene.goBack())
      })
    })
  })

  return scene
}
