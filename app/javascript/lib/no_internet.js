// True when the phone reports no internet, or this is a saved offline page.
export function hasNoInternet() {
  if (navigator.onLine === false) return true
  return Boolean(document.querySelector('meta[name="lp-offline-snapshot-at"]'))
}

export function isSavedOfflinePage() {
  return Boolean(document.querySelector('meta[name="lp-offline-snapshot-at"]')?.content)
}

export function isNoInternetPage() {
  return Boolean(document.querySelector("[data-no-internet-page]"))
}

// Approved note, given once on signed-in game pages.
export function noInternetWinNote() {
  return document.querySelector('meta[name="lp-no-internet-win-note"]')?.content || ""
}
