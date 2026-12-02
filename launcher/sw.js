// Service worker for the installable app (PWA).
// It deliberately caches nothing: games and the launcher always come from the
// network, so a new build is never hidden behind an old cached copy. It only
// answers page loads, to show a small offline message instead of Chrome's
// error page. Everything else (engine, game data) goes straight to the network.

const OFFLINE_PAGE = `<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Offline</title></head>
<body style="margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:18px;background:#0f0d17;color:#f2eff8;font:17px system-ui,sans-serif;text-align:center;padding:24px;box-sizing:border-box">
<div style="font-size:24px;font-weight:700">You're offline</div>
<div style="color:#a49cb8">The games need an internet connection.</div>
<button onclick="location.reload()" style="font:600 16px system-ui,sans-serif;padding:12px 22px;border:0;border-radius:12px;background:#ff4f7b;color:#fff">Try again</button>
</body></html>`;

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

self.addEventListener("fetch", (event) => {
  if (event.request.mode !== "navigate") return;
  event.respondWith(
    fetch(event.request).catch(() =>
      new Response(OFFLINE_PAGE, { headers: { "Content-Type": "text/html; charset=utf-8" } })
    )
  );
});
