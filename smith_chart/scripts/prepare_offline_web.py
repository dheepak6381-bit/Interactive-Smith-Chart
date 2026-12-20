"""Prepare a CDN-free, same-origin, scope-limited PWA bundle from `build/web`.

Run after:
  flutter build web --release --dart-define=APP_ENV=local \
    --base-href /Interactive-Smith-Chart/ --no-web-resources-cdn --pwa-strategy=none
"""
import hashlib
import json
import pathlib
import sys
from urllib.parse import quote

root = pathlib.Path(sys.argv[1]).resolve()
index = root / "index.html"
if not index.is_file():
    sys.exit("Missing compiled index.html")

# Sanitize Flutter's unused gstatic fallback literal inside flutter.js / flutter_bootstrap.js
# while asserting that useLocalCanvasKit is enabled and no Google Fonts CDN links exist.
bootstrap = root / "flutter_bootstrap.js"
if bootstrap.is_file():
    btxt = bootstrap.read_text(encoding="utf-8")
    if '"useLocalCanvasKit":true' not in btxt:
        sys.exit("ERROR: flutter_bootstrap.js missing useLocalCanvasKit:true! Rebuild with --no-web-resources-cdn.")
    btxt = btxt.replace('"https://www.gstatic.com/flutter-canvaskit"', '"canvaskit"')
    btxt = btxt.replace(
        "_flutter.loader.load();",
        '_flutter.loader.load({config:{canvasKitBaseUrl:"canvaskit/",fontFallbackBaseUrl:"assets/assets/fonts/"}});',
    )
    bootstrap.write_text(btxt, encoding="utf-8")

flutter_js = root / "flutter.js"
if flutter_js.is_file():
    ftxt = flutter_js.read_text(encoding="utf-8")
    ftxt = ftxt.replace('"https://www.gstatic.com/flutter-canvaskit"', '"canvaskit"')
    flutter_js.write_text(ftxt, encoding="utf-8")

forbidden_cdns = (
    "https://www.gstatic.com/flutter-canvaskit",
    "https://fonts.googleapis.com",
    "https://fonts.gstatic.com",
)
for check_name in ("index.html", "flutter_bootstrap.js", "flutter.js"):
    p = root / check_name
    if p.is_file():
        txt = p.read_text(encoding="utf-8", errors="ignore")
        for cdn in forbidden_cdns:
            if cdn in txt:
                sys.exit(f"ERROR: Forbidden external CDN reference '{cdn}' found in {check_name}!")

register = '<script src="offline-register.js" defer></script>'
html = index.read_text(encoding="utf-8")
if register not in html:
    if "</body>" not in html:
        sys.exit("Unexpected compiled HTML: missing </body>")
    index.write_text(html.replace("</body>", register + "\n</body>", 1), encoding="utf-8")

(root / "offline-register.js").write_text(
    """if ('serviceWorker' in navigator) {
  window.addEventListener('load', async () => {
    try {
      const reg = await navigator.serviceWorker.register(
        new URL('offline-sw.js', document.baseURI)
      );
      if (reg && reg.update) {
        reg.update().catch(() => {});
      }
    } catch (error) {
      console.warn('Offline service worker registration failed:', error);
    }
  });
}
""",
    encoding="utf-8",
)

manifest = root / "manifest.json"
if manifest.exists():
    data = json.loads(manifest.read_text(encoding="utf-8"))
    data.update({
        "name": "SMITH CHART.IO 3.0",
        "short_name": "SMITH CHART.IO",
        "start_url": "./",
        "scope": "./",
        "display": "standalone",
        "background_color": "#0B132B",
        "theme_color": "#0B132B",
    })
    manifest.write_text(json.dumps(data, indent=2), encoding="utf-8")

files = sorted(
    p
    for p in root.rglob("*")
    if p.is_file()
    and p.name != "offline-sw.js"
    and p.name != "flutter_service_worker.js"
    and not p.name.endswith(".map")
)

digest = hashlib.sha256()
paths = []
for p in files:
    rel = p.relative_to(root).as_posix()
    digest.update(rel.encode("utf-8"))
    digest.update(b"\0")
    digest.update(hashlib.sha256(p.read_bytes()).digest())
    paths.append(quote(rel, safe="/"))

version = digest.hexdigest()[:20]
template = """const PREFIX = 'smith-chart-offline:' + self.registration.scope + ':';
const CACHE = PREFIX + __VERSION__;
const ASSETS = __ASSETS__.map(p => new URL(p, self.registration.scope).href);
const ALLOWED = new Set(ASSETS);

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    await cache.addAll(ASSETS.map(url => new Request(url, { cache: 'reload' })));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(
      keys.filter(k => k.startsWith(PREFIX) && k !== CACHE).map(k => caches.delete(k))
    );
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin || !url.href.startsWith(self.registration.scope)) {
    return;
  }
  if (event.request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      const cached = await cache.match(new URL('index.html', self.registration.scope).href);
      return cached || fetch(event.request);
    })());
  } else if (ALLOWED.has(url.href)) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      return (await cache.match(url.href)) || fetch(event.request);
    })());
  }
});
"""

(root / "offline-sw.js").write_text(
    template.replace("__VERSION__", json.dumps(version)).replace("__ASSETS__", json.dumps(paths)),
    encoding="utf-8",
)
print(f"Prepared {len(paths)} offline static assets (zero CDNs); cache version={version}.")
