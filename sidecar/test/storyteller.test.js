import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  filesFromManifest,
  isChapterHref,
  parseAudioReference,
  progressionFromWatch,
  watchBookOf,
  watchProgressFromProgression,
} from '../storyteller.js';

const device = { id: 'https://watchshelf.example.com', name: 'WatchShelf' };

const mp3Manifest = {
  metadata: { title: 'Two Tracks', author: [{ name: 'A. Writer' }] },
  readingOrder: [
    { href: 'Part%2001.mp3', duration: 100, title: 'Track 1' },
    { href: 'Part%2002.mp3', duration: 50, title: 'Track 2' },
  ],
};

const m4bManifest = {
  metadata: { title: 'One File' },
  readingOrder: [
    { href: '00000-00001.mp3', duration: 60, title: 'Chapter 1' },
    { href: '00001-00001.mp3', duration: 40, title: 'Chapter 2' },
  ],
};

test('manifest tracks become numbered watch files', () => {
  const { tracks, watch } = filesFromManifest(mp3Manifest, 96);
  assert.equal(tracks.length, 2);
  assert.deepEqual(watch.files, [{ ino: '0', duration: 100 }, { ino: '1', duration: 50 }]);
  assert.equal(watch.title, 'Two Tracks');
  assert.equal(watch.author, 'A. Writer');
  assert.equal(watch.kbps, 96);
  for (const f of watch.files) { assert.match(f.ino, /^-?[0-9]{1,20}$/); }
});

test('chapter hrefs from a single m4b are recognised', () => {
  assert.equal(isChapterHref('00003-00001.mp3'), true);
  assert.equal(isChapterHref('Part 01.mp3'), false);
});

test('audio references parse with and without npt', () => {
  assert.deepEqual(parseAudioReference('Book.m4b#t=12.5'), { href: 'Book.m4b', t: 12.5 });
  assert.deepEqual(parseAudioReference('a.mp3#t=npt:3'), { href: 'a.mp3', t: 3 });
  assert.equal(parseAudioReference('chapter.xhtml#char=10'), null);
});

test('a position in the second mp3 becomes whole-book time', () => {
  const { tracks } = filesFromManifest(mp3Manifest);
  const doc = { modified: '2026-12-17T00:00:00.000Z', progression: 0.8, references: ['text.xhtml#char=4', 'Part 02.mp3#t=20'] };
  const got = watchProgressFromProgression(doc, tracks);
  assert.equal(got.progress.currentTime, 120);
  assert.equal(got.progress.duration, 150);
  assert.equal(got.progress.isFinished, false);
  assert.equal(got.progress.lastUpdate, Math.floor(Date.parse(doc.modified) / 1000));
});

test('a position in a single m4b is already whole-book time', () => {
  const { tracks } = filesFromManifest(m4bManifest);
  const got = watchProgressFromProgression({ modified: '2026-12-17T00:00:00Z', progression: 0.7, references: ['My%20Book.m4b#t=70'] }, tracks);
  assert.equal(got.progress.currentTime, 70);
  assert.equal(got.sourceHref, 'My%20Book.m4b');
});

test('watch time is written back into the right mp3', () => {
  const { tracks } = filesFromManifest(mp3Manifest);
  const doc = progressionFromWatch({ currentTime: 120, lastUpdateSec: 1797465600 }, tracks, device);
  assert.deepEqual(doc.references, ['Part%2002.mp3#t=20']);
  assert.equal(doc.progression, 0.8);
  assert.equal(doc.modified, new Date(1797465600 * 1000).toISOString());
  assert.deepEqual(doc.device, device);
});

test('the end of the last mp3 stays in the last file', () => {
  const { tracks } = filesFromManifest(mp3Manifest);
  assert.deepEqual(progressionFromWatch({ currentTime: 150 }, tracks, device).references, ['Part%2002.mp3#t=50']);
});

test('a single m4b needs its own file name before writing', () => {
  const { tracks } = filesFromManifest(m4bManifest);
  assert.equal(progressionFromWatch({ currentTime: 70 }, tracks, device), null);
  const doc = progressionFromWatch({ currentTime: 70, isFinished: true }, tracks, device, 'My%20Book.m4b');
  assert.deepEqual(doc.references, ['My%20Book.m4b#t=70']);
  assert.equal(doc.progression, 1);
});

test('only books with an audiobook reach the watch', () => {
  assert.deepEqual(
    watchBookOf({ uuid: 'abc-1', title: 'T', authors: [{ name: 'X' }, { name: 'Y' }], audiobook: { missing: 0 } }),
    { id: 'abc-1', title: 'T', author: 'X, Y' },
  );
  assert.equal(watchBookOf({ uuid: 'abc-2', title: 'Ebook only', audiobook: null }), null);
  assert.equal(watchBookOf({ uuid: 'abc-3', title: 'Gone', audiobook: { missing: 1 } }), null);
});
