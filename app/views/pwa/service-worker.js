const CACHE_VERSION = "v53"
const CACHE_NAME = `lifepoints-${CACHE_VERSION}`
const PAGE_CACHE_NAME = `${CACHE_NAME}-pages`
const OFFLINE_URL = "/offline.html"
const NO_INTERNET_URL = "/no-internet"
const NO_INTERNET_ASSET_CONCURRENCY = 4
const ASSET_DESTINATIONS = ["style", "script", "font", "image"]
const HTML_CONTENT_TYPES = [
  "text/html",
  "application/xhtml+xml",
  "text/vnd.turbo-stream.html"
]

const PRECACHE_URLS = [
  OFFLINE_URL,
  "/icon.png",
  "/icon-192.png",
  "/icon-maskable-512.png",
  "/fonts/nunito.css",
  "/fonts/nunito-v1-latin-normal.woff2",
  "/fonts/nunito-v1-latin-ext-normal.woff2"
]

const DEFAULT_ACTIONS = [
  { action: "quick_add", title: "Quick-add battle" },
  { action: "snooze", title: "Remind me later" }
]

const ACTION_PATHS = {
  quick_add: "/notifications/quick_add",
  mark_done: "/notifications/mark_done",
  snooze: "/notifications/snooze"
}

const HIGH_FIVE_VIBRATE = [80, 40, 80, 40, 160]
const NO_ACTIONS_KINDS = new Set(["morning", "evening", "high_five"])

// Intensity from push JSON (NotificationPreference). iOS/WebKit ignores
// silent / vibrate / requireInteraction — options are dropped, not errors.
function intensityOptions(intensity, kind) {
  if (kind === "high_five") {
    return {
      silent: false,
      vibrate: HIGH_FIVE_VIBRATE
    }
  }

  switch (intensity) {
    case "gentle":
      return {
        silent: true,
        requireInteraction: false,
        vibrate: []
      }
    case "persistent":
      return {
        requireInteraction: true,
        vibrate: [200, 100, 200],
        silent: false
      }
    default:
      // normal / missing / unknown — omit intensity options (browser defaults)
      return {}
  }
}

// Returns an actions array, or null when the notification should omit actions.
function notificationActions(data) {
  if (Array.isArray(data.actions)) {
    return data.actions.length > 0 ? data.actions : null
  }
  if (NO_ACTIONS_KINDS.has(String(data.kind || ""))) return null
  return DEFAULT_ACTIONS
}

// Notification badge option must be an image URL — never a numeric app-badge count.
function notificationBadgeIcon(data) {
  if (typeof data.badgeIcon === "string" && data.badgeIcon.length > 0) {
    return data.badgeIcon
  }
  if (typeof data.badge === "string" && data.badge.length > 0) {
    return data.badge
  }
  return "/icon-192.png"
}

function appBadgeCountFromPayload(data) {
  const raw = data.badgeCount !== undefined && data.badgeCount !== null
    ? data.badgeCount
    : data.badge
  if (typeof raw === "number" && Number.isFinite(raw)) return raw
  if (typeof raw === "string" && /^\d+$/.test(raw)) return Number.parseInt(raw, 10)
  return null
}

async function syncAppBadgeFromPayload(data) {
  try {
    const count = appBadgeCountFromPayload(data)
    if (count === null) return
    if (count <= 0) {
      if (typeof navigator.clearAppBadge === "function") {
        await navigator.clearAppBadge()
      }
      return
    }
    if (typeof navigator.setAppBadge === "function") {
      await navigator.setAppBadge(count)
    }
  } catch (_error) {
    /* Badging API unsupported in this context */
  }
}

self.addEventListener("install", (event) => {
  event.waitUntil(
    (async () => {
      try {
        const cache = await caches.open(CACHE_NAME)
        await cache.addAll(PRECACHE_URLS)
      } catch (_error) {
        // Precache miss must not block skipWaiting — clients need this fetch fix.
      }
      await self.skipWaiting()
    })()
  )
})

self.addEventListener("activate", (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys()
      await Promise.all(
        keys
          .filter(
            (key) =>
              key.startsWith("lifepoints-") &&
              key !== CACHE_NAME &&
              key !== PAGE_CACHE_NAME
          )
          .map((key) => caches.delete(key))
      )
      await self.clients.claim()
    })()
  )
})

self.addEventListener("fetch", (event) => {
  const { request } = event
  if (request.method !== "GET") return

  if (isFullPageDocument(request)) {
    const url = new URL(request.url)
    if (url.origin === self.location.origin && isOfflinePageNavigationPath(url.pathname)) {
      event.respondWith(networkFirstOfflinePage(request))
      return
    }
    // Android WebView custom UA (Hotwire Native) is dropped when a service
    // worker re-fetches HTML. Auth pages key off that UA for the native
    // Google link — do not intercept so the WebView keeps the real header.
    if (url.origin === self.location.origin && isAuthDocumentPath(url.pathname)) {
      return
    }
    event.respondWith(networkOnlyDocument(request))
    return
  }

  if (isStaticAsset(request)) {
    event.respondWith(cacheFirstAsset(request))
    return
  }

  event.respondWith(networkOnlyNoStore(request))
})

let pageCacheEpoch = 0

self.addEventListener("message", (event) => {
  if (event.data && event.data.type === "CLEAR_PAGE_CACHE") {
    pageCacheEpoch += 1
    event.waitUntil(caches.delete(PAGE_CACHE_NAME))
  }
  if (event.data && event.data.type === "SAVE_NO_INTERNET_PAGE") {
    event.waitUntil(saveNoInternetPage())
  }
})

self.addEventListener("push", (event) => {
  let data = {}
  try {
    data = event.data ? event.data.json() : {}
  } catch (_error) {
    data = { body: event.data ? event.data.text() : "LifePoints" }
  }

  const kind = String(data.kind || "")
  const title = data.title || "LifePoints"
  const options = {
    body: data.body || "",
    icon: data.icon || "/icon-192.png",
    badge: notificationBadgeIcon(data),
    data: {
      url: data.url || "/dashboard",
      token: data.token || ""
    },
    ...intensityOptions(data.intensity, kind)
  }

  const actions = notificationActions(data)
  if (actions) options.actions = actions

  if (data.tag) {
    options.tag = data.tag
    options.renotify = data.renotify !== false
  }
  if (data.image) options.image = data.image

  if (kind === "high_five") {
    options.silent = false
    options.vibrate = Array.isArray(data.vibrate) && data.vibrate.length
      ? data.vibrate
      : HIGH_FIVE_VIBRATE
    options.renotify = true
  } else if (data.silent === false) {
    options.silent = false
  } else if (data.silent === true) {
    options.silent = true
  }
  if (kind !== "high_five" && Array.isArray(data.vibrate) && data.vibrate.length) {
    options.vibrate = data.vibrate
  }

  event.waitUntil(
    (async () => {
      await self.registration.showNotification(title, options)
      await syncAppBadgeFromPayload(data)
    })()
  )
})

async function clearAppBadgeSafe() {
  try {
    if (typeof navigator.clearAppBadge === "function") {
      await navigator.clearAppBadge()
    }
  } catch (_error) {
    /* unsupported */
  }
}

self.addEventListener("notificationclick", (event) => {
  const action = event.action || ""
  const data = (event.notification && event.notification.data) || {}
  event.notification.close()

  if (ACTION_PATHS[action]) {
    event.waitUntil(
      (async () => {
        await clearAppBadgeSafe()
        await handleNotificationAction(action, data)
      })()
    )
    return
  }

  const targetUrl = data.url || "/dashboard"
  event.waitUntil(
    (async () => {
      await clearAppBadgeSafe()
      await openApp(targetUrl)
    })()
  )
})

async function handleNotificationAction(action, data) {
  const path = ACTION_PATHS[action]
  if (!path) return

  try {
    const response = await fetch(path, {
      method: "POST",
      credentials: "omit",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json"
      },
      body: JSON.stringify({ token: data.token || "" })
    })
    const payload = await response.json().catch(() => ({}))
    const ok = response.ok && payload.ok
    await self.registration.showNotification(
      ok ? "LifePoints" : "LifePoints",
      {
        body: ok
          ? payload.message || "Done."
          : payload.error || "Could not update your battle.",
        icon: "/icon-192.png",
        badge: "/icon-192.png",
        data: { url: data.url || "/dashboard", token: data.token || "" },
        silent: true
      }
    )
  } catch (_error) {
    await self.registration.showNotification("LifePoints", {
      body: "Could not update your battle.",
      icon: "/icon-192.png",
      badge: "/icon-192.png",
      data: { url: data.url || "/dashboard" },
      silent: true
    })
  }
}

async function openApp(targetUrl) {
  const allClients = await self.clients.matchAll({
    type: "window",
    includeUncontrolled: true
  })

  for (const client of allClients) {
    if ("focus" in client) {
      await client.focus()
      if ("navigate" in client) {
        try {
          await client.navigate(targetUrl)
        } catch (_error) {
          // Some browsers disallow navigate; open below as fallback.
        }
      }
      return
    }
  }

  if (self.clients.openWindow) {
    await self.clients.openWindow(targetUrl)
  }
}

function isDocumentRequest(request) {
  const accept = request.headers.get("accept") || ""
  return (
    request.mode === "navigate" ||
    request.destination === "document" ||
    accept.includes("text/html")
  )
}

function isFullPageDocument(request) {
  if (!isDocumentRequest(request)) return false
  if (request.headers.get("Turbo-Frame")) return false
  const accept = request.headers.get("accept") || ""
  if (accept.includes("text/vnd.turbo-stream.html")) return false
  return true
}

function isOfflinePageNavigationPath(pathname) {
  return (
    pathname === "/" ||
    pathname === "/dashboard" ||
    pathname === "/life_points" ||
    pathname === "/settings" ||
    /^\/life_journeys\/\d+$/.test(pathname)
  )
}

function isAuthDocumentPath(pathname) {
  return (
    pathname === "/session/new" ||
    pathname === "/session" ||
    pathname === "/registrations/new" ||
    pathname === "/passwords/new" ||
    pathname.startsWith("/passwords/") ||
    pathname.startsWith("/auth/")
  )
}

function isAllowedPageCachePath(pathname) {
  return (
    pathname === "/dashboard" ||
    pathname === "/life_points" ||
    pathname === "/settings" ||
    /^\/life_journeys\/\d+$/.test(pathname)
  )
}

function pageCacheLookupPath(pathname) {
  return pathname === "/" ? "/dashboard" : pathname
}

function pageCacheRequestForPath(pathname) {
  const path = pageCacheLookupPath(pathname)
  return new Request(new URL(path, self.location.origin).href, { method: "GET" })
}

function isCacheableHtmlDocument(response) {
  const contentType = response.headers.get("content-type") || ""
  if (contentType.includes("text/vnd.turbo-stream.html")) return false
  return contentType.includes("text/html") || contentType.includes("application/xhtml+xml")
}

function isStaticAsset(request) {
  return ASSET_DESTINATIONS.includes(request.destination)
}

function isHtmlContentType(response) {
  const contentType = response.headers.get("content-type") || ""
  return HTML_CONTENT_TYPES.some((type) => contentType.includes(type))
}

async function networkOnlyDocument(request) {
  try {
    const response = await fetch(request)
    return response
  } catch (_error) {
    return unsavedPageFallback()
  }
}

async function unsavedPageFallback() {
  const noInternet = await matchNoInternetPage()
  if (noInternet) return noInternet
  return offlineDocumentFallback()
}

async function offlineDocumentFallback() {
  const cache = await caches.open(CACHE_NAME)
  const offline = await cache.match(OFFLINE_URL)
  return offline || Response.error()
}

async function networkFirstOfflinePage(request) {
  const url = new URL(request.url)
  try {
    const response = await fetch(request)
    const finalUrl = new URL(response.url)
    if (
      response.ok &&
      response.status === 200 &&
      !response.redirected &&
      response.type === "basic" &&
      response.headers.get("X-LP-No-Page-Cache") !== "1" &&
      !isOneShotCheerBackRequest(url) &&
      isPlainStatsOrYouAddress(url) &&
      isCacheableHtmlDocument(response) &&
      isAllowedPageCachePath(finalUrl.pathname)
    ) {
      await putPageCache(finalUrl.pathname, response)
    }
    return response
  } catch (_error) {
    const cached = await matchPageCache(pageCacheLookupPath(url.pathname), url)
    if (cached) return cached
    return unsavedPageFallback()
  }
}

function isOneShotCheerBackRequest(url) {
  return url.searchParams.get("cheer_back") === "1"
}

function isPlainStatsOrYouAddress(url) {
  if (url.pathname !== "/life_points" && url.pathname !== "/settings") return true
  return url.search === ""
}

async function putPageCache(pathname, response) {
  const cachedAt = new Date().toISOString()
  const clone = response.clone()
  const headers = new Headers(clone.headers)
  headers.set("X-LP-Page-Cached-At", cachedAt)
  const body = await clone.arrayBuffer()
  const stored = new Response(body, {
    status: 200,
    statusText: clone.statusText,
    headers
  })
  const cache = await caches.open(PAGE_CACHE_NAME)
  await cache.put(pageCacheRequestForPath(pathname), stored)
}

async function matchPageCache(pathname, requestUrl) {
  const cache = await caches.open(PAGE_CACHE_NAME)
  const cached = await cache.match(pageCacheRequestForPath(pathname))
  if (!cached) return null

  const cachedAt = cached.headers.get("X-LP-Page-Cached-At") || new Date().toISOString()
  const html = await cached.text()
  const meta = `<meta name="lp-offline-snapshot-at" content="${cachedAt.replace(/"/g, "&quot;")}">`
  let injected = html.includes("<head>")
    ? html.replace("<head>", `<head>${meta}`)
    : `${meta}${html}`

  if (requestUrl && isOneShotCheerBackRequest(requestUrl)) {
    injected = injectCheerBackController(injected)
  }

  return new Response(injected, {
    headers: { "Content-Type": "text/html; charset=utf-8" }
  })
}

function injectCheerBackController(html) {
  if (html.includes('data-controller="cheer-back"')) return html
  const marker = 'id="today-cheer-back"'
  if (!html.includes(marker)) return html
  return html.replace(marker, `${marker} data-controller="cheer-back"`)
}

function isStorableNoInternetResponse(response) {
  return (
    response &&
    response.ok &&
    response.status === 200 &&
    !response.redirected &&
    response.headers.get("X-LP-No-Page-Cache") !== "1" &&
    isCacheableHtmlDocument(response)
  )
}

async function matchNoInternetPage() {
  const cache = await caches.open(PAGE_CACHE_NAME)
  const cached = await cache.match(pageCacheRequestForPath(NO_INTERNET_URL))
  if (!cached) return null

  const html = await cached.text()
  return new Response(html, {
    status: 200,
    headers: { "Content-Type": "text/html; charset=utf-8" }
  })
}

async function saveNoInternetPage() {
  const epoch = pageCacheEpoch
  try {
    const response = await fetch(NO_INTERNET_URL, {
      credentials: "same-origin",
      cache: "no-store"
    })
    if (!isStorableNoInternetResponse(response)) return
    if (epoch !== pageCacheEpoch) return

    const html = await response.clone().text()
    const assetsReady = await cacheNoInternetPageAssets(html)
    if (!assetsReady) return
    if (epoch !== pageCacheEpoch) return

    await putPageCache(NO_INTERNET_URL, response)
    if (epoch !== pageCacheEpoch) {
      const cache = await caches.open(PAGE_CACHE_NAME)
      await cache.delete(pageCacheRequestForPath(NO_INTERNET_URL))
    }
  } catch (_error) {
    /* keep the older saved copy */
  }
}

function collectNoInternetAssetUrls(html) {
  const urls = new Set()
  const add = (raw) => {
    const href = sameOriginPageAssetUrl(raw)
    if (href) urls.add(href)
  }

  const linkRe = /<link\b[^>]*>/gi
  let match
  while ((match = linkRe.exec(html))) {
    const tag = match[0]
    const rel = ((tag.match(/\srel=["']([^"']+)["']/i) || [])[1] || "").toLowerCase()
    const asType = ((tag.match(/\sas=["']([^"']+)["']/i) || [])[1] || "").toLowerCase()
    const href = (tag.match(/\shref=["']([^"']+)["']/i) || [])[1]
    if (!href) continue
    if (rel.includes("stylesheet") || rel.includes("modulepreload")) add(href)
    if (rel.includes("preload") && (asType === "font" || asType === "style" || asType === "script" || asType === "image")) {
      add(href)
    }
  }

  const scriptRe = /<script\b[^>]*\ssrc=["']([^"']+)["'][^>]*>/gi
  while ((match = scriptRe.exec(html))) add(match[1])

  const imgRe = /<img\b[^>]*\ssrc=["']([^"']+)["'][^>]*>/gi
  while ((match = imgRe.exec(html))) add(match[1])

  const importMapMatch = html.match(/<script[^>]*type=["']importmap["'][^>]*>([\s\S]*?)<\/script>/i)
  if (importMapMatch) {
    try {
      const data = JSON.parse(importMapMatch[1])
      collectImportMapValues(data.imports, add)
      const scopes = data.scopes || {}
      Object.keys(scopes).forEach((scope) => collectImportMapValues(scopes[scope], add))
    } catch (_error) {
      /* ignore a broken import map */
    }
  }

  return Array.from(urls)
}

function collectImportMapValues(map, add) {
  if (!map || typeof map !== "object") return
  Object.keys(map).forEach((key) => {
    if (typeof map[key] === "string") add(map[key])
  })
}

function sameOriginPageAssetUrl(raw) {
  if (!raw || raw.startsWith("data:") || raw.startsWith("blob:")) return null
  try {
    const url = new URL(raw, self.location.origin)
    if (url.origin !== self.location.origin) return null
    if (url.pathname === NO_INTERNET_URL) return null
    if (url.pathname.endsWith(".mp3") || url.pathname.includes("/sounds/")) return null
    if (url.pathname.endsWith(".html")) return null
    return url.href
  } catch (_error) {
    return null
  }
}

async function cacheNoInternetPageAssets(html) {
  const urls = collectNoInternetAssetUrls(html)
  let failed = false
  let next = 0

  async function worker() {
    while (next < urls.length) {
      const index = next
      next += 1
      const ok = await cacheOneNoInternetAsset(urls[index])
      if (!ok) failed = true
    }
  }

  const workers = []
  const limit = Math.min(NO_INTERNET_ASSET_CONCURRENCY, urls.length)
  for (let i = 0; i < limit; i += 1) workers.push(worker())
  await Promise.all(workers)
  return !failed
}

async function cacheOneNoInternetAsset(url) {
  try {
    const cache = await caches.open(CACHE_NAME)
    const cached = await cache.match(url)
    if (cached) return true

    const response = await fetch(url, { credentials: "same-origin" })
    if (!response.ok || response.redirected || isHtmlContentType(response)) return false
    await cache.put(url, response.clone())
    return true
  } catch (_error) {
    return false
  }
}

async function networkOnlyNoStore(request) {
  try {
    return await fetch(request)
  } catch (_error) {
    return Response.error()
  }
}

async function cacheFirstAsset(request) {
  const cache = await caches.open(CACHE_NAME)
  const cached = await cache.match(request)
  if (cached) return cached

  try {
    const response = await fetch(request)
    if (response.ok && !isHtmlContentType(response)) {
      cache.put(request, response.clone())
    }
    return response
  } catch (_error) {
    return Response.error()
  }
}
