// Turns the "Your camps" list into the groups the server saves (one group = one step of the climb).
// rows: open camps in the order on screen, [{ id, stage, moved }].
// finished: finished camps, [{ id, stage, position }]. They keep their step and are never lost.
// A camp that was dragged becomes its own step. Camps that shared a step and were not dragged stay together.
export function campOrderGroups(rows, finished = []) {
  const finishedIds = new Set(finished.map((camp) => camp.id))
  const seen = new Set()
  const open = rows.filter(({ id }) => {
    if (!id || finishedIds.has(id) || seen.has(id)) return false
    seen.add(id)
    return true
  })

  const steps = []
  open.forEach(({ id, stage, moved }) => {
    const last = steps[steps.length - 1]
    if (last && !moved && !last.moved && last.stage === stage) {
      last.ids.push(id)
    } else {
      steps.push({ stage, moved: Boolean(moved), ids: [id] })
    }
  })

  const finishedByStage = new Map()
  ;[...finished]
    .sort((a, b) => a.stage - b.stage || a.position - b.position || Number(a.id) - Number(b.id))
    .forEach(({ id, stage }) => {
      if (!finishedByStage.has(stage)) finishedByStage.set(stage, [])
      finishedByStage.get(stage).push(id)
    })

  const before = []
  finishedByStage.forEach((ids, stage) => {
    const mates = steps.find((step) => !step.moved && step.stage === stage)
    if (mates) {
      mates.ids.unshift(...ids)
      return
    }

    const done = { stage, moved: false, ids }
    if (open.every((camp) => camp.stage > stage)) {
      before.push(done)
      return
    }

    const next = steps.findIndex((step) => !step.moved && step.stage > stage)
    if (next === -1) steps.push(done)
    else steps.splice(next, 0, done)
  })

  return [...before, ...steps].map((step) => ({ camp_ids: step.ids }))
}
