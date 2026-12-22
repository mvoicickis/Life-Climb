// Shared internet check for the no-internet page and a saved offline page.
// HEAD /up, no-store, 5 second limit, never two at once, 30 second hold after a visit.

import { isNoInternetPage, isSavedOfflinePage } from "lib/no_internet"

const CHECK_MS = 10000
const PING_MS = 5000
const VISIT_HOLD_MS = 30000
const BACK_MARK_KEY = "lpInternetBackAt"
const BACK_MARK_MAX_MS = 60000

let inflight = null
let abort = null
let holdUntil = 0
let holdTimer = null
let intervalTimer = null
let stopped = true
let watchCanOpen = null
let watchOnHoldEnd = null
let onOnline = null
let onVisibility = null
let onNote = null

export function visitHeld() {
  return holdUntil > Date.now()
}

function elementIsVisible(element) {
  if (!element) return false
  if (typeof element.checkVisibility === "function") {
    return element.checkVisibility({ visibilityProperty: true, opacityProperty: true })
  }
  return element.getClientRects().length > 0
}

function fieldHasTypedText(field) {
  if (!elementIsVisible(field)) return false
  if (field.isContentEditable) {
    return document.activeElement === field && String(field.textContent || "").trim().length > 0
  }
  return field.value !== field.defaultValue
}

function hasOpenWindow() {
  for (const dialog of document.querySelectorAll("dialog[open]")) {
    if (elementIsVisible(dialog)) return true
  }

  for (const modal of document.querySelectorAll('[role="dialog"], [aria-modal="true"]')) {
    if (modal.matches("dialog[open]")) continue
    if (elementIsVisible(modal)) return true
  }

  const trailSheet = document.querySelector(".lp-trail-sheet.is-open")
  if (trailSheet && elementIsVisible(trailSheet)) return true

  return false
}

export function pageHasTypedTextOrOpenSheet() {
  const fields = document.querySelectorAll("input, textarea, [contenteditable='true']")
  for (const field of fields) {
    if (field.disabled || field.readOnly) continue
    const type = (field.getAttribute("type") || "").toLowerCase()
    if ([ "hidden", "checkbox", "radio", "button", "submit", "reset", "file", "image" ].includes(type)) continue
    if (fieldHasTypedText(field)) return true
  }

  return hasOpenWindow()
}

export function markInternetBack() {
  try {
    window.sessionStorage.setItem(BACK_MARK_KEY, String(Date.now()))
  } catch (_error) {
    /* private mode */
  }
}

export function internetBackMarkIsFresh() {
  try {
    const raw = window.sessionStorage.getItem(BACK_MARK_KEY)
    const at = Number(raw)
    if (!raw || !Number.isFinite(at)) return false
    return Date.now() - at < BACK_MARK_MAX_MS
  } catch (_error) {
    return false
  }
}

export function clearInternetBackMark() {
  try {
    window.sessionStorage.removeItem(BACK_MARK_KEY)
  } catch (_error) {
    /* private mode */
  }
}

export async function checkAndOpen() {
  if (stopped || visitHeld()) return false
  if (inflight) return inflight

  inflight = runCheck()
  try {
    return await inflight
  } finally {
    inflight = null
  }
}

async function runCheck() {
  const ok = await ping()
  if (stopped || !ok) return false
  if (watchCanOpen && !watchCanOpen()) return false
  openCurrentAddress()
  return true
}

async function ping() {
  abort?.abort()
  abort = new AbortController()
  const timeout = window.setTimeout(() => abort?.abort(), PING_MS)
  try {
    const response = await fetch("/up", {
      method: "HEAD",
      cache: "no-store",
      signal: abort.signal
    })
    return response.ok
  } catch (_error) {
    return false
  } finally {
    window.clearTimeout(timeout)
  }
}

function openCurrentAddress() {
  const address = window.location.pathname === "/no-internet"
    ? new URL("/dashboard", window.location.origin).href
    : window.location.href

  markInternetBack()
  holdUntil = Date.now() + VISIT_HOLD_MS
  clearHoldTimer()
  holdTimer = window.setTimeout(() => {
    holdTimer = null
    holdUntil = 0
    if (stopped) return
    watchOnHoldEnd?.()
    checkAndOpen()
  }, VISIT_HOLD_MS)

  if (window.Turbo?.visit) {
    window.Turbo.visit(address, { action: "replace" })
  } else {
    window.location.replace(address)
  }
}

export function startInternetWatch({ canOpen, onHoldEnd, checkAfterNote } = {}) {
  stopInternetWatch()
  stopped = false
  watchCanOpen = canOpen || null
  watchOnHoldEnd = onHoldEnd || null

  onOnline = () => { checkAndOpen() }
  onVisibility = () => {
    if (document.visibilityState === "visible") checkAndOpen()
  }
  window.addEventListener("online", onOnline)
  document.addEventListener("visibilitychange", onVisibility)

  if (checkAfterNote) {
    onNote = () => { checkAndOpen() }
    window.addEventListener("lp:no-internet-note", onNote)
  }

  intervalTimer = window.setInterval(() => {
    if (document.visibilityState === "visible") checkAndOpen()
  }, CHECK_MS)
}

export function stopInternetWatch() {
  stopped = true
  watchCanOpen = null
  watchOnHoldEnd = null
  if (onOnline) window.removeEventListener("online", onOnline)
  if (onVisibility) document.removeEventListener("visibilitychange", onVisibility)
  if (onNote) window.removeEventListener("lp:no-internet-note", onNote)
  onOnline = null
  onVisibility = null
  onNote = null
  if (intervalTimer != null) {
    window.clearInterval(intervalTimer)
    intervalTimer = null
  }
  clearHoldTimer()
  holdUntil = 0
  abort?.abort()
  abort = null
  inflight = null
}

function clearHoldTimer() {
  if (holdTimer == null) return
  window.clearTimeout(holdTimer)
  holdTimer = null
}

export function shouldWatchSavedPage() {
  return isSavedOfflinePage() && !isNoInternetPage()
}

export { CHECK_MS, PING_MS, VISIT_HOLD_MS }
