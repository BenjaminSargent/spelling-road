// Biscuit's Road Trip's offline cache. tools/publish_web.sh fills in VERSION and FILES
// (file name -> content hash), so a new version only downloads the files that changed.
// The page itself comes from the network when it can (so the update button gets the
// new version) and from the cache when there's no internet or the wifi is too slow.
const VERSION = "1.16";
const FILES = {"index-v1.16.pck": "c0ae2c5159f5", "index.apple-touch-icon.png": "8c8fd89daab0", "index.audio.position.worklet.js": "8a7370a54ea5", "index.audio.worklet.js": "c55ea38b7dbd", "index.html": "809b44bc9cbb", "index.icon.png": "23ec9d6fd525", "index.js": "304c6a520d2d", "index.png": "7e41bf3051b1", "index.wasm": "83e2f97ab834"};
const CACHE = "spelling-road-" + VERSION;
const PAGE_WAIT_MS = 4000;

function key(name) { return new URL(name + "?h=" + FILES[name], self.registration.scope).href; }

self.addEventListener("install", (event) => {
	event.waitUntil((async () => {
		const cache = await caches.open(CACHE);
		for (const name of Object.keys(FILES)) {
			const k = key(name);
			let hit = await caches.match(k);
			if (!hit) {
				const res = await fetch(new URL(name, self.registration.scope).href, { cache: "no-cache" });
				if (!res.ok) throw new Error("couldn't fetch " + name);
				hit = res;
			}
			await cache.put(k, hit);
		}
		await self.skipWaiting();
	})());
});

self.addEventListener("activate", (event) => {
	event.waitUntil((async () => {
		for (const k of await caches.keys()) {
			if (k.startsWith("spelling-road-") && k !== CACHE) await caches.delete(k);
		}
		await self.clients.claim();
	})());
});

function fileName(url) {
	const u = new URL(url);
	const scope = new URL(self.registration.scope);
	if (u.origin !== scope.origin || !u.pathname.startsWith(scope.pathname)) return null;
	const name = u.pathname.slice(scope.pathname.length) || "index.html";
	return name in FILES ? name : null;
}

async function fromCache(name) {
	return (await caches.open(CACHE)).match(key(name));
}

self.addEventListener("fetch", (event) => {
	const req = event.request;
	if (req.method !== "GET") return;
	if (req.mode === "navigate") {
		event.respondWith((async () => {
			const net = fetch(req);
			const timeout = new Promise((ok) => setTimeout(() => ok(null), PAGE_WAIT_MS));
			try {
				const res = await Promise.race([net, timeout]);
				if (res && res.ok) return res;
			} catch (e) { /* offline */ }
			const cached = await fromCache("index.html");
			return cached || net;
		})());
		return;
	}
	const name = fileName(req.url);
	if (!name) return;
	event.respondWith((async () => (await fromCache(name)) || fetch(req))());
});
