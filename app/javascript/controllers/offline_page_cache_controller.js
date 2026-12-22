import { Controller } from "@hotwired/stimulus"
import {
  clearOfflinePageCache,
  clearOfflinePageCacheUserBinding,
  bindOfflinePageCacheForUser,
  saveNoInternetPageForUser,
  withOfflinePageCacheClearTimeout
} from "offline_page_cache"
import { isNoInternetPage, isSavedOfflinePage } from "lib/no_internet"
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

export default class extends Controller {
  static targets = [ "banner", "saved", "back" ]

  connect() {
    const userMeta = document.querySelector('meta[name="lp-user-id"]')
    if (userMeta?.content) this.prepareOfflinePages(userMeta.content)

    this.showSnapshotBannerIfNeeded()
    this.showYouAreBackIfNeeded()

    if (shouldWatchSavedPage()) {
      startInternetWatch({
        canOpen: () => !pageHasTypedTextOrOpenSheet(),
        checkAfterNote: true
      })
    }
  }

  disconnect() {
    stopInternetWatch()
    window.clearTimeout(this.backHideTimer)
    window.clearTimeout(this.backFadeTimer)
  }

  async prepareOfflinePages(userId) {
    await bindOfflinePageCacheForUser(userId)
    await saveNoInternetPageForUser(userId)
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
    this.bannerTarget.classList.remove("is-youre-back", "is-fading")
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
