// Swallow one leftover click after a Today pointerdown win. Lives on window
// so the guard survives the win stream replacing the add host and top card.

export function armTodayGhostClickGuard(ms = 700) {
  window.__lpGhostClickUntil = performance.now() + ms
  if (window.__lpGhostClickGuardInstalled) return
  window.__lpGhostClickGuardInstalled = true
  window.addEventListener("click", onGhostClick, true)
}

function onGhostClick(event) {
  const until = window.__lpGhostClickUntil || 0
  if (performance.now() >= until) return
  event.preventDefault()
  event.stopImmediatePropagation()
  window.__lpGhostClickUntil = 0
}
