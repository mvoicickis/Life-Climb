// Shared by every place where a climber types a number.

// null: nothing typed. undefined: not a number above zero. "7,5" is a number too.
export function readNumber(text) {
  const value = text.trim().replace(",", ".")
  if (!value) return null
  if (!/^\d+(\.\d+)?$/.test(value)) return undefined
  const number = Math.round(Number(value) * 100) / 100
  return number > 0 ? number : undefined
}

// The big number grows with what is typed, so the unit always stands right next to it.
export function fitNumber(field) {
  field.style.width = `${Math.max(2, field.value.length) + 0.6}ch`
}

// Keeps a window at the bottom of the screen above the phone's keyboard. Returns a function that stops it.
export function stayAboveKeyboard(element) {
  const view = window.visualViewport
  if (!view) return () => {}

  const place = () => {
    const covered = Math.max(0, window.innerHeight - view.height - view.offsetTop)
    element.style.setProperty("--lp-keyboard", `${Math.round(covered)}px`)
  }
  place()
  view.addEventListener("resize", place)
  view.addEventListener("scroll", place)
  return () => {
    view.removeEventListener("resize", place)
    view.removeEventListener("scroll", place)
    element.style.removeProperty("--lp-keyboard")
  }
}
