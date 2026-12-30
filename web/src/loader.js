// A plain script in the head, before the engine begins: a module would come after its first downloads.
// The page side of game/core/files.gd: `kalkune.load(url, how, done)` with done(bytes | null, error); `progress()` = the
// part 0..1 of all bytes asked for that is here; `task(file, message, done)`: a worker file with a state of its own (one
// worker for each file), `message` = JSON; it answers { id, bytes, error }. `page(lang, title, lost, reload)`: the texts of the
// page itself; `lost` and `reload` stand there when the graphics card restarted, because the engine cannot draw then.
// Of game/territory/files.gd: `kalkune.tile(name, done)` gives a number for `kalkune.drop(number)`.
// The site has a worker of its own: it keeps the triangles for the destruction, `ask(json, done)`.
import { createGet, patient } from './again.js';
import { createAudio } from './audio.js';
import { createEarly, steady } from './crew.js';
import { browser, createFaults, listen } from './faults.js';
import { pageLink } from './link.js';
import { createKept, stored } from './kept.js';
import { createMenuSound } from './menuSound.js';
import { install as count } from './pipelines.js';
import { install as filter } from './glState.js';
import { install } from './shaders.js';
import { recall } from './shaderStore.js';
import { createSounds } from './sounds.js';
import { createStages } from './stages.js';

const WORKERS = 2, TILE_WORKERS = (navigator.hardwareConcurrency ?? 8) < 6 ? 1 : 2;
const workers = [], tiles = [], waiting = new Map(), own = new Map(), sizes = new Map();
// ?tiles=<address> takes the streamed files of another host
const host = new URLSearchParams(location.search).get('tiles') ?? undefined;
let formats = null;      // of the pictures: what the graphics card reads (basis.js)
let last = 0, home = null, words = window.FRONT_WORDS;      // of shell.html, until the engine tells its own

// the reports for the server: the worker of the link sends them
const VERSION = '__VERSION__';      // tools/build.sh writes the commit
const faults = createFaults({ send: (text) => { const { link } = window.kalkune; if (link.state() !== 1) return false; link.text(text); return true; } });
listen(window, faults.note);

const once = window.fetch.bind(window);      // asks one time only
const stages = createStages(), kept = createKept({ base: document.baseURI, fetch: once, first: true });
const asks = createGet({ fetch: once, kept, seen: stages.seen });
const get = (...how) => asks(...how).catch((e) => { faults.note('error', `file: ${e.message}`); throw e; }), soundOf = createSounds({ dir: new URL('models/sfx', document.baseURI).href, get });
const make = (file) => steady(new URL(file, document.baseURI), (url) => new Worker(url, { type: 'module' }), { lost: (url) => missing(url.pathname.split('/').pop()) });
function missing(file) {
  faults.note('error', `file: ${file} did not load`);
  stop(words.failed.replace('{why}', file));
}
let started = false;      // the game runs: a file that comes late is no fault, the workers ask until it is here

// the engine loads itself with these
window.fetch = stored(patient(once), kept, stages.seen);

function worker(file = 'unpackWorker.js') {
  const w = make(file);
  w.onmessage = ({ data: { id, bytes, error, url, got, total, here, seen } }) => {
    if (seen) { stages.seen(seen); return; }
    if (here) { stages.mark('here'); early.go(); return; }
    if (url) { sizes.set(url, [Math.min(got, total), total]); return; }
    if (w === home) stages.mark('site');
    const done = waiting.get(id);
    if (!waiting.delete(id)) return;
    done(bytes ?? null, error ?? '');
  };
  return w;
}

// `key` = 'how url' for a file, 'tile name' for a pack of the territory
const early = createEarly((key, done) => {
  const at = key.indexOf(' '), how = key.slice(0, at), what = key.slice(at + 1);
  if (how === 'tile') askTile(what, done); else ask(what, how, done);
});
function ask(url, how, done) {
  if (workers.length < WORKERS) workers.push(worker());
  waiting.set(++last, done);
  workers[last % workers.length].postMessage({ id: last, url: new URL(url, document.baseURI).href, how, patient: started, formats });
}
function askTile(name, done) {
  if (tiles.length < TILE_WORKERS) tiles.push(worker('tileWorker.js'));
  waiting.set(++last, done);
  tiles[last % tiles.length].postMessage({ id: last, name, models: new URL('models', document.baseURI).href, host, formats });
}

// before the listener of the engine, which only has an English alert()
window.addEventListener('webglcontextlost', (e) => {
  if (e.target.id !== 'canvas') return;
  e.preventDefault();
  e.stopImmediatePropagation();
  faults.note('error', `graphics: the context was lost: ${e.statusMessage || 'no reason'}`);
  stop(words.lost);
}, true);

/** Nothing goes on without a reload. */
function stop(text) {
  if (document.getElementById('stop')) return;
  document.exitPointerLock?.();
  const box = document.body.appendChild(document.createElement('div')), button = document.createElement('button');
  box.id = 'stop';
  box.style.cssText = 'position:fixed;z-index:9;text-align:center;padding:24px;inset:0;display:grid;place-content:center;justify-items:center;gap:24px;background:#0b1210;color:#f6e9c6;font:24px/1.6 "Kalkune Front",sans-serif';
  button.style.cssText = 'padding:10px 28px;font:inherit;color:#0b1210;background:#d9b45f;border:0;cursor:pointer';
  button.textContent = words.reload;
  button.onclick = () => location.reload();
  box.append(text, button);
  button.focus();
}

// The browser refuses the pointer for a second after Esc and in a page without the focus. The menu sees that and stays, so
// the refusal is no error.
const lock = Element.prototype.requestPointerLock;
Element.prototype.requestPointerLock = function (...how) { return lock.apply(this, how)?.catch(() => {}); };

// The engine asks twice if there is WebGL, with a canvas that it forgets. The browser took these contexts away some seconds later, while the
// driver compiled, and the tab stood for 0.6 to 0.9 s. So they go at once.
const context = HTMLCanvasElement.prototype.getContext;
HTMLCanvasElement.prototype.getContext = function (kind, ...how) {
  const c = context.call(this, kind, ...how);
  if (c && kind.startsWith('webgl') && !this.isConnected) setTimeout(() => c.getExtension('WEBGL_lose_context')?.loseContext());
  return c;
};

// before the queue: it uses the functions that it finds
// ?plainshaders = the page without both, to look for the cause of a fault in another browser
const plain = new URLSearchParams(location.search).has('plainshaders') || !window.WebGL2RenderingContext;
// ?pipelines = count the pipelines of the frames (tools/pipelines.mjs); first of all, so it sees the calls that the browser gets
const pipelines = !plain && new URLSearchParams(location.search).has('pipelines') ? count(WebGL2RenderingContext.prototype) : null;
if (!plain) filter(WebGL2RenderingContext.prototype);
const collect = new URLSearchParams(location.search).has('collect');
const programs = plain ? null : install(WebGL2RenderingContext.prototype, collect ? { collect } : { early: recall() });
if (programs) {
  const frame = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => frame((t) => { programs.card.start(); f(t); });
}

const front = createMenuSound({ read: (file) => soundOf(file, true) });

window.kalkune = {
  /** The volume of the sound behind the first page, 0 = none (game/menu/menu.gd). */
  front: (volume) => front.set(volume),
  /** The numbers of the server for the first page: `done(text)` when they come within 3 s, else nothing happens. */
  health(url, done) {
    once(url, { signal: AbortSignal.timeout(3000), cache: 'no-store', credentials: 'omit' }).then((r) => (r.ok ? r.text() : '')).then((text) => { if (text) done(text); }, () => {});
  },
  // of game/audio/audio.gd
  audio: createAudio({ read: soundOf }),
  // of game/net/link.gd: the worker starts now, a page that stands still later cannot start one
  link: pageLink(make('linkWorker.js')),
  /** The programs of the graphics card that a picture waits for. */
  shaders: () => programs?.waiting() ?? 0,
  /** True = the next picture shows more, without a new program. */
  due: () => programs?.due() ?? false,
  /** True = the graphics process has no program to end now, and gets none for 0.2 s: the moment to read a picture. */
  quiet: () => programs?.quiet() ?? true,
  /** The ms of the graphics card for a frame; 0 = no new answer, -1 = the browser does not tell it (cardTime.js). */
  card: () => programs?.card.ms() ?? -1,
  /** The ms that the page itself works in a frame. */
  work: () => programs?.card.page() ?? 0,
  programs, pipelines,
  // of game/net/report.gd
  faults: {
    note(kind, text, n) {
      const more = kind === 'load' ? ` ${stages.text(programs?.made())} page=${(performance.now() / 1000).toFixed(1)} s version=${VERSION} on ${browser(navigator.userAgent)}`
        : kind === 'perf' && performance.memory ? ` heap=${performance.memory.usedJSHeapSize >> 20}MB` : '';
      faults.note(kind, text + more, n);
    },
    open: faults.open,
  },
  // of game/core/occlusion.gd
  occlusion: programs?.occlusion ?? null,
  /** JSON: `wanted` of basis.js; before the first `load`. */
  formats(json) { formats = JSON.parse(json); },
  ask(json, done) {
    waiting.set(++last, done);
    home.postMessage({ id: last, ask: json });
  },
  load(url, how, done) {
    if (how === 'site') {
      home ??= worker();
      waiting.set(++last, done);
      home.postMessage({ id: last, url: new URL(url, document.baseURI).href, how, formats });
      return;
    }
    if (!early.take(`${how} ${url}`, done)) ask(url, how, done);
  },
  /** JSON of ['how url' or 'tile name', …]: the files of the start, in the order in which the game needs them. */
  begin(list) { stages.mark('engine'); early.begin(JSON.parse(list)); },
  /** The words of a note, a title or a person for a screen reader: the canvas has none. */
  say(text) {
    let box = document.getElementById('said');
    if (!box) {
      box = Object.assign(document.createElement('div'), { id: 'said' });
      box.setAttribute('role', 'status');
      box.style.cssText = 'position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap';
      document.body.append(box);
    }
    box.textContent = text;
  },
  /** The first picture is there. */
  started() {
    started = true;
    programs?.play();
    setTimeout(kept.clean, 20000);      // the files of older releases
  },
  /** A file that the game cannot start without did not come. */
  stop,
  task(file, message, done) {
    if (!own.has(file)) own.set(file, worker(file));
    waiting.set(++last, done);
    own.get(file).postMessage({ ...JSON.parse(message), id: last, base: document.baseURI });
  },
  page(lang, title, lost, reload, failed) {
    document.documentElement.lang = lang;
    document.title = title;
    words = { lost, reload, failed };
  },
  progress() {
    let got = 0, total = 0;
    for (const [g, t] of sizes.values()) { got += g; total += t; }
    return total ? got / total : 0;
  },
  tile(name, done) {
    if (early.take(`tile ${name}`, done)) return 0;
    askTile(name, done);
    return last;
  },
  /** A part of a pack: the game copies only what it needs now, 37 MB in one frame stop the picture. */
  part: (buffer, at, n) => new Uint8Array(buffer, at, n),
  drop(id) {
    if (waiting.delete(id)) for (const w of tiles) w.postMessage({ drop: id });
  },
};
