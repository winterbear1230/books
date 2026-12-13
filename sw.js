/* 우리동네 책찾기 · 서비스 워커
   화면(index.html, app.js, seed-books.js)은 항상 네트워크에서 먼저 받아 최신 상태를 보여주고,
   인터넷이 없을 때만 캐시를 씁니다. 책 목록은 이 기기(localStorage)에 있습니다. */
const CACHE = 'library-bookshelf-v34';
const ASSETS = [
  './',
  './index.html',
  './app.js',
  './libraries-kr.js',
  './seed-books.js',
  './manifest.json',
  './icon.svg',
  './icon-192.png',
  './icon-512.png'
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(ASSETS)).catch(() => {}));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
  );
  self.clients.claim();
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return; // 알라딘 표지·Supabase 는 브라우저가 직접

  e.respondWith(
    fetch(req)
      .then((res) => {
        const copy = res.clone();
        caches.open(CACHE).then((c) => c.put(req, copy)).catch(() => {});
        return res;
      })
      .catch(() => caches.match(req).then((r) => r || caches.match('./index.html')))
  );
});
