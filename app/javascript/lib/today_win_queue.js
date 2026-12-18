// Today battle wins and undos go to the server one at a time, in tap order.
// Each request uses its own fetch so Turbo Drive cannot abort an earlier one.

const pending = []
let pumping = false

export function enqueueTodayWin(job) {
  pending.push(job)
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
  if (body instanceof FormData && !body.has("authenticity_token") && token) {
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
      job.onFailure?.()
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
    job.onFailure?.()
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
