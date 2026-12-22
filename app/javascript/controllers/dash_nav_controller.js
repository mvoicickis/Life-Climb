import { Controller } from "@hotwired/stimulus"
import { isHotwireNativeAndroid } from "push_subscription"

const TAB_LINK = "a.lp-dash-nav__link"
const RESTORE_MS = 500
// Android snapshots the page as the visit starts; 120 ms lets the lit tab land in that picture.
const ANDROID_VISIT_HOLD_MS = 120

let holdTimer = null
let holdHref = null
let holdAction = null
let holdWaiting = false
let holdListenersBound = false

function bindHoldListeners() {
  if (holdListenersBound) return
  holdListenersBound = true
  document.addEventListener("turbo:before-visit", cancelHeldVisitOnOtherVisit)
  document.addEventListener("turbo:visit", cancelHeldVisitOnOtherVisit)
}

function clearHeldVisit() {
  holdWaiting = false
  holdHref = null
  holdAction = null
  if (holdTimer == null) return
  window.clearTimeout(holdTimer)
  holdTimer = null
}

function cancelHeldVisitOnOtherVisit() {
  if (!holdWaiting) return
  clearHeldVisit()
}

function startHeldVisit() {
  if (!holdWaiting || !holdHref) return
  const href = holdHref
  const action = holdAction
  holdWaiting = false
  holdTimer = null
  holdHref = null
  holdAction = null
  if (window.Turbo?.visit) {
    window.Turbo.visit(href, action ? { action } : {})
  } else {
    window.location.href = href
  }
}

function scheduleHeldVisit(link) {
  bindHoldListeners()
  clearHeldVisit()
  holdWaiting = true
  holdHref = link.href
  holdAction = link.getAttribute("data-turbo-action")
  holdTimer = window.setTimeout(startHeldVisit, ANDROID_VISIT_HOLD_MS)
}

// Lights the tapped bottom tab on pointerdown so the Android still-picture
// already shows the new tab. Pressable still owns the buzz.
export default class extends Controller {
  connect() {
    this.lightTabForNoInternetAddress()
    this.original = this.element.querySelector(`${TAB_LINK}.is-active`)
    this.pendingVisit = false
    this.restoreTimer = null
    this.boundBeforeCache = this.restoreOriginal.bind(this)
    this.boundPageShow = this.onPageShow.bind(this)
    this.boundFetchError = this.onFetchError.bind(this)
    document.addEventListener("turbo:before-cache", this.boundBeforeCache)
    window.addEventListener("pageshow", this.boundPageShow)
    document.addEventListener("turbo:fetch-request-error", this.boundFetchError)
  }

  disconnect() {
    this.clearRestoreTimer()
    document.removeEventListener("turbo:before-cache", this.boundBeforeCache)
    window.removeEventListener("pageshow", this.boundPageShow)
    document.removeEventListener("turbo:fetch-request-error", this.boundFetchError)
  }

  down(event) {
    if (!this.isPrimaryPointer(event)) return
    const link = this.tabLink(event)
    if (!link) return
    this.clearRestoreTimer()
    this.light(link)
  }

  up(event) {
    if (!this.isPrimaryPointer(event)) return
    this.clearRestoreTimer()
    this.restoreTimer = window.setTimeout(() => {
      this.restoreTimer = null
      this.pendingVisit = false
      this.restoreOriginal()
    }, RESTORE_MS)
  }

  cancel() {
    this.clearRestoreTimer()
    this.pendingVisit = false
    this.restoreOriginal()
  }

  click(event) {
    this.clearRestoreTimer()
    if (this.isModifiedClick(event)) {
      this.pendingVisit = false
      this.restoreOriginal()
      return
    }
    const link = this.tabLink(event)
    if (link) this.light(link)
    this.pendingVisit = true
    if (!this.shouldHoldVisit(event, link)) return
    event.preventDefault()
    scheduleHeldVisit(link)
  }

  shouldHoldVisit(event, link) {
    if (!link) return false
    if (event.defaultPrevented) return false
    if (event.altKey) return false
    if (!isHotwireNativeAndroid()) return false
    if (link.closest("[data-turbo='false']")) return false
    return true
  }

  onPageShow(event) {
    if (event.persisted) this.restoreOriginal()
  }

  onFetchError() {
    if (!this.pendingVisit) return
    this.pendingVisit = false
    this.restoreOriginal()
  }

  restoreOriginal() {
    this.clearRestoreTimer()
    this.links().forEach((link) => {
      link.classList.toggle("is-active", link === this.original)
    })
  }

  light(link) {
    this.links().forEach((other) => {
      other.classList.toggle("is-active", other === link)
    })
  }

  links() {
    return Array.from(this.element.querySelectorAll(TAB_LINK))
  }

  // The no-internet fallback is shown at many addresses. Pick the lit tab
  // from the address before we remember it, whichever controller connects first.
  lightTabForNoInternetAddress() {
    if (!this.element.closest("[data-no-internet-page]")) return

    const path = window.location.pathname
    let tab = "today"
    if (path === "/settings" || path.startsWith("/settings/")) tab = "you"
    else if (path === "/life_points" || path.startsWith("/life_points/")) tab = "journey"
    else if (path.startsWith("/life_journeys/")) tab = "mountain"

    this.links().forEach((link) => {
      link.classList.remove("is-active")
    })
    this.element.querySelector(`.lp-dash-nav__link--${tab}`)?.classList.add("is-active")
  }

  tabLink(event) {
    const fromCurrent = event.currentTarget?.closest?.(TAB_LINK)
    const fromTarget = event.target?.closest?.(TAB_LINK)
    const link = fromCurrent || fromTarget
    if (!link || !this.element.contains(link)) return null
    return link
  }

  isPrimaryPointer(event) {
    if (event.isPrimary === false) return false
    if (typeof event.button === "number" && event.button !== 0) return false
    return true
  }

  isModifiedClick(event) {
    return event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey
  }

  clearRestoreTimer() {
    if (this.restoreTimer == null) return
    window.clearTimeout(this.restoreTimer)
    this.restoreTimer = null
  }
}
