// The page side of game/core/files.gd: `kalkune.load(url, how, done)` with done(bytes | null, error), and of
// game/territory/files.gd: `kalkune.tile(name, done)` gives a number for `kalkune.drop(number)`. The site has a worker of its
// own: it keeps the triangles for the destruction, `kalkune.cut(json, done)`. `ask(file, message, done)`: a worker file with a
// state of its own (one worker for each file), `message` = JSON; it answers { id, bytes, error }.
const WORKERS = 2, TILE_WORKERS = (navigator.hardwareConcurrency ?? 8) < 6 ? 1 : 2;
const workers = [], tiles = [], waiting = new Map(), own = new Map();
// ?tiles=<address> takes the streamed files of another host
const host = new URLSearchParams(location.search).get('tiles') ?? undefined;
let last = 0, home = null;

function worker(file) {
  const w = new Worker(new URL(file, document.baseURI), { type: 'module' });
  w.onmessage = ({ data: { id, bytes, error } }) => {
    const done = waiting.get(id);
    if (!waiting.delete(id)) return;
    done(bytes ?? null, error ?? '');
  };
  return w;
}

window.kalkune = {
  cut(json, done) {
    waiting.set(++last, done);
    home.postMessage({ id: last, ask: json });
  },
  load(url, how, done) {
    if (how === 'site') {
      home ??= worker('unpackWorker.js');
      waiting.set(++last, done);
      home.postMessage({ id: last, url: new URL(url, document.baseURI).href, how });
      return;
    }
    if (workers.length < WORKERS) workers.push(worker('unpackWorker.js'));
    waiting.set(++last, done);
    workers[last % workers.length].postMessage({ id: last, url: new URL(url, document.baseURI).href, how });
  },
  ask(file, message, done) {
    if (!own.has(file)) own.set(file, worker(file));
    waiting.set(++last, done);
    own.get(file).postMessage({ ...JSON.parse(message), id: last, base: document.baseURI });
  },
  tile(name, done) {
    if (tiles.length < TILE_WORKERS) tiles.push(worker('tileWorker.js'));
    waiting.set(++last, done);
    tiles[last % tiles.length].postMessage({ id: last, name, models: new URL('models', document.baseURI).href, host });
    return last;
  },
  /** A part of a pack: the game copies only what it needs now, 37 MB in one frame stop the picture. */
  part: (buffer, at, n) => new Uint8Array(buffer, at, n),
  drop(id) {
    if (waiting.delete(id)) for (const w of tiles) w.postMessage({ drop: id });
  },
};
