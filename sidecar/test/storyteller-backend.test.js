// BACKEND=storyteller end to end against a fake Storyteller server: login,
// book lists, the track list, a real ffmpeg chunk, and positions both ways.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { spawn, spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sidecarTmpdir } from './sidecar-tmpdir.js';

const SERVER = fileURLToPath(new URL('../server.js', import.meta.url));
const TOKEN = 'st-session-token';
const BOOK = '11111111-2222-4333-8444-555555555555';
const M4B_BOOK = '66666666-7777-4888-8999-aaaaaaaaaaaa';
const hasFfmpeg = spawnSync('ffmpeg', ['-version']).status === 0;
const calls = [];
let posted = null;
let st, side, base, work, sideTmp, audio, sideError = '';
const listen = server => new Promise(resolve => server.listen(0, '127.0.0.1', () => resolve(server.address().port)));

const books = [
  { uuid: BOOK, title: 'Bravo', authors: [{ uuid: 'auth-1', name: 'Ann Writer' }], series: [{ uuid: 'ser-1', name: 'Saga' }],
    collections: [], audiobook: { uuid: 'ab-1', missing: 0 },
    position: { locator: { locations: { totalProgression: 0.4 } }, timestamp: 1797465600000 }, status: { name: 'Reading' } },
  { uuid: M4B_BOOK, title: 'Alpha', authors: [{ uuid: 'auth-2', name: 'Bo Author' }], series: [], collections: [{ uuid: 'col-1', name: 'Garmin' }],
    audiobook: { uuid: 'ab-2', missing: 0 }, position: null, status: null },
  { uuid: 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff', title: 'Ebook only', authors: [], audiobook: null },
];

before(async () => {
  work = mkdtempSync(join(tmpdir(), 'watchshelf-st-test-'));
  if (hasFfmpeg) {
    const input = join(work, 'input.mp3');
    const made = spawnSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-f', 'lavfi', '-i', 'sine=frequency=440:duration=4', input]);
    assert.equal(made.status, 0, made.stderr.toString());
    audio = readFileSync(input);
  }
  st = http.createServer((req, res) => {
    calls.push({ method: req.method, path: req.url, auth: req.headers.authorization });
    const send = (body, status = 200) => res.writeHead(status, { 'Content-Type': 'application/json' }).end(JSON.stringify(body));
    if (req.url === '/api/token' && req.method === 'POST') {
      let b = '';
      req.on('data', c => { b += c; });
      req.on('end', () => {
        const f = new URLSearchParams(b);
        if (f.get('username') === 'reader' && f.get('password') === 'pw') { send({ access_token: TOKEN, token_type: 'bearer' }); } else { send({}, 401); }
      });
      return;
    }
    if (req.headers.authorization !== `Bearer ${TOKEN}`) { send({ message: 'unauthorized' }, 401); return; }
    if (req.url === '/api/v2/books') { send(books); return; }
    if (req.url === `/api/v2/books/${BOOK}/listen/manifest.json`) {
      send({ metadata: { title: 'Bravo', author: [{ name: 'Ann Writer' }] }, readingOrder: [
        { href: 'Part%2001.mp3', duration: 100 }, { href: 'Part%2002.mp3', duration: 50 }] });
      return;
    }
    if (req.url === `/api/v2/books/${M4B_BOOK}/listen/manifest.json`) {
      send({ metadata: { title: 'Alpha' }, readingOrder: [{ href: '00000-00001.mp3', duration: 60 }, { href: '00001-00001.mp3', duration: 40 }] });
      return;
    }
    if (req.url === `/api/v3/books/${BOOK}/progress?format=audiobook` && req.method === 'GET') {
      send({ modified: '2026-12-16T00:00:00.000Z', progression: 0.8, device: { id: 'https://x.example', name: 'Phone' }, references: ['Part%2002.mp3#t=20'] });
      return;
    }
    if (req.url === `/api/v3/books/${M4B_BOOK}/progress?format=audiobook` && req.method === 'GET') { send({ message: 'none' }, 404); return; }
    if (req.url.startsWith(`/api/v3/books/${BOOK}/progress?format=audiobook`) && req.method === 'POST') {
      let b = '';
      req.on('data', c => { b += c; });
      req.on('end', () => { posted = JSON.parse(b); send(posted, 201); });
      return;
    }
    if (req.url === `/api/v2/books/${BOOK}/listen/Part%2002.mp3` && audio) {
      res.writeHead(200, { 'Content-Type': 'audio/mpeg', 'Content-Length': audio.length }).end(audio);
      return;
    }
    send({ message: 'missing' }, 404);
  });
  const stPort = await listen(st);
  const probe = http.createServer();
  const sidePort = await listen(probe);
  await new Promise(resolve => probe.close(resolve));
  base = `http://127.0.0.1:${sidePort}`;
  sideTmp = sidecarTmpdir();
  side = spawn(process.execPath, [SERVER], {
    env: { ...process.env, BACKEND: 'storyteller', STORYTELLER_URL: `http://127.0.0.1:${stPort}`, ABS_URL: '', PORT: String(sidePort),
      BIND: '127.0.0.1', BASE_PATH: '', SESSIONS_FILE: '', TMPDIR: sideTmp },
    stdio: ['ignore', 'ignore', 'pipe'],
  });
  side.stderr.on('data', chunk => { sideError += chunk; });
  for (let attempt = 0; attempt < 100; attempt++) {
    try { if ((await fetch(`${base}/health`)).ok) return; } catch {}
    if (side.exitCode !== null) throw new Error(sideError);
    await new Promise(resolve => setTimeout(resolve, 50));
  }
  throw new Error(`sidecar did not become ready: ${sideError}`);
});

after(async () => {
  if (side && side.exitCode === null) {
    const stopped = new Promise(resolve => side.once('exit', resolve));
    side.kill();
    await stopped;
  }
  if (st) await new Promise(resolve => st.close(resolve));
  if (work) rmSync(work, { recursive: true, force: true });
  if (sideTmp) rmSync(sideTmp, { recursive: true, force: true });
});

let sid;
const get = (path) => fetch(`${base}${path}${path.includes('?') ? '&' : '?'}token=${encodeURIComponent(sid)}`);

test('login keeps the Storyteller token in the sidecar', async () => {
  const bad = await fetch(`${base}/login`, { method: 'POST', body: JSON.stringify({ username: 'reader', password: 'nope' }) });
  assert.equal(bad.status, 401);
  const r = await fetch(`${base}/login`, { method: 'POST', body: JSON.stringify({ username: 'reader', password: 'pw' }) });
  assert.equal(r.status, 200);
  sid = (await r.json()).user.token;
  assert.ok(sid && sid !== TOKEN);
});

test('an unknown session is refused without reaching Storyteller', async () => {
  const before = calls.length;
  const r = await fetch(`${base}/libraries?token=not-a-session`);
  assert.equal(r.status, 401);
  assert.equal(calls.length, before);
});

test('one library, audio books only, sorted, with groups and filters', async () => {
  assert.deepEqual((await (await get('/libraries')).json()).libraries.map(l => l.id), ['storyteller']);
  const list = (await (await get('/list?lib=storyteller')).json()).books;
  assert.deepEqual(list.map(b => b.title), ['Alpha', 'Bravo']);
  assert.deepEqual((await (await get('/list?lib=storyteller&series=ser-1')).json()).books.map(b => b.id), [BOOK]);
  assert.deepEqual((await (await get('/list?lib=storyteller&collection=col-1')).json()).books.map(b => b.id), [M4B_BOOK]);
  assert.deepEqual((await (await get('/list?lib=storyteller&author=auth-2')).json()).books.map(b => b.id), [M4B_BOOK]);
  assert.deepEqual((await (await get('/authors?lib=storyteller')).json()).authors.map(a => a.name), ['Ann Writer', 'Bo Author']);
  assert.deepEqual((await (await get('/collections?lib=storyteller')).json()).collections, [{ id: 'col-1', name: 'Garmin' }]);
  assert.deepEqual((await (await get('/continue?lib=storyteller')).json()).books.map(b => b.id), [BOOK]);
});

test('files list numbered tracks with the saved position in whole-book seconds', async () => {
  const d = await (await get(`/files?item=${BOOK}`)).json();
  assert.deepEqual(d.files, [{ ino: '0', duration: 100 }, { ino: '1', duration: 50 }]);
  assert.equal(d.progress.currentTime, 120);
  assert.equal(d.progress.duration, 150);
  assert.deepEqual(await (await get(`/progress?item=${M4B_BOOK}`)).json(), {});
});

test('a watch position goes to Storyteller as a standard v3 audiobook position', async () => {
  const r = await fetch(`${base}/progress?token=${sid}`, { method: 'POST', body: JSON.stringify({ itemId: BOOK, currentTime: 110, duration: 150, lastUpdateSec: 1797552000 }) });
  assert.equal(r.status, 200);
  assert.deepEqual(posted.references, ['Part%2002.mp3#t=10']);
  assert.equal(posted.modified, new Date(1797552000 * 1000).toISOString());
  assert.equal(posted.device.name, 'Garmin watch');
});

test('a single-m4b book with no saved position is not written blind', async () => {
  const r = await fetch(`${base}/progress?token=${sid}`, { method: 'POST', body: JSON.stringify({ itemId: M4B_BOOK, currentTime: 30 }) });
  assert.equal(r.status, 409);
});

test('a chunk is cut from the Storyteller listen route', { skip: !hasFfmpeg }, async () => {
  const r = await get(`/transcode?item=${BOOK}&file=1&fmt=mp3&start=0&end=2&speed=100`);
  assert.equal(r.status, 200, await r.clone().text());
  assert.equal(r.headers.get('content-type'), 'audio/mpeg');
  assert.ok((await r.arrayBuffer()).byteLength > 1000);
  assert.ok(calls.some(c => c.path === `/api/v2/books/${BOOK}/listen/Part%2002.mp3` && c.auth === `Bearer ${TOKEN}`));
  assert.equal((await get(`/transcode?item=${BOOK}&file=7&fmt=mp3&start=0&end=2&speed=100`)).status, 404);
});
