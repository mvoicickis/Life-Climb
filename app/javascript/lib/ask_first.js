import { hapticTap, prefersReducedMotion, sound } from "lib/lp_feedback"

const CLOSE_MS = 220

// Our own question window ("Delete Get strong?") in place of the phone's grey box.
// A form asks with data from AskFirstHelper#ask_first. The safe answer is the big button.
// With askGood ("Is it done?") the yes is a good thing: it is the big button then.
let current = null

export function askFirst(form) {
  current?.settle(false)

  return new Promise((resolve) => {
    const ask = form.dataset
    const dialog = document.createElement("dialog")
    dialog.className = "lp-ask-number lp-ask-first"
    dialog.setAttribute("aria-labelledby", "ask-first-question")
    dialog.setAttribute("data-trail-ignore", "")

    const panel = add(dialog, "div", "lp-ask-number__panel")
    addPicture(panel, ask)
    add(panel, "h2", "lp-ask-number__question", ask.turboConfirm).id = "ask-first-question"
    if (ask.askText) add(panel, "p", "lp-ask-first__text", ask.askText)
    if (ask.askWarning) add(panel, "p", "lp-ask-first__warning", ask.askWarning)
    const big = addButton(panel, "lp-ask-number__win", ask.askGood ? ask.askYes : ask.askKeep)
    const small = addButton(panel, `lp-ask-first__yes ${ask.askGood ? "is-calm" : ""}`.trim(), ask.askGood ? ask.askKeep : ask.askYes)
    const [ yes, keep ] = ask.askGood ? [ big, small ] : [ small, big ]

    let answered = false
    let timer = null
    const backPressed = () => settle(false)

    // Takes the window away at once and gives the answer. Runs once.
    const settle = (answer) => {
      if (current?.settle !== settle) return

      current = null
      window.clearTimeout(timer)
      window.removeEventListener("popstate", backPressed)
      if (dialog.open) dialog.close()
      dialog.remove()
      resolve(answer)
    }

    const reply = (answer) => {
      if (answered) return

      answered = true
      hapticTap()
      sound("page_close")
      dialog.classList.add("is-closing")
      timer = window.setTimeout(() => settle(answer), prefersReducedMotion() ? 0 : CLOSE_MS)
    }

    keep.addEventListener("click", () => reply(false))
    yes.addEventListener("click", () => reply(true))
    dialog.addEventListener("cancel", (event) => {
      event.preventDefault()
      reply(false)
    })
    // The phone can close a window without asking. That is never a yes.
    dialog.addEventListener("close", () => settle(false))
    dialog.addEventListener("click", (event) => {
      event.stopPropagation()
      if (event.target === dialog) reply(false)
    })
    // Keys and taps belong to this window, not to the camp underneath.
    dialog.addEventListener("keydown", (event) => event.stopPropagation())
    dialog.addEventListener("pointerdown", (event) => event.stopPropagation())
    window.addEventListener("popstate", backPressed)

    current = { settle }
    document.body.append(dialog)
    dialog.showModal()
    big.focus({ preventScroll: true })
    hapticTap()
    sound("page_open")
  })
}

// Turbo asks here before it sends a form. Forms without our words keep the plain box (Admin).
export function startAskFirst() {
  window.Turbo.config.forms.confirm = (message, form) =>
    form?.dataset.askYes ? askFirst(form) : Promise.resolve(window.confirm(message))
  document.addEventListener("turbo:before-cache", () => current?.settle(false))
}

function addPicture(panel, ask) {
  if (ask.askBattle) {
    const row = add(panel, "div", "lp-ask-first__battle")
    add(row, "span", "lp-ask-first__circle").setAttribute("aria-hidden", "true")
    add(row, "span", "lp-ask-first__name", ask.askBattle)
    return
  }

  const night = document.querySelector(".lp-trail.is-night") && ask.askPictureNight
  // The page knows best if the light in the tent is on.
  const lit = document.getElementById(`trail-camp-hero-${ask.askCamp}`)?.classList.contains("is-lit")
  const pictures = [ night || ask.askPicture, lit && ask.askLight ].filter(Boolean)
  if (pictures.length === 0) return

  const box = add(panel, "div", `lp-ask-first__picture is-${ask.askLook}`)
  pictures.forEach((url) => {
    const image = add(box, "img", "")
    image.alt = ""
    image.src = url
  })
}

function addButton(panel, className, words) {
  const button = add(panel, "button", className, words)
  button.type = "button"
  return button
}

function add(parent, tag, className, words) {
  const element = document.createElement(tag)
  if (className) element.className = className
  if (words) element.textContent = words
  parent.append(element)
  return element
}
