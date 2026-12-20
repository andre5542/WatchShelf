// Storyteller backend for the WatchShelf sidecar (BACKEND=storyteller).
//
// Answers the same routes, in the same shapes, as the Audiobookshelf code in
// server.js, so the watch app does not change. server.js hands in what it
// already has (sessions, reply helpers) and picks these handlers when
// BACKEND=storyteller. See docs/storyteller-plan.md.

import { randomUUID } from 'node:crypto';

import {
  audioBooks,
  continueBooks,
  filesFromManifest,
  filterBooks,
  groupsFromBooks,
  isChapterHref,
  progressionFromWatch,
  watchProgressFromProgression,
} from './storyteller.js';

const LIB_ID = 'storyteller';
const TIMEOUT_MS = 8000;
const CACHE_MS = 60 * 1000;

export function storytellerRoutes(d) {
  const { base, ua, kbps, deviceId, sessions, saveSessions, fail, reply, jsonHead, readJson, validId, accessOrReply } = d;
  const headers = (token) => ({ Authorization: `Bearer ${token}`, 'User-Agent': ua });

  async function stFetch(path, token, init = {}) {
    return fetch(`${base}${path}`, { ...init, headers: { ...headers(token), ...(init.headers || {}) }, signal: AbortSignal.timeout(TIMEOUT_MS) });
  }
  async function stJson(path, token) {
    const r = await stFetch(path, token);
    if (!r.ok) { await r.body?.cancel(); const e = new Error('Storyteller ' + r.status); e.status = r.status; throw e; }
    return r.json();
  }
  const failFrom = (res, e) => fail(res, e.status === 401 ? 401 : e.status === 404 ? 404 : 502, String(e.message || 'Storyteller'));

  // Short-lived caches, keyed by the Storyteller token (each user sees their
  // own books and positions) and by book.
  const bookCache = new Map();    // token -> {at, books}
  const trackCache = new Map();   // bookId -> {at, tracks}
  const m4bNames = new Map();     // bookId -> the .m4b's own href, learned from a saved position

  async function books(token) {
    const c = bookCache.get(token);
    if (c && Date.now() - c.at < CACHE_MS) { return c.books; }
    const list = audioBooks(await stJson('/api/v2/books', token));
    bookCache.set(token, { at: Date.now(), books: list });
    return list;
  }
  async function tracks(bookId, token) {
    const c = trackCache.get(bookId);
    if (c && Date.now() - c.at < CACHE_MS * 10) { return c; }
    const manifest = await stJson(`/api/v2/books/${encodeURIComponent(bookId)}/listen/manifest.json`, token);
    const t = { at: Date.now(), ...filesFromManifest(manifest, kbps) };
    trackCache.set(bookId, t);
    return t;
  }
  async function savedProgression(bookId, token) {
    const r = await stFetch(`/api/v3/books/${encodeURIComponent(bookId)}/progress?format=audiobook`, token);
    if (r.status === 404) { await r.body?.cancel(); return null; }
    if (!r.ok) { await r.body?.cancel(); const e = new Error('Storyteller ' + r.status); e.status = r.status; throw e; }
    return r.json();
  }
  async function watchProgress(bookId, token, t) {
    const doc = await savedProgression(bookId, token);
    const got = doc ? watchProgressFromProgression(doc, t.tracks) : null;
    if (got && !t.tracks.some((x) => x.href === got.sourceHref)) { m4bNames.set(bookId, got.sourceHref); }
    return got ? got.progress : null;
  }

  // The handlers below all start the same way as server.js's: a token (the
  // watch's opaque session id) turned into the user's Storyteller token.
  const withAccess = (fn) => async (req, res, u) => {
    const token = u.searchParams.get('token');
    if (!token) { fail(res, 400, 'bad params'); return; }
    const access = await accessOrReply(token, (code, msg) => fail(res, code, msg));
    if (!access) { return; }
    try { await fn(req, res, u, access); } catch (e) { failFrom(res, e); }
  };

  // POST /login {username,password} -> Storyteller's POST /api/token. The
  // watch keeps an opaque session id; the Storyteller token stays here.
  function login(req, res) {
    readJson(req, async (body) => {
      if (!body || typeof body.username !== 'string' || typeof body.password !== 'string') { fail(res, 400, 'bad body'); return; }
      try {
        const form = new URLSearchParams({ username: body.username, password: body.password });
        const r = await fetch(`${base}/api/token`, { method: 'POST', headers: { 'User-Agent': ua, 'Content-Type': 'application/x-www-form-urlencoded' }, body: form, signal: AbortSignal.timeout(TIMEOUT_MS) });
        if (!r.ok) { await r.body?.cancel(); fail(res, r.status === 401 ? 401 : 502, 'login ' + r.status); return; }
        const access = ((await r.json()) || {}).access_token;
        if (!access) { fail(res, 502, 'no token'); return; }
        const sid = randomUUID();
        sessions[sid] = { access, refresh: null, user: body.username, backend: 'storyteller' };
        saveSessions();
        res.writeHead(200, jsonHead).end(JSON.stringify({ user: { token: sid } }));
      } catch (e) { fail(res, 502, 'Storyteller unreachable'); }
    });
  }

  // Storyteller has one library.
  const libraries = withAccess(async (req, res) => {
    res.writeHead(200, jsonHead).end(JSON.stringify({ libraries: [{ id: LIB_ID, name: 'Storyteller', mediaType: 'book', sourceMediaType: 'book' }] }));
  });

  const list = withAccess(async (req, res, u, access) => {
    const q = (k) => { const v = u.searchParams.get(k); return v && validId(v) ? v : null; };
    const out = filterBooks(await books(access), { author: q('author'), series: q('series'), collection: q('collection') });
    res.writeHead(200, jsonHead).end(JSON.stringify({ books: out }));
  });

  const continueListening = withAccess(async (req, res, u, access) => {
    res.writeHead(200, jsonHead).end(JSON.stringify({ books: continueBooks(await books(access)) }));
  });

  const group = (key) => withAccess(async (req, res, u, access) => {
    res.writeHead(200, jsonHead).end(JSON.stringify({ [key]: groupsFromBooks(await books(access))[key] }));
  });

  const files = withAccess(async (req, res, u, access) => {
    const item = u.searchParams.get('item');
    if (!item || !validId(item)) { fail(res, 400, 'bad params'); return; }
    const t = await tracks(item, access);
    const progress = await watchProgress(item, access, t);
    reply(res, `files_${item}`, { ...t.watch, progress });
  });

  const progressRead = withAccess(async (req, res, u, access) => {
    const item = u.searchParams.get('item');
    if (!item || !validId(item)) { fail(res, 400, 'bad params'); return; }
    const p = await watchProgress(item, access, await tracks(item, access));
    res.writeHead(200, jsonHead).end(JSON.stringify(p || {}));
  });

  // POST /progress {itemId,currentTime,duration,lastUpdateSec,isFinished} ->
  // Storyteller's standard v3 progress, so every other device follows.
  function progress(req, res, u) {
    const token = u.searchParams.get('token');
    if (!token) { fail(res, 400, 'bad params'); return; }
    readJson(req, async (body) => {
      if (!body || typeof body.itemId !== 'string' || !validId(body.itemId) || typeof body.currentTime !== 'number') { fail(res, 400, 'bad body'); return; }
      const access = await accessOrReply(token, (code, msg) => fail(res, code, msg));
      if (!access) { return; }
      try {
        const t = await tracks(body.itemId, access);
        if (t.tracks.every((x) => isChapterHref(x.href)) && !m4bNames.has(body.itemId)) {
          await watchProgress(body.itemId, access, t);   // learns the .m4b's name if a position exists
        }
        const doc = progressionFromWatch(body, t.tracks, { id: deviceId, name: 'Garmin watch' }, m4bNames.get(body.itemId) || null);
        if (!doc) { fail(res, 409, 'position cannot be saved for this book yet'); return; }
        const r = await stFetch(`/api/v3/books/${encodeURIComponent(body.itemId)}/progress?format=audiobook`, access, {
          method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(doc),
        });
        await r.body?.cancel();
        // 409: another device saved a newer position. Not an error for the
        // watch, which reads the newer one before playing.
        if (r.ok || r.status === 409) { res.writeHead(200, jsonHead).end(JSON.stringify({ ok: true, stale: r.status === 409 })); return; }
        fail(res, r.status === 401 ? 401 : 502, 'Storyteller ' + r.status);
      } catch (e) { failFrom(res, e); }
    });
  }

  // The audio file ffmpeg reads for /transcode: track `file` (an index) of the
  // book's listen manifest. null when there is no such track.
  async function trackUrl(item, file, access) {
    const t = await tracks(item, access);
    const track = t.tracks[Number(file)];
    if (!track) { return null; }
    const dec = (s) => { try { return decodeURIComponent(s); } catch (e) { return s; } };
    const href = track.href.split('/').map((s) => encodeURIComponent(dec(s))).join('/');
    return `${base}/api/v2/books/${encodeURIComponent(item)}/listen/${href}`;
  }
  const coverUrl = (item) => `${base}/api/v2/books/${encodeURIComponent(item)}/cover?audio&format=jpeg&w=256&h=256`;

  return { login, libraries, list, continueListening, authors: group('authors'), series: group('series'), collections: group('collections'), files, progressRead, progress, trackUrl, coverUrl };
}
