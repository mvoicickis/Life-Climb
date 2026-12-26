# frozen_string_literal: true

require "test_helper"

class ServiceWorkerActionsContractTest < ActiveSupport::TestCase
  setup do
    @source = Rails.root.join("app/views/pwa/service-worker.js").read
  end

  test "defines quick_add mark_done and snooze action paths" do
    assert_includes @source, 'action: "quick_add"'
    assert_includes @source, 'action: "snooze"'
    assert_includes @source, "notificationActions(data)"
    assert_includes @source, 'quick_add: "/notifications/quick_add"'
    assert_includes @source, 'mark_done: "/notifications/mark_done"'
    assert_includes @source, 'snooze: "/notifications/snooze"'
  end

  test "notificationclick routes known actions through handleNotificationAction" do
    assert_includes @source, "ACTION_PATHS[action]"
    assert_includes @source, "handleNotificationAction"
  end

  test "push handler syncs app badge and passes notification tag from payload" do
    assert_includes @source, "syncAppBadgeFromPayload"
    assert_includes @source, "navigator.setAppBadge"
    assert_includes @source, "navigator.clearAppBadge"
    assert_includes @source, "if (data.tag) {"
    assert_includes @source, "options.renotify = data.renotify !== false"
    assert_includes @source, "if (data.image) options.image = data.image"
  end

  test "notificationActions omits empty arrays and no-action kinds" do
    assert_includes @source, "data.actions.length > 0 ? data.actions : null"
    assert_includes @source, "NO_ACTIONS_KINDS"
    assert_includes @source, '"high_five"'
    assert_includes @source, "if (actions) options.actions = actions"
  end

  test "notification badge icon never uses a numeric app badge count" do
    assert_includes @source, "notificationBadgeIcon"
    assert_includes @source, "appBadgeCountFromPayload"
    assert_includes @source, 'typeof data.badge === "string"'
    assert_includes @source, "badge: notificationBadgeIcon(data)"
  end

  test "high_five forces audible renotify vibrate in the push handler" do
    assert_includes @source, 'kind === "high_five"'
    assert_includes @source, "options.silent = false"
    assert_includes @source, "options.renotify = true"
    assert_includes @source, "HIGH_FIVE_VIBRATE"
    assert_includes @source, "[80, 40, 80, 40, 160]"
  end

  test "notificationclick clears app badge before opening app" do
    assert_includes @source, "clearAppBadgeSafe"
  end

  test "cache version bumped for high_five push visibility" do
    assert_includes @source, 'CACHE_VERSION = "v54"'
    assert_includes @source, "PAGE_CACHE_NAME"
    assert_includes @source, "-pages"
  end

  test "auth document navigations are not intercepted by the service worker" do
    assert_includes @source, "isAuthDocumentPath"
    assert_includes @source, 'pathname === "/session/new"'
    assert_includes @source, 'pathname.startsWith("/auth/")'
    fetch_handler = @source[/self\.addEventListener\("fetch"[\s\S]*?(?=self\.addEventListener\("message")/]
    assert fetch_handler.present?, "expected fetch listener in the service worker"
    assert_includes fetch_handler, "isAuthDocumentPath(url.pathname)"
  end

  test "documents match navigate destination document or Accept html" do
    assert_includes @source, 'request.mode === "navigate"'
    assert_includes @source, 'request.destination === "document"'
    assert_includes @source, 'accept.includes("text/html")'
  end

  test "full page documents skip turbo frame and turbo stream accept" do
    assert_includes @source, "isFullPageDocument"
    assert_includes @source, 'request.headers.get("Turbo-Frame")'
    assert_includes @source, "text/vnd.turbo-stream.html"
  end

  test "offline page cache only puts allowed dashboard and life journey paths" do
    network_fn = @source[/async function networkFirstOfflinePage[\s\S]*?(?=async function putPageCache)/]
    assert network_fn.present?, "expected networkFirstOfflinePage in the service worker"
    assert_includes network_fn, "isAllowedPageCachePath"
    assert_includes network_fn, "response.status === 200"
    assert_includes network_fn, "!response.redirected"
    assert_includes network_fn, "X-LP-No-Page-Cache"

    put_fn = @source[/async function putPageCache[\s\S]*?(?=async function matchPageCache)/]
    assert put_fn.present?, "expected putPageCache in the service worker"
    assert_includes put_fn, "cache.put"
    assert_includes @source, 'pathname === "/dashboard"'
    assert_includes @source, "/^\\/life_journeys\\/\\d+$/"
  end

  test "networkOnlyDocument never cache puts" do
    document_fn = @source[/async function networkOnlyDocument[\s\S]*?(?=async function offlineDocumentFallback)/]
    assert document_fn.present?, "expected networkOnlyDocument in the service worker"
    refute_includes document_fn, "cache.put"
  end

  test "static assets never cache html responses" do
    assert_includes @source, "application/xhtml+xml"
    assert_includes @source, "text/vnd.turbo-stream.html"
    assert_includes @source, "!isHtmlContentType(response)"
  end

  test "cheer_back navigations are not page-cached and a cached dashboard still receives the param" do
    assert_includes @source, "isOneShotCheerBackRequest"
    assert_includes @source, 'url.searchParams.get("cheer_back") === "1"'
    assert_includes @source, "injectCheerBackController"
    assert_includes @source, 'id="today-cheer-back"'
    assert_includes @source, 'data-controller="cheer-back"'

    network_fn = @source[/async function networkFirstOfflinePage[\s\S]*?(?=async function putPageCache)/]
    assert network_fn.present?, "expected networkFirstOfflinePage in the service worker"
    assert_includes network_fn, "!isOneShotCheerBackRequest(url)"
    assert_includes network_fn, "matchPageCache(pageCacheLookupPath(url.pathname), url)"
  end

  test "clear page cache message handler" do
    assert_includes @source, "CLEAR_PAGE_CACHE"
    assert_includes @source, "caches.delete(PAGE_CACHE_NAME)"
  end

  test "unsaved full pages fall back to saved no-internet then offline.html" do
    document_fn = @source[/async function networkOnlyDocument[\s\S]*?(?=async function unsavedPageFallback)/]
    assert document_fn.present?, "expected networkOnlyDocument in the service worker"
    assert_includes document_fn, "unsavedPageFallback()"
    refute_includes document_fn, "cache.put"

    saved_fn = @source[/async function networkFirstOfflinePage[\s\S]*?(?=function isOneShotCheerBackRequest)/]
    assert saved_fn.present?, "expected networkFirstOfflinePage in the service worker"
    assert_includes saved_fn, "matchPageCache(pageCacheLookupPath(url.pathname), url)"
    assert_includes saved_fn, "unsavedPageFallback()"

    fallback_fn = @source[/async function unsavedPageFallback[\s\S]*?(?=async function offlineDocumentFallback)/]
    assert fallback_fn.present?, "expected unsavedPageFallback in the service worker"
    assert_includes fallback_fn, "matchNoInternetPage()"
    assert_includes fallback_fn, "offlineDocumentFallback()"

    match_fn = @source[/async function matchNoInternetPage[\s\S]*?(?=async function saveNoInternetPage)/]
    assert match_fn.present?, "expected matchNoInternetPage in the service worker"
    assert_includes match_fn, "PAGE_CACHE_NAME"
    assert_includes match_fn, "NO_INTERNET_URL"
    assert_includes match_fn, "status: 200"
  end

  test "no-internet page is stored in the page cache after assets are ready" do
    save_fn = @source[/async function saveNoInternetPage[\s\S]*?(?=function collectNoInternetAssetUrls)/]
    assert save_fn.present?, "expected saveNoInternetPage in the service worker"
    assert_includes save_fn, "NO_INTERNET_URL"
    assert_includes save_fn, "isStorableNoInternetResponse"
    assert_includes save_fn, "cacheNoInternetPageAssets"
    assert_includes save_fn, "putPageCache(NO_INTERNET_URL, response)"
    assert_includes save_fn, "pageCacheEpoch"
    assert_includes save_fn, 'cache: "no-store"'

    asset_fn = @source[/async function cacheOneNoInternetAsset[\s\S]*?(?=async function networkOnlyNoStore)/]
    assert asset_fn.present?, "expected cacheOneNoInternetAsset in the service worker"
    refute_includes asset_fn, "no-store"

    store_fn = @source[/function isStorableNoInternetResponse[\s\S]*?(?=async function matchNoInternetPage)/]
    assert store_fn.present?, "expected isStorableNoInternetResponse in the service worker"
    assert_includes store_fn, "response.status === 200"
    assert_includes store_fn, "!response.redirected"
    assert_includes store_fn, "X-LP-No-Page-Cache"
    assert_includes store_fn, "isCacheableHtmlDocument"

    assets_fn = @source[/async function cacheNoInternetPageAssets[\s\S]*?(?=async function cacheOneNoInternetAsset)/]
    assert assets_fn.present?, "expected cacheNoInternetPageAssets in the service worker"
    assert_includes assets_fn, "NO_INTERNET_ASSET_CONCURRENCY"
    assert_includes @source, "SAVE_NO_INTERNET_PAGE"
  end

  test "sign-out still clears the page cache and a running save cannot put it back" do
    handler = @source[/self\.addEventListener\("message"[\s\S]*?(?=self\.addEventListener\("push")/]
    assert handler.present?, "expected message listener in the service worker"
    assert_includes handler, "CLEAR_PAGE_CACHE"
    assert_includes handler, "pageCacheEpoch += 1"
    assert_includes handler, "caches.delete(PAGE_CACHE_NAME)"
    assert_includes handler, "SAVE_NO_INTERNET_PAGE"

    save_fn = @source[/async function saveNoInternetPage[\s\S]*?(?=function collectNoInternetAssetUrls)/]
    assert save_fn.present?, "expected saveNoInternetPage in the service worker"
    assert_includes save_fn, "epoch !== pageCacheEpoch"
    assert_includes save_fn, "cache.delete(pageCacheRequestForPath(NO_INTERNET_URL))"
  end

  test "auth pages stay untouched by the no-internet fallback" do
    fetch_handler = @source[/self\.addEventListener\("fetch"[\s\S]*?(?=let pageCacheEpoch)/]
    assert fetch_handler.present?, "expected fetch listener in the service worker"
    assert_includes fetch_handler, "isAuthDocumentPath(url.pathname)"
    refute_includes fetch_handler, "unsavedPageFallback"
    refute_includes fetch_handler, "NO_INTERNET_URL"
  end

  test "install skipWaiting runs even if precache fails" do
    install = @source[/self\.addEventListener\("install"[\s\S]*?(?=self\.addEventListener\("activate")/]
    assert install.present?, "expected install listener in the service worker"
    assert_includes install, "await cache.addAll(PRECACHE_URLS)"
    assert_includes @source, '"/fonts/nunito.css"'
    assert_includes @source, '"/fonts/nunito-v1-latin-normal.woff2"'
    assert_includes @source, '"/fonts/nunito-v1-latin-ext-normal.woff2"'
    assert_includes install, "catch"
    assert_includes install, "await self.skipWaiting()"
  end

  test "Stats and You plain addresses are saved, nested pages and search addresses are not" do
    nav_fn = @source[/function isOfflinePageNavigationPath[\s\S]*?(?=function isAuthDocumentPath)/]
    assert nav_fn.present?, "expected isOfflinePageNavigationPath in the service worker"
    assert_includes nav_fn, 'pathname === "/life_points"'
    assert_includes nav_fn, 'pathname === "/settings"'
    refute_includes nav_fn, "/life_points/more"
    refute_includes nav_fn, "/settings/name/edit"

    allowed_fn = @source[/function isAllowedPageCachePath[\s\S]*?(?=function pageCacheLookupPath)/]
    assert allowed_fn.present?, "expected isAllowedPageCachePath in the service worker"
    assert_includes allowed_fn, 'pathname === "/life_points"'
    assert_includes allowed_fn, 'pathname === "/settings"'
    refute_includes allowed_fn, "/life_points/more"
    refute_includes allowed_fn, "/settings/name/edit"

    network_fn = @source[/async function networkFirstOfflinePage[\s\S]*?(?=function isOneShotCheerBackRequest)/]
    assert network_fn.present?, "expected networkFirstOfflinePage in the service worker"
    assert_includes network_fn, "isPlainStatsOrYouAddress(url)"

    plain_fn = @source[/function isPlainStatsOrYouAddress[\s\S]*?(?=async function putPageCache)/]
    assert plain_fn.present?, "expected isPlainStatsOrYouAddress in the service worker"
    assert_includes plain_fn, 'url.pathname !== "/life_points"'
    assert_includes plain_fn, 'url.pathname !== "/settings"'
    assert_includes plain_fn, 'url.search === ""'
  end

  test "activate deletes old lifepoints caches and claims clients" do
    activate = @source[/self\.addEventListener\("activate"[\s\S]*?(?=self\.addEventListener\("fetch")/]
    assert activate.present?, "expected activate listener in the service worker"
    assert_includes activate, 'key.startsWith("lifepoints-")'
    assert_includes activate, "caches.delete(key)"
    assert_includes activate, "PAGE_CACHE_NAME"
    assert_includes activate, "await self.clients.claim()"
  end
end
