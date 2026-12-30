// Opens HouseTab from files saved on the phone, so it starts at once and works
// without a signal. Changes are fetched meanwhile, for the next time it opens.
const CACHE = 'housetab';
const SITE = self.registration.scope;

const isOurs = (url) => url.startsWith(SITE) && !url.startsWith(`${SITE}__/`);
// These addresses have a version in them, so a saved copy is never out of date.
const isFromGoogle = (url) => /^https:\/\/(www|fonts)\.gstatic\.com\//.test(url);
// Firebase waits for this at every start, but only uses it to sign in with
// Google, Facebook and so on, which HouseTab doesn't offer.
const isNotNeeded = (url) => url.startsWith('https://apis.google.com/');

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(clients.claim()));

self.addEventListener('fetch', (event) => {
  const { method, mode, url } = event.request;
  if (isNotNeeded(url)) return event.respondWith(Response.error());
  if (method !== 'GET') return;
  if (mode === 'navigate' && isOurs(url)) {
    event.respondWith(saved(SITE));
    event.waitUntil(update());
  } else if (isOurs(url) || isFromGoogle(url)) {
    event.respondWith(saved(url));
  }
});

// On a first visit the files have loaded before this script is running, so the
// page sends a list of them.
self.addEventListener('message', (event) => {
  const urls = event.data.filter((url) => isOurs(url) || isFromGoogle(url));
  event.waitUntil(Promise.allSettled(urls.map(saved)));
});

/// The saved file, fetched first if this is the first time it is needed.
async function saved(url) {
  const cache = await caches.open(CACHE);
  const copy = await cache.match(url, { ignoreVary: true });
  if (copy) return copy;
  const response = await fetch(url);
  // Saving can fail when the phone is full. The site still opens then.
  if (response.ok) await keep(cache, url, response.clone()).catch(() => {});
  return response;
}

async function keep(cache, url, response) {
  await cache.put(url, response);
  if (!isFromGoogle(url)) return;
  const name = (address) => address.split('/').pop();
  for (const { url: other } of await cache.keys()) {
    const isOldVersion = other !== url && isFromGoogle(other) && name(other) === name(url);
    if (isOldVersion) await cache.delete(other, { ignoreVary: true });
  }
}

/// Fetches our files again and swaps them all at once, so that two versions
/// never mix. Waits until the app has started, whether or not that worked.
async function update() {
  await new Promise((resolve) => setTimeout(resolve, 5000));
  const cache = await caches.open(CACHE);
  const urls = (await cache.keys()).map(({ url }) => url).filter(isOurs);
  try {
    const files = await Promise.all(urls.map(async (url) => {
      const response = await fetch(url);
      return [url, response.ok && new Response(await response.blob(), response)];
    }));
    for (const [url, file] of files) await (file ? cache.put(url, file) : cache.delete(url));
  } catch {
    // No signal. The files from last time are still there.
  }
}
