import { Controller } from "@hotwired/stimulus"

// Onboarding v3 battles step — add rows, flush typed text on submit, enable Done planning when a title is ready.
export default class extends Controller {
  static targets = ["list", "addInput", "submit", "form", "dock", "scroll"]
  static values = { max: { type: Number, default: 5 } }

  connect() {
    this._finishing = false
    this._viewportKeyboardInset = "0px"
    this._onViewport = () => this.syncKeyboardInset()
    this.bindDockViewport()
    this.refresh()
  }

  disconnect() {
    this.unbindDockViewport()
  }

  bindDockViewport() {
    if (!this.hasDockTarget) return

    window.visualViewport?.addEventListener("resize", this._onViewport)
    window.visualViewport?.addEventListener("scroll", this._onViewport)
    this._dockResizeObserver = new ResizeObserver(() => this.measureDockOffset())
    this._dockResizeObserver.observe(this.dockTarget)
    this.syncKeyboardInset()
    this.measureDockOffset()
  }

  unbindDockViewport() {
    window.visualViewport?.removeEventListener("resize", this._onViewport)
    window.visualViewport?.removeEventListener("scroll", this._onViewport)
    this._dockResizeObserver?.disconnect()
    this._dockResizeObserver = null
    this.element.style.setProperty("--lp-ob-keyboard-inset", "0px")
    if (this.hasScrollTarget) {
      this.scrollTarget.style.setProperty("--lp-ob-dock-offset", "0px")
    }
  }

  measureDockOffset() {
    if (!this.hasDockTarget || !this.hasScrollTarget) return

    const height = this.dockTarget.offsetHeight
    this.scrollTarget.style.setProperty("--lp-ob-dock-offset", `${height}px`)
  }

  syncKeyboardInset() {
    const viewport = window.visualViewport
    let inset = "0px"

    if (viewport) {
      const heightGap = window.innerHeight - viewport.height
      const keyboardOpen = heightGap > 120
      if (keyboardOpen) {
        const offset = Math.max(0, window.innerHeight - (viewport.height + viewport.offsetTop))
        inset = `${offset}px`
      }
    }

    if (this._viewportKeyboardInset === inset) return
    this._viewportKeyboardInset = inset
    this.element.style.setProperty("--lp-ob-keyboard-inset", inset)
  }

  add(event) {
    event.preventDefault()
    const title = this.addInputTarget.value.trim()
    if (!title) {
      this.addInputTarget.focus()
      return
    }

    if (this.hasBattleTitle(title)) {
      this.addInputTarget.value = ""
      this.addInputTarget.focus()
      this.refresh()
      return
    }

    if (this.battleRowCount() >= this.maxValue) {
      this.addInputTarget.focus()
      return
    }

    this.appendBattleRow(title)
    this.addInputTarget.value = ""
    this.addInputTarget.focus()
    this.refresh()
  }

  addFromEnter(event) {
    if (event.key !== "Enter") return
    event.preventDefault()
    this.add(event)
  }

  pendingAddText() {
    if (!this.hasAddInputTarget) return ""
    return this.addInputTarget.value.trim()
  }

  hasBattleTitle(title) {
    const key = title.trim().toLowerCase()
    if (!key) return false
    return this.battleTitleInputs().some((input) => input.value.trim().toLowerCase() === key)
  }

  flushPendingAddInput() {
    const trimmed = this.pendingAddText()
    if (!trimmed) return

    if (!this.hasBattleTitle(trimmed) && this.battleRowCount() < this.maxValue) {
      this.appendBattleRow(trimmed)
    }
    this.addInputTarget.value = ""
  }

  canSubmit() {
    return this.battleRowCount() > 0 || this.pendingAddText().length > 0
  }

  beforeSubmit(event) {
    if (this._finishing) {
      event.preventDefault()
      event.stopImmediatePropagation()
      return
    }

    this.flushPendingAddInput()

    if (this.battleRowCount() === 0) {
      event.preventDefault()
      event.stopImmediatePropagation()
      return
    }

    this._finishing = true
    if (this.hasSubmitTarget) {
      this.submitTarget.disabled = true
      this.submitTarget.setAttribute("aria-busy", "true")
    }
  }

  refresh() {
    if (!this.hasSubmitTarget) return
    if (this._finishing) {
      this.submitTarget.disabled = true
      return
    }
    this.submitTarget.disabled = !this.canSubmit()
  }

  battleTitleInputs() {
    return [ ...this.listTarget.querySelectorAll("input[name='onboarding[battle_titles][]']") ]
  }

  battleRowCount() {
    return this.battleTitleInputs().length
  }

  appendBattleRow(title) {
    const li = document.createElement("li")
    li.className = "lp-ob-battles__row"
    li.innerHTML = `
      <span class="lp-ob-battles__ring" aria-hidden="true"></span>
      <span class="lp-ob-battles__label"></span>
      <input type="hidden" name="onboarding[battle_titles][]" value="">`
    li.querySelector(".lp-ob-battles__label").textContent = title
    li.querySelector("input").value = title
    this.listTarget.appendChild(li)
    li.scrollIntoView({ block: "nearest" })
  }
}
