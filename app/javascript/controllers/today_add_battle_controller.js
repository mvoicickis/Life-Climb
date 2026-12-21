import { Controller } from "@hotwired/stimulus"
import {
  enqueueTodayWin,
  todayWinUndoFinished,
  todayWinUndoQueued
} from "lib/today_win_queue"
import { armTodayGhostClickGuard } from "lib/today_ghost_click_guard"

// Photo Today — inline add row. Collapsed label expands to field + ADD.
const CIRCLE_WIN_LOCK_MS = 700

export default class extends Controller {
  static targets = ["field", "submit", "fail", "expand", "composer"]
  static values = {
    url: String,
    notSaved: { type: String, default: "Not saved. Tap to try again." },
    allClear: { type: Boolean, default: false }
  }

  connect() {
    this.saving = false
    this._onDocPointer = this.onDocPointer.bind(this)
    this._onDocClick = this.onDocClick.bind(this)
    this._onDocSubmit = this.onDocSubmit.bind(this)
    document.addEventListener("pointerdown", this._onDocPointer, true)
    document.addEventListener("click", this._onDocClick, true)
    document.addEventListener("submit", this._onDocSubmit, true)
    if (this.hasFieldTarget) {
      this.grow()
      this.sync()
    }
  }

  disconnect() {
    document.removeEventListener("pointerdown", this._onDocPointer, true)
    document.removeEventListener("click", this._onDocClick, true)
    document.removeEventListener("submit", this._onDocSubmit, true)
    window.clearTimeout(this._circleWinTimer)
  }

  expand(event) {
    event?.preventDefault()
    if (this.hasExpandTarget) this.expandTarget.hidden = true
    if (this.hasComposerTarget) {
      this.composerTarget.hidden = false
      this.composerTarget.removeAttribute("hidden")
    }
    window.requestAnimationFrame(() => {
      this.fieldTarget?.focus()
      this.grow()
      this.sync()
    })
  }

  collapse() {
    if (this.saving) return
    if (this.element.classList.contains("is-empty-attract")) return
    if (this.hasFieldTarget && this.fieldTarget.value.trim().length > 0) return
    if (this.hasComposerTarget) {
      this.composerTarget.hidden = true
      this.composerTarget.setAttribute("hidden", "")
    }
    if (this.hasExpandTarget) {
      this.expandTarget.hidden = false
      this.expandTarget.removeAttribute("hidden")
    }
    if (this.hasFieldTarget) this.fieldTarget.value = ""
    this.hideFail()
    this.sync()
  }

  blurField() {
    // Defer so a tap on ADD still registers before collapse.
    window.setTimeout(() => {
      if (!this.element.contains(document.activeElement)) this.collapse()
    }, 0)
  }

  onDocPointer(event) {
    if (!this.isOpen()) return
    if (this.element.contains(event.target)) return

    const circleForm = this.openBattleCircleForm(event.target)
    if (circleForm) {
      // Keyboard close resizes the page and drops the later click. Win now.
      event.preventDefault()
      this.dismissComposerForCircleWin()
      armTodayGhostClickGuard()
      this.submitOpenBattleCircle(circleForm)
      return
    }

    this.collapse()
  }

  onDocClick(event) {
    if (!this.circleWinLocked(event.target)) return
    event.preventDefault()
    event.stopPropagation()
  }

  onDocSubmit(event) {
    const form = event.target
    if (!(form instanceof HTMLFormElement)) return
    if (form.dataset.lpCircleWinLock !== "1") return
    // requestSubmit() has no submitter; a leftover tap click does.
    if (!event.submitter) return
    event.preventDefault()
    event.stopImmediatePropagation()
  }

  dismissComposerForCircleWin() {
    if (this.hasFieldTarget) this.fieldTarget.blur()
    this.collapse()
  }

  openBattleCircleForm(target) {
    if (!(target instanceof Element)) return null

    const button = target.closest("button")
    if (!button) return null

    const form = button.closest("form.lp-today-v2-row__check-form")
    if (!form) return null

    const row = form.closest(".lp-today-v2-row")
    if (!row) return null
    if (row.dataset.undoLocked === "1") return null
    if (row.dataset.winInFlight === "1") return null
    if (row.classList.contains("is-struck")) return null
    if (row.classList.contains("is-pending-won")) return null
    if (row.classList.contains("is-won-row")) return null

    const method = (
      form.querySelector("input[name='_method']")?.value ||
      form.getAttribute("method") ||
      "post"
    ).toLowerCase()
    if (method !== "post") return null

    return form
  }

  submitOpenBattleCircle(form) {
    if (form.dataset.lpCircleWinLock === "1") return

    this.lockCircleWin(form)
    if (typeof form.requestSubmit === "function") {
      form.requestSubmit()
    } else {
      form.submit()
    }
  }

  lockCircleWin(form) {
    form.dataset.lpCircleWinLock = "1"
    this._circleWinForm = form
    window.clearTimeout(this._circleWinTimer)
    this._circleWinTimer = window.setTimeout(() => {
      this.unlockCircleWin(form)
    }, CIRCLE_WIN_LOCK_MS)
  }

  unlockCircleWin(form) {
    if (form?.dataset) delete form.dataset.lpCircleWinLock
    if (this._circleWinForm === form) this._circleWinForm = null
  }

  circleWinLocked(target) {
    if (!(target instanceof Element)) return false
    const form = target.closest("form.lp-today-v2-row__check-form")
    return form?.dataset?.lpCircleWinLock === "1"
  }

  isOpen() {
    return this.hasComposerTarget && !this.composerTarget.hidden
  }

  sync() {
    if (!this.hasFieldTarget || !this.hasSubmitTarget) return
    const hasText = this.fieldTarget.value.trim().length > 0
    const ready = hasText || this.allClearValue
    const disabled = this.saving || (!hasText && !this.allClearValue)
    this.submitTarget.classList.toggle("is-ready", ready)
    this.submitTarget.classList.toggle("is-muted", !ready)
    this.submitTarget.disabled = disabled
    this.grow()
  }

  grow() {
    if (!this.hasFieldTarget) return
    const field = this.fieldTarget
    field.style.height = "auto"
    const max = parseFloat(getComputedStyle(field).maxHeight) || 140
    field.style.height = `${Math.min(field.scrollHeight, max)}px`
  }

  keydown(event) {
    if (event.key === "Escape") {
      event.preventDefault()
      if (this.hasFieldTarget) this.fieldTarget.value = ""
      this.collapse()
      return
    }
    if (event.key !== "Enter" || event.shiftKey) return
    event.preventDefault()
    this.save()
  }

  retry(event) {
    event.preventDefault()
    this.save()
  }

  async save() {
    if (this.saving) return
    if (!this.hasFieldTarget) return

    const title = this.fieldTarget.value.trim()
    if (!title) {
      this.fieldTarget.focus()
      return
    }

    this.saving = true
    this.hideFail()
    this.sync()

    const token = document.querySelector("meta[name='csrf-token']")?.content
    const body = new URLSearchParams()
    body.set("title", title)
    body.set("authenticity_token", token || "")
    const queuedAtSubmit = todayWinUndoQueued()
    const finishedAtSubmit = todayWinUndoFinished()

    enqueueTodayWin({
      kind: "add",
      url: this.urlValue,
      method: "POST",
      body,
      onSuccess: () => {
        this.saving = false
        if (this.hasSubmitTarget) this.sync()
        window.requestAnimationFrame(() => {
          if (this.winUndoSinceAdd(queuedAtSubmit, finishedAtSubmit)) return
          const host = document.querySelector("#today-battlefield-add-host [data-controller~='today-add-battle']")
          const expandBtn = host?.querySelector("[data-today-add-battle-target='expand']")
          expandBtn?.click()
        })
      },
      onFailure: () => {
        this.saving = false
        this.showFail()
        this.fieldTarget?.focus()
        if (this.hasSubmitTarget) this.sync()
      },
      onAbort: () => {
        this.saving = false
        if (this.hasSubmitTarget) this.sync()
      }
    })
  }

  winUndoSinceAdd(queuedAtSubmit, finishedAtSubmit) {
    if (todayWinUndoQueued() !== queuedAtSubmit) return true
    // A finish only blocks reopen when a win/undo was also queued after this add.
    return todayWinUndoFinished() !== finishedAtSubmit &&
      todayWinUndoQueued() !== queuedAtSubmit
  }

  showFail() {
    if (!this.hasFailTarget) return
    this.failTarget.hidden = false
    this.failTarget.removeAttribute("hidden")
  }

  hideFail() {
    if (!this.hasFailTarget) return
    this.failTarget.hidden = true
    this.failTarget.setAttribute("hidden", "")
  }
}
