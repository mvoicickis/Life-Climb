export const OFFLINE_PAGE_CACHE_SUFFIX = "-pages"

const NO_INTERNET_PATH = "/no-internet"

let noInternetSaveUserId = null
let noInternetSaveStarted = false
let pageCacheEpoch = 0
let controllerChangeBound = false

export async function clearOfflinePageCache() {
  pageCacheEpoch += 1
  noInternetSaveStarted = false

  if ("caches" in window) {
    const keys = await caches.keys()
    await Promise.all(
      keys
        .filter((key) => key.startsWith("lifepoints-") && key.endsWith(OFFLINE_PAGE_CACHE_SUFFIX))
        .map((key) => caches.delete(key))
    )
  }

  if (!("serviceWorker" in navigator)) return

  try {
    const registration = await navigator.serviceWorker.ready
    registration.active?.postMessage({ type: "CLEAR_PAGE_CACHE" })
  } catch (_error) {
    /* SW not registered */
  }
}

export function withOfflinePageCacheClearTimeout(promise, ms = 1000) {
  return Promise.race([promise, new Promise((resolve) => setTimeout(resolve, ms))])
}

export async function bindOfflinePageCacheForUser(userId) {
  const storageKey = "lpPageCacheUserId"
  const next = String(userId)

  try {
    const prev = localStorage.getItem(storageKey)
    if (prev !== next) {
      await clearOfflinePageCache()
      localStorage.setItem(storageKey, next)
    }
  } catch (_error) {
    /* private mode */
  }
}

export function clearOfflinePageCacheUserBinding() {
  try {
    localStorage.removeItem("lpPageCacheUserId")
  } catch (_error) {
    /* private mode */
  }
}

function bindNoInternetSaveOnControllerChange() {
  if (controllerChangeBound) return
  if (!("serviceWorker" in navigator)) return

  controllerChangeBound = true
  navigator.serviceWorker.addEventListener("controllerchange", () => {
    noInternetSaveStarted = false
    const userMeta = document.querySelector('meta[name="lp-user-id"]')
    if (userMeta?.content) saveNoInternetPageForUser(userMeta.content)
  })
}

export async function saveNoInternetPageForUser(userId) {
  bindNoInternetSaveOnControllerChange()

  if (!userId) return
  if (document.querySelector('meta[name="lp-offline-snapshot-at"]')) return
  if (document.querySelector("[data-no-internet-page]") && window.location.pathname !== NO_INTERNET_PATH) {
    return
  }
  if (typeof navigator.onLine === "boolean" && !navigator.onLine) return

  const next = String(userId)
  if (noInternetSaveStarted && noInternetSaveUserId === next) return

  noInternetSaveStarted = true
  noInternetSaveUserId = next
  const epoch = pageCacheEpoch

  if (!("serviceWorker" in navigator)) return

  try {
    if (!navigator.serviceWorker.controller) {
      await navigator.serviceWorker.ready
    }
    const registration = await navigator.serviceWorker.ready
    if (epoch !== pageCacheEpoch) return
    registration.active?.postMessage({ type: "SAVE_NO_INTERNET_PAGE" })
  } catch (_error) {
    noInternetSaveStarted = false
  }
}
