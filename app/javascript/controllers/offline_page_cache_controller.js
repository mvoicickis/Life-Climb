import { Controller } from "@hotwired/stimulus"
import {
  clearOfflinePageCache,
  clearOfflinePageCacheUserBinding,
  bindOfflinePageCacheForUser,
  saveNoInternetPageForUser,
  withOfflinePageCacheClearTimeout
} from "offline_page_cache"
import { hasNoInternet, isNoInternetPage, isSavedOfflinePage } from "lib/no_internet"
import {
  clearInternetBackMark,
  internetBackMarkIsFresh,
  pageHasTypedTextOrOpenSheet,
  shouldWatchSavedPage,
  startInternetWatch,
  stopInternetWatch
} from "lib/internet_check"
import { prefersReducedMotion } from "lib/lp_feedback"

const BACK_SHOW_MS = 2000
const BACK_FADE_MS = 320
const TRY_NOTE_MS = 3000

export default class extends Controller {
  static targets = [ "banner", "saved", "savedText", "back" ]

  connect() {
    const userMeta = document.querySelector('meta[name="lp-user-id"]')
    if (userMeta?.content) this.prepareOfflinePages(userMeta.content)

    this.showSnapshotBannerIfNeeded()
    this.showYouAreBackIfNeeded()
    this.startNoInternetGuard()

    if (shouldWatchSavedPage()) {
      startInternetWatch({
        canOpen: () => !pageHasTypedTextOrOpenSheet(),
        checkAfterNote: true
      })
    }

    this.boundShortNote = (event) => {
      const message = event.detail?.message
      if (message) this.showTryAgainNote(message)
    }
    window.addEventListener("lp:short-note", this.boundShortNote)
  }

  disconnect() {
    this.stopNoInternetGuard()
    if (this.boundShortNote) {
      window.removeEventListener("lp:short-note", this.boundShortNote)
      this.boundShortNote = null
    }
    stopInternetWatch()
    window.clearTimeout(this.backHideTimer)
    window.clearTimeout(this.backFadeTimer)
    window.clearTimeout(this.tryNoteTimer)
  }

  async prepareOfflinePages(userId) {
    await bindOfflinePageCacheForUser(userId)
    await saveNoInternetPageForUser(userId)
  }

  startNoInternetGuard() {
    this.stopNoInternetGuard()
    this.boundGuardSubmit = (event) => this.guardOfflineSubmit(event)
    this.boundGuardClick = (event) => this.guardOfflineMonthNav(event)
    document.addEventListener("submit", this.boundGuardSubmit, true)
    document.addEventListener("click", this.boundGuardClick, true)
    this.boundResetPill = () => this.resetPillBeforeCache()
    document.addEventListener("turbo:before-cache", this.boundResetPill)
  }

  stopNoInternetGuard() {
    if (this.boundGuardSubmit) {
      document.removeEventListener("submit", this.boundGuardSubmit, true)
    }
    if (this.boundGuardClick) {
      document.removeEventListener("click", this.boundGuardClick, true)
    }
    if (this.boundResetPill) {
      document.removeEventListener("turbo:before-cache", this.boundResetPill)
    }
    this.boundGuardSubmit = null
    this.boundGuardClick = null
    this.boundResetPill = null
  }

  // Turbo keeps a copy of Stats and You. The copy must not hold a short message.
  resetPillBeforeCache() {
    window.clearTimeout(this.backHideTimer)
    window.clearTimeout(this.backFadeTimer)
    window.clearTimeout(this.tryNoteTimer)
    if (this.tryNoteOriginal != null) this.restoreTryAgainNote()
    if (!isSavedOfflinePage()) this.hideYouAreBack()
  }

  guardOfflineSubmit(event) {
    if (!hasNoInternet()) return

    const form = event.target
    if (!(form instanceof HTMLFormElement)) return
    if (form.getAttribute("data-turbo") !== "false") return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.showTryAgainNote()
  }

  guardOfflineMonthNav(event) {
    if (!hasNoInternet()) return

    const link = event.target.closest?.("a.lp-stats-cal__nav")
    if (!link) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.showTryAgainNote()
  }

  showTryAgainNote(message) {
    const defaultMessage = document.querySelector('meta[name="lp-no-internet-try-note"]')?.content
    const text = message ?? defaultMessage
    if (!text || !this.hasBannerTarget) return

    if (isSavedOfflinePage()) {
      window.dispatchEvent(new Event("lp:no-internet-note"))
    }

    const banner = this.bannerTarget
    if (this.hasSavedTextTarget) {
      if (this.tryNoteOriginal == null) this.tryNoteOriginal = this.savedTextTarget.textContent
      this.savedTextTarget.textContent = text
    }

    banner.hidden = false
    banner.removeAttribute("hidden")
    banner.classList.add("is-short-note")
    banner.classList.remove("is-youre-back", "is-fading")
    if (this.hasSavedTarget) {
      this.savedTarget.hidden = false
      const icon = this.savedTarget.querySelector(".lp-offline-snapshot-banner__icon")
      if (icon) {
        if (hasNoInternet()) {
          icon.hidden = false
          icon.removeAttribute("hidden")
        } else {
          icon.hidden = true
          icon.setAttribute("hidden", "")
        }
      }
    }
    if (this.hasBackTarget) this.backTarget.hidden = true

    window.clearTimeout(this.tryNoteTimer)
    this.tryNoteTimer = window.setTimeout(() => {
      this.tryNoteTimer = null
      this.restoreTryAgainNote()
    }, TRY_NOTE_MS)
  }

  restoreTryAgainNote() {
    if (this.hasBannerTarget) {
      this.bannerTarget.classList.remove("is-short-note")
    }
    if (this.hasSavedTarget) {
      const icon = this.savedTarget.querySelector(".lp-offline-snapshot-banner__icon")
      if (icon) {
        icon.hidden = false
        icon.removeAttribute("hidden")
      }
    }
    if (this.hasSavedTextTarget && this.tryNoteOriginal != null) {
      this.savedTextTarget.textContent = this.tryNoteOriginal
    }
    this.tryNoteOriginal = null

    if (isSavedOfflinePage()) {
      this.showSnapshotBannerIfNeeded()
      return
    }

    if (!this.hasBannerTarget) return
    this.bannerTarget.hidden = true
    this.bannerTarget.setAttribute("hidden", "")
  }

  async clearBeforeSignOut(event) {
    const form = event.currentTarget
    if (form.dataset.cacheCleared === "1") {
      delete form.dataset.cacheCleared
      return
    }

    event.preventDefault()

    try {
      await withOfflinePageCacheClearTimeout(clearOfflinePageCache())
      clearOfflinePageCacheUserBinding()
    } catch (_error) {
      /* still sign out */
    }

    form.dataset.cacheCleared = "1"
    try {
      this.submitForm(form)
    } catch (_error) {
      delete form.dataset.cacheCleared
      form.submit()
    }
  }

  async clearBeforeRestart(event) {
    await this.clearBeforeSignOut(event)
  }

  showSnapshotBannerIfNeeded() {
    if (!this.hasBannerTarget) return
    if (!isSavedOfflinePage()) return

    this.bannerTarget.hidden = false
    this.bannerTarget.removeAttribute("hidden")
    this.bannerTarget.classList.remove("is-youre-back")
    if (this.hasSavedTarget) this.savedTarget.hidden = false
    if (this.hasBackTarget) this.backTarget.hidden = true
  }

  showYouAreBackIfNeeded() {
    if (!this.hasBannerTarget) return
    if (isSavedOfflinePage() || isNoInternetPage()) return
    if (!internetBackMarkIsFresh()) {
      clearInternetBackMark()
      return
    }

    clearInternetBackMark()
    this.bannerTarget.hidden = false
    this.bannerTarget.removeAttribute("hidden")
    this.bannerTarget.classList.add("is-youre-back")
    if (this.hasSavedTarget) this.savedTarget.hidden = true
    if (this.hasBackTarget) this.backTarget.hidden = false

    this.backHideTimer = window.setTimeout(() => {
      this.backHideTimer = null
      if (prefersReducedMotion()) {
        this.hideYouAreBack()
        return
      }
      this.bannerTarget.classList.add("is-fading")
      this.backFadeTimer = window.setTimeout(() => {
        this.backFadeTimer = null
        this.hideYouAreBack()
      }, BACK_FADE_MS)
    }, BACK_SHOW_MS)
  }

  hideYouAreBack() {
    if (!this.hasBannerTarget) return
    this.bannerTarget.classList.remove("is-youre-back", "is-fading", "is-short-note")
    this.bannerTarget.hidden = true
    this.bannerTarget.setAttribute("hidden", "")
    if (this.hasSavedTarget) this.savedTarget.hidden = false
    if (this.hasBackTarget) this.backTarget.hidden = true
  }

  submitForm(form) {
    if (typeof form.requestSubmit === "function") {
      form.requestSubmit()
    } else {
      form.submit()
    }
  }
}
