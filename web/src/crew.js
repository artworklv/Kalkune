// The workers of the page and the files that they get before the game asks.
//
// `steady(url)` = a worker whose script did not come is made again, and gets the same messages.
// `createEarly` = the files that the game needs later begin when the site is here (the site is needed first, and is a third of all
// bytes). They stay in the page, not in the memory of the engine, which never gets smaller.

/** As a Worker: postMessage, onmessage. `make` = (url) => Worker. */
export function steady(url, make, { sleep = (ms) => new Promise((ok) => { setTimeout(ok, ms); }), tries = 7, lost = () => {} } = {}) {
  let sent = [], worker = null, n = 0;
  const self = {
    onmessage: null,
    postMessage(message, transfer = []) { sent?.push(message); worker?.postMessage(message, transfer); },
  };
  const begin = () => {
    const w = worker = make(url);
    n++;
    w.onmessage = (e) => { sent = null; self.onmessage?.(e); };
    w.onerror = async (e) => {
      // a fault in a script that runs has a text; one that did not load has none
      if (!sent || e.message || w !== worker) return;
      worker = null;
      if (n >= tries) { lost(url); return; }
      await sleep(500 * 2 ** (n - 1));
      begin();
    };
    if (n > 1) for (const m of sent) w.postMessage(m);
  };
  begin();
  return self;
}

/** `start(key, done)` begins the work of a key; `atOnce` = how many of them run side by side. */
export function createEarly(start, { atOnce = 4 } = {}) {
  const jobs = new Map(), queue = [];      // key -> { state, result, done }
  let running = 0, open = false;
  function run(key) {
    const job = jobs.get(key);
    job.running = true;
    running++;
    start(key, (...result) => {
      running--;
      if (job.done) { jobs.delete(key); job.done(...result); } else job.result = result;
      pump();
    });
  }
  function pump() {
    while (open && queue.length && running < atOnce) {
      const key = queue.shift();
      if (jobs.has(key) && !jobs.get(key).running) run(key);
    }
  }
  return {
    begin(keys) { for (const key of keys) if (!jobs.has(key)) { jobs.set(key, { running: false, result: null, done: null }); queue.push(key); } pump(); },
    /** Now: what is needed first is here. */
    go() { open = true; pump(); },
    /** True = `done` gets the result of an early file; one that did not begin yet begins at once. */
    take(key, done) {
      const job = jobs.get(key);
      if (!job || job.done) return false;
      if (job.result) { jobs.delete(key); done(...job.result); return true; }
      job.done = done;
      if (!job.running) run(key);
      return true;
    },
  };
}
