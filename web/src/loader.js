// The page side of game/core/files.gd: `kalkune.load(url, how, done)` with done(bytes | null, error). The site has a worker of
// its own: it keeps the triangles for the destruction, `kalkune.cut(json, done)`. `ask(file, message, done)`: a worker file with a
// state of its own (one worker for each file), `message` = JSON; it answers { id, bytes, error }.
const WORKERS = 2;
const workers = [], waiting = new Map(), own = new Map();
let last = 0, home = null;

function worker(file = 'unpackWorker.js') {
  const w = new Worker(new URL(file, document.baseURI), { type: 'module' });
  w.onmessage = ({ data: { id, bytes, error } }) => {
    const done = waiting.get(id);
    waiting.delete(id);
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
      home ??= worker();
      waiting.set(++last, done);
      home.postMessage({ id: last, url: new URL(url, document.baseURI).href, how });
      return;
    }
    if (workers.length < WORKERS) workers.push(worker());
    waiting.set(++last, done);
    workers[last % workers.length].postMessage({ id: last, url: new URL(url, document.baseURI).href, how });
  },
  ask(file, message, done) {
    if (!own.has(file)) own.set(file, worker(file));
    waiting.set(++last, done);
    own.get(file).postMessage({ ...JSON.parse(message), id: last, base: document.baseURI });
  },
};
