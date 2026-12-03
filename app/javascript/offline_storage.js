const DB_NAME = "MovieSearchOffline";
const STORE_NAME = "movies";
const SEARCH_STORE = "searches";
const IMAGE_CACHE = "moviesearch-images-v3";

// Open IndexedDB
function openMovieDatabase() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 2);

    request.onupgradeneeded = (event) => {
      const db = event.target.result;

      if (!db.objectStoreNames.contains(STORE_NAME)) {
        db.createObjectStore(STORE_NAME, { keyPath: "id" });
      }

      if (!db.objectStoreNames.contains(SEARCH_STORE)) {
        db.createObjectStore(SEARCH_STORE, { keyPath: "query" });
      }
    };

    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

// Normalize search query
function normalizeQuery(query) {
  return query.trim().toLowerCase().replace(/\s+/g, " ");
}

// Save movies
async function saveMoviesOffline(movies) {
  const db = await openMovieDatabase();

  return new Promise((resolve, reject) => {
    const transaction = db.transaction(STORE_NAME, "readwrite");
    const store = transaction.objectStore(STORE_NAME);

    movies.forEach((movie) => store.put(movie));

    transaction.oncomplete = () => {
      db.close();
      resolve();
    };

    transaction.onerror = () => {
      db.close();
      reject(transaction.error);
    };
  });
}

// Retrieve all saved movies
async function getOfflineMovies() {
  const db = await openMovieDatabase();

  return new Promise((resolve, reject) => {
    const transaction = db.transaction(STORE_NAME, "readonly");
    const request = transaction.objectStore(STORE_NAME).getAll();

    request.onsuccess = () => resolve(request.result);

    request.onerror = () => reject(request.error);

    transaction.oncomplete = () => db.close();
  });
}

// Save a search and its matching movie IDs
async function saveSearchOffline(query, movies) {
  const db = await openMovieDatabase();

  return new Promise((resolve, reject) => {
    const transaction = db.transaction(SEARCH_STORE, "readwrite");
    const store = transaction.objectStore(SEARCH_STORE);

    store.put({
      query: normalizeQuery(query),
      movieIds: movies.map((movie) => movie.id),
    });

    transaction.oncomplete = () => {
      db.close();
      resolve();
    };

    transaction.onerror = () => {
      db.close();
      reject(transaction.error);
    };
  });
}

// Retrieve only movies belonging to a specific search
async function getOfflineSearch(query) {
  const db = await openMovieDatabase();

  const search = await new Promise((resolve, reject) => {
    const transaction = db.transaction(SEARCH_STORE, "readonly");
    const request = transaction
      .objectStore(SEARCH_STORE)
      .get(normalizeQuery(query));

    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);

    transaction.oncomplete = () => db.close();
  });

  if (!search) return [];

  const movies = await getOfflineMovies();
  const movieMap = new Map(movies.map((movie) => [movie.id, movie]));

  return search.movieIds.map((id) => movieMap.get(id)).filter(Boolean);
}

// Get the correct poster URL
function getPosterUrl(movie) {
  if (!movie.poster_path) return null;

  return movie.poster_path.startsWith("http")
    ? movie.poster_path
    : `https://image.tmdb.org/t/p/w500${movie.poster_path}`;
}

// Download and cache movie posters
async function cacheMoviePosters(movies) {
  const cache = await caches.open(IMAGE_CACHE);

  for (const movie of movies) {
    const posterUrl = getPosterUrl(movie);

    if (!posterUrl) continue;

    try {
      const response = await fetch(posterUrl);

      if (response.ok) {
        await cache.put(posterUrl, response.clone());
        console.log("Poster cached:", movie.title);
      } else {
        console.log("Poster download failed:", movie.title);
      }
    } catch (error) {
      console.log("Poster caching failed:", movie.title, error);
    }
  }
}

// Display saved movies and posters offline
async function displayOfflineMovies(movies) {
  const grid = document.getElementById("movie-grid");

  if (!grid) return;

  grid.replaceChildren();

  if (movies.length === 0) {
    const message = document.createElement("p");
    message.className = "col-span-full text-center text-gray-400 py-10";
    message.textContent = "No previously saved results for this search.";
    grid.append(message);
    return;
  }

  const cache = await caches.open(IMAGE_CACHE);

  for (const movie of movies) {
    const card = document.createElement("div");

    card.className =
      "bg-gray-900 rounded-xl overflow-hidden border border-gray-800";

    const image = document.createElement("img");

    image.className = "w-full h-64 object-cover";
    image.alt = movie.title || "Movie poster";
    image.loading = "eager";

    const posterUrl = getPosterUrl(movie);

    if (posterUrl) {
      const cachedPoster = await cache.match(posterUrl);

      if (cachedPoster) {
        const imageBlob = await cachedPoster.blob();
        image.src = URL.createObjectURL(imageBlob);
      } else {
        image.alt = `${movie.title || "Movie"} poster unavailable offline`;
      }
    }

    const details = document.createElement("div");
    details.className = "p-3";

    const title = document.createElement("h3");
    title.className = "font-semibold text-white";
    title.textContent = movie.title || "Untitled";

    const rating = document.createElement("p");
    rating.className = "text-yellow-400 text-sm mt-2";
    rating.textContent = `★ ${movie.vote_average || "N/A"}`;

    details.append(title, rating);
    card.append(image, details);
    grid.append(card);
  }

  console.log("Offline movies displayed:", movies.length);
}

// Handle online and offline browsing
async function handleOfflineMovies() {
  const element = document.getElementById("offline-movie-data");

  if (!element) return;

  try {
    const movies = JSON.parse(element.dataset.movies || "[]");
    const query =
      new URLSearchParams(window.location.search).get("query") || "";

    if (navigator.onLine) {
      if (movies.length > 0) {
        await saveMoviesOffline(movies);
        await cacheMoviePosters(movies);

        if (query.trim()) {
          await saveSearchOffline(query, movies);
          console.log("Search saved:", query);
        }
      }
    } else {
      if (query.trim()) {
        const matchingMovies = await getOfflineSearch(query);
        await displayOfflineMovies(matchingMovies);

        console.log("Offline search:", query);
        console.log("Matching movies:", matchingMovies.length);
      } else {
        const savedMovies = await getOfflineMovies();
        await displayOfflineMovies(savedMovies);
      }
    }
  } catch (error) {
    console.error("Offline movie error:", error);
  }
}

// Handle search form submission while offline
document.addEventListener("submit", async function (event) {
  const form = event.target;

  if (!form.matches('form[action="/search"]')) return;
  if (navigator.onLine) return;

  event.preventDefault();

  const input = form.querySelector('[name="query"]');

  if (!input) return;

  const query = input.value.trim();

  if (!query) return;

  const movies = await getOfflineSearch(query);
  await displayOfflineMovies(movies);

  console.log("Offline search:", query);
  console.log("Matching movies:", movies.length);
});

// Make functions available in browser console
window.saveMoviesOffline = saveMoviesOffline;
window.getOfflineMovies = getOfflineMovies;
window.saveSearchOffline = saveSearchOffline;
window.getOfflineSearch = getOfflineSearch;

// Run on page load and when internet connection changes
document.addEventListener("turbo:load", handleOfflineMovies);
window.addEventListener("offline", handleOfflineMovies);
window.cacheMoviePosters = cacheMoviePosters;