// Today battle wins, undos, and add-battle posts go to the server one at a
// time, in tap order. Each request uses its own fetch so Turbo Drive cannot
// abort an earlier one.

const pending = []
let pumping = false
let winUndoQueued = 0
let winUndoFinished = 0

function isAddJob(job) {
  return job?.kind === "add"
}

export function todayWinUndoQueued() {
  return winUndoQueued
}

export function todayWinUndoFinished() {
  return winUndoFinished
}

export function enqueueTodayWin(job) {
  pending.push(job)
  if (!isAddJob(job)) winUndoQueued += 1
  pumpTodayWins()
}

async function pumpTodayWins() {
  if (pumping) return
  pumping = true
  try {
    while (pending.length) {
      const job = pending.shift()
      await runTodayWin(job)
    }
  } finally {
    pumping = false
  }
}

async function runTodayWin(job) {
  const token = document.querySelector("meta[name='csrf-token']")?.content || ""
  const body = job.body
  if (body && typeof body.has === "function" && typeof body.set === "function" &&
      !body.has("authenticity_token") && token) {
    body.set("authenticity_token", token)
  }

  try {
    const response = await fetch(job.url, {
      method: job.method || "POST",
      headers: {
        Accept: "text/vnd.turbo-stream.html",
        "X-CSRF-Token": token
      },
      body,
      credentials: "same-origin"
    })

    if (!response.ok) {
      job.onFailure?.({ networkFailed: false })
      return
    }

    if (response.redirected) {
      if (window.Turbo?.visit) {
        window.Turbo.visit(response.url)
      } else {
        window.location.href = response.url
      }
      job.onSuccess?.()
      return
    }

    const html = await response.text()
    if (html.includes("<turbo-stream") && window.Turbo?.renderStreamMessage) {
      window.Turbo.renderStreamMessage(html)
    }
    job.onSuccess?.()
  } catch (error) {
    if (error?.name === "AbortError") {
      job.onAbort?.()
      return
    }
    job.onFailure?.({ networkFailed: true })
  } finally {
    if (!isAddJob(job)) winUndoFinished += 1
  }
}

export function snapshotTodayWinForm(form) {
  const body = new FormData(form)
  const spoofed = String(body.get("_method") || "").toUpperCase()
  return {
    url: form.action,
    method: spoofed || (form.getAttribute("method") || form.method || "POST").toUpperCase(),
    body
  }
}
