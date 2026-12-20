"""Add a same-origin, scope-limited precache to a compiled Flutter web bundle.

Build with --no-web-resources-cdn --pwa-strategy=none first. This does not
cache Firebase, API requests, or personal records. Test offline in a browser.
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
register = '<script src="offline-register.js" defer></script>'
html = index.read_text(encoding="utf-8")
if register not in html:
    if "</body>" not in html:
        sys.exit("Unexpected compiled HTML: missing body")
    index.write_text(html.replace("</body>", register + "\n</body>", 1), encoding="utf-8")
(root / "offline-register.js").write_text(
    """if ('serviceWorker' in navigator) {
  window.addEventListener('load', async () => {
    try {
      await navigator.serviceWorker.register(new URL('offline-sw.js', document.baseURI));
    } catch (error) {
      console.warn('Offline cache installation failed:', error);
    }
  });
}
""", encoding="utf-8")
manifest = root / "manifest.json"
if manifest.exists():
    data = json.loads(manifest.read_text(encoding="utf-8"))
    data.update({"name":"SMITH CHART.IO", "short_name":"Smith Chart",
                 "start_url":"./", "scope":"./", "display":"standalone"})
    manifest.write_text(json.dumps(data, indent=2), encoding="utf-8")
files = sorted(p for p in root.rglob("*") if p.is_file()
               and p.name != "offline-sw.js" and not p.name.endswith(".map"))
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
    await cache.addAll(ASSETS.map(url => new Request(url, {cache: 'reload'})));
  })());
});
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(k => k.startsWith(PREFIX) && k !== CACHE).map(k => caches.delete(k)));
    await self.clients.claim();
  })());
});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin || !url.href.startsWith(self.registration.scope)) return;
  if (event.request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      return (await cache.match(new URL('index.html', self.registration.scope).href)) || fetch(event.request);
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
    encoding="utf-8")
print(f"Prepared {len(paths)} static assets; cache version {version}. Runtime offline verification still required.")
