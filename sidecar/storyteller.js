// Storyteller mapping for the WatchShelf sidecar (work in progress).
//
// Pure functions only: they turn Storyteller API answers into the shapes the
// watch already understands, and back. No network here, so they can be tested
// without a server. Wiring them into server.js's routes is the next step (see
// docs/storyteller-plan.md).
//
// Storyteller facts these rely on (checked against andre5542/storyteller):
// - GET /api/v2/books/{id}/listen/manifest.json is a Readium audiobook
//   manifest; readingOrder[] has {href, duration, title}. For a single .m4b the
//   hrefs are per-chapter files the server cuts on request (00000-00001.mp3).
// - GET/POST /api/v3/books/{id}/progress?format=audiobook carries a position
//   as references: ["<audio file href>#t=<seconds>"], where the href names the
//   audiobook's own files (for a single .m4b, the .m4b itself, with the time
//   from the start of the whole book).

// The watch's file ids must match /^-?[0-9]{1,20}$/ (they were ABS inodes),
// so a track is named by its index in readingOrder.
export function filesFromManifest(manifest, kbps) {
  const order = Array.isArray(manifest && manifest.readingOrder) ? manifest.readingOrder : [];
  const tracks = order
    .filter((l) => l && typeof l.href === 'string')
    .map((l) => ({ href: l.href, duration: Number(l.duration) > 0 ? Number(l.duration) : 0, title: l.title || '' }));
  const meta = (manifest && manifest.metadata) || {};
  const title = typeof meta.title === 'string' ? meta.title : (meta.title && Object.values(meta.title)[0]) || 'Book';
  return {
    tracks,
    watch: {
      title,
      author: authorName(meta.author),
      files: tracks.map((t, i) => ({ ino: String(i), duration: t.duration })),
      kbps,
    },
  };
}

function authorName(a) {
  if (!a) { return ''; }
  const list = Array.isArray(a) ? a : [a];
  return list.map((x) => (typeof x === 'string' ? x : (x && (typeof x.name === 'string' ? x.name : x.name && Object.values(x.name)[0])) || ''))
    .filter(Boolean).join(', ');
}

// Per-chapter files Storyteller cuts from a single .m4b.
export const isChapterHref = (href) => /^\d{5}-00001\.[A-Za-z0-9]+$/.test(href.split('/').pop() || '');

const decode = (s) => { try { return decodeURIComponent(s); } catch (e) { return s; } };
const total = (tracks) => tracks.reduce((s, t) => s + t.duration, 0);

// "Book.m4b#t=12.5" -> {href:"Book.m4b", t:12.5}; null when there is no time.
export function parseAudioReference(ref) {
  if (typeof ref !== 'string') { return null; }
  const hash = ref.indexOf('#');
  if (hash < 0) { return null; }
  const m = /(?:^|&)t=(?:npt:)?([0-9]+(?:\.[0-9]+)?)/.exec(ref.slice(hash + 1));
  if (!m) { return null; }
  return { href: ref.slice(0, hash), t: Number(m[1]) };
}

// A v3 progression document -> the watch's {currentTime,duration,lastUpdate,
// isFinished} in whole-book seconds, or null if it can't be placed.
// Also returns the audio file name the server used, so a single-.m4b book's
// name can be remembered for writing positions back.
export function watchProgressFromProgression(doc, tracks) {
  if (!doc || !Array.isArray(doc.references)) { return null; }
  const dur = total(tracks);
  const lastUpdate = Math.floor((Date.parse(doc.modified) || 0) / 1000);
  for (const r of doc.references) {
    const ref = parseAudioReference(r);
    if (!ref) { continue; }
    const href = decode(ref.href);
    let before = 0;
    for (const t of tracks) {
      if (decode(t.href) === href) {
        return { progress: { currentTime: before + ref.t, duration: dur, lastUpdate, isFinished: doc.progression >= 1 }, sourceHref: ref.href };
      }
      before += t.duration;
    }
    // Not one of the manifest's files: for a single .m4b the reference names
    // the .m4b, whose time is already whole-book time.
    if (tracks.length && tracks.every((t) => isChapterHref(t.href))) {
      return { progress: { currentTime: Math.min(ref.t, dur), duration: dur, lastUpdate, isFinished: doc.progression >= 1 }, sourceHref: ref.href };
    }
  }
  return null;
}

// The watch's POST /progress body -> a v3 progression document, or null when
// the position can't be expressed (a single-.m4b book whose .m4b name isn't
// known yet). m4bHref: the .m4b's own href, when known.
export function progressionFromWatch(body, tracks, device, m4bHref = null) {
  if (!body || typeof body.currentTime !== 'number' || !tracks.length) { return null; }
  const dur = total(tracks);
  const time = Math.max(0, Math.min(body.currentTime, dur));
  const modified = new Date((body.lastUpdateSec > 0 ? body.lastUpdateSec : Date.now() / 1000) * 1000).toISOString();
  const progression = body.isFinished === true ? 1 : dur > 0 ? Math.min(1, time / dur) : 0;
  let ref;
  if (tracks.every((t) => isChapterHref(t.href))) {
    if (!m4bHref) { return null; }
    ref = `${m4bHref}#t=${round(time)}`;
  } else {
    let rest = time;
    let i = 0;
    while (i < tracks.length - 1 && rest >= tracks[i].duration) { rest -= tracks[i].duration; i += 1; }
    ref = `${tracks[i].href}#t=${round(rest)}`;
  }
  return { modified, device, progression, references: [ref] };
}

const round = (n) => Math.round(n * 1000) / 1000;

// A book from GET /api/v2/books -> the watch's {id,title,author}, or null when
// it has no audiobook (the watch can only play audio).
export function watchBookOf(b) {
  if (!b || !b.uuid || !b.audiobook || b.audiobook.missing) { return null; }
  const authors = (b.authors || []).map((a) => a && a.name).filter(Boolean);
  return { id: b.uuid, title: b.title || 'Book', author: authors.join(', ') };
}

// Books from GET /api/v2/books that have an audiobook, each kept with its raw
// record so the group and filter helpers below can read authors, series,
// collections and position without another request.
export function audioBooks(raw) {
  return (Array.isArray(raw) ? raw : [])
    .map((b) => ({ raw: b, book: watchBookOf(b) }))
    .filter((x) => x.book)
    .sort((a, b) => String(a.book.title).localeCompare(String(b.book.title)));
}

// The watch's author/series/collection lists, built from the audio books so
// every row it can open has something to play.
export function groupsFromBooks(books) {
  const tally = (pick) => {
    const m = new Map();
    for (const { raw } of books) {
      for (const g of pick(raw) || []) {
        if (!g || !g.uuid) { continue; }
        const e = m.get(g.uuid) || { id: g.uuid, name: g.name || '?', count: 0 };
        e.count += 1;
        m.set(g.uuid, e);
      }
    }
    return [...m.values()].sort((x, y) => String(x.name).localeCompare(String(y.name)));
  };
  return {
    authors: tally((b) => b.authors),
    series: tally((b) => b.series),
    collections: tally((b) => b.collections).map(({ id, name }) => ({ id, name })),
  };
}

export function filterBooks(books, { author, series, collection } = {}) {
  const has = (list, id) => (list || []).some((g) => g && g.uuid === id);
  return books
    .filter(({ raw }) => (!author || has(raw.authors, author))
      && (!series || has(raw.series, series))
      && (!collection || has(raw.collections, collection)))
    .map((x) => x.book);
}

// Started and not finished: a saved position short of the end, and not marked
// read. Newest position first.
export function continueBooks(books) {
  return books
    .filter(({ raw }) => {
      const p = raw.position;
      if (!p) { return false; }
      const done = ((p.locator || {}).locations || {}).totalProgression;
      const status = String((raw.status || {}).name || '').toLowerCase();
      return !(typeof done === 'number' && done > 0.98) && status !== 'read';
    })
    .sort((a, b) => (Number(b.raw.position.timestamp) || 0) - (Number(a.raw.position.timestamp) || 0))
    .map((x) => x.book);
}
