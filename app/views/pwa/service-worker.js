
const CACHE_NAME = "moviesearch-v3";
const PAGE_CACHE = "moviesearch-pages-v3";
const IMAGE_CACHE = "moviesearch-images-v3";

self.addEventListener("install", (event) => {
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys().then((names) =>
      Promise.all(
        names
          .filter(
            (name) =>
              name.startsWith("moviesearch-") &&
              ![CACHE_NAME, PAGE_CACHE, IMAGE_CACHE].includes(name)
          )
          .map((name) => caches.delete(name))
      )
    )
  );

  self.clients.claim();
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  const url = new URL(request.url);

  if (request.method !== "GET") return;

  if (
    url.pathname.startsWith("/users/") ||
    url.pathname.startsWith("/rails/") ||
    url.pathname === "/service-worker" ||
    url.pathname === "/manifest"
  ) return;

  // Cache TMDB movie posters
  if (url.hostname === "image.tmdb.org") {
    event.respondWith(
      caches.open(IMAGE_CACHE).then(async (cache) => {
        const saved = await cache.match(request);
        if (saved) return saved;

        try {
          const response = await fetch(request);
          if (response.ok) {
            await cache.put(request, response.clone());
          }
          return response;
        } catch {
          return new Response("", { status: 503 });
        }
      })
    );
    return;
  }

  // Save and serve the existing homepage
  if (url.origin === self.location.origin && url.pathname === "/") {
    event.respondWith(
      fetch(request)
        .then(async (response) => {
          if (response.ok && !response.redirected) {
            const cache = await caches.open(PAGE_CACHE);
            await cache.put("/", response.clone());
          }
          return response;
        })
        .catch(async () => {
          const cache = await caches.open(PAGE_CACHE);
          return (
            (await cache.match("/")) ||
            new Response("Please visit MovieSearch online once first.", {
              status: 503,
              headers: { "Content-Type": "text/plain" }
            })
          );
        })
    );
    return;
  }

  // Cache JavaScript, CSS and other app assets
  if (
    url.origin === self.location.origin &&
    ["script", "style", "font"].includes(request.destination)
  ) {
    event.respondWith(
      caches.open(CACHE_NAME).then(async (cache) => {
        try {
          const response = await fetch(request);
          if (response.ok) await cache.put(request, response.clone());
          return response;
        } catch {
          return (
            (await cache.match(request)) ||
            new Response("", { status: 503 })
          );
        }
      })
    );
  }
});
