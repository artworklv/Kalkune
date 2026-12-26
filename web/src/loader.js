// The page side of game/core/files.gd: `kalkune.load(url, how, done)` with done(bytes | null, error). The site has a worker of
// its own: it keeps the triangles for the destruction, `kalkune.ask(json, done)`.
const WORKERS = 2;
const workers = [], waiting = new Map();
let last = 0, home = null;

function worker() {
  const w = new Worker(new URL('unpackWorker.js', document.baseURI), { type: 'module' });
  w.onmessage = ({ data: { id, bytes, error } }) => {
    const done = waiting.get(id);
    waiting.delete(id);
    done(bytes ?? null, error ?? '');
  };
  return w;
}

window.kalkune = {
  ask(json, done) {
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
};
