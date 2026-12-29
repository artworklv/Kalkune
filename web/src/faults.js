// What this page tells the server about its faults and its speed (the message `clog`), so that a fault of a player is found without him.
// game/net/report.gd gives the errors of the engine and the numbers, this file adds those of the browser. It sends by itself, through the
// worker of the link: so the last fault of a page whose engine stopped goes out too.
//
// It costs nothing while nothing happens, and it cannot flood: one message in PAUSE ms, MOST in a visit, equal texts as one with their
// number. A text that went out waits AGAIN ms before it goes again, then twice as long, so a fault of each frame leaves room for others.
const PAUSE = 5000, MOST = 40, KEPT = 24, AGAIN = 60000, LONG = 300;
const SPARE = 15;                // the last messages are not for the speed
const ORDER = ['load', 'error', 'warn', 'perf'];

/** A text without what is nobody's business: the query of an address (names, places of tests), hosts and long secrets. */
export const clean = (text) => String(text)
  .replace(/\b(?:https?|wss?|blob:https?):\/\/[^\s/"')]+/g, '')
  .replace(/\?[^\s:"')]*=[^\s:"')]*/g, '')
  .replace(/\b\d{1,3}(?:\.\d{1,3}){3}\b/g, '·')
  .replace(/\b[\w-]{32,}\b/g, '·')
  .replace(/\s+/g, ' ').trim().slice(0, LONG);

/** "Chrome 143 / mac / webgl2" */
export function browser(agent, gl = 'webgl2') {
  const [, name, version] = agent.match(/(Edg|OPR|Firefox|Chrome)\/(\d+)/g)?.map((m) => m.match(/(\w+)\/(\d+)/)).sort((a, b) => (a[1] === 'Chrome') - (b[1] === 'Chrome'))[0]
    ?? agent.match(/(Version)\/(\d+).*Safari/) ?? [, 'other', '?'];
  const system = [['Android', 'android'], ['iPhone|iPad', 'ios'], ['Windows', 'win'], ['Mac OS X', 'mac'], ['CrOS', 'chromeos'], ['Linux', 'linux']].find(([is]) => new RegExp(is).test(agent))?.[1] ?? 'other';
  return `${{ Edg: 'Edge', OPR: 'Opera', Version: 'Safari' }[name] ?? name} ${version} / ${system} / ${gl}`;
}

/**
 * @param {object} o
 * @param {(text: string) => boolean} o.send   false = the link is not open
 */
export function createFaults({ send, now = () => performance.now(), later = (f, ms) => setTimeout(f, ms) }) {
  const kept = new Map();        // kind + text without its numbers -> { k, m, n, from }
  const seen = new Map();        // the same key -> how often it went out
  let open = false, sent = 0, last = -Infinity, due = Infinity;

  function plan() {
    if (!open || sent >= MOST) return;
    let at = Infinity;
    for (const e of kept.values()) if (e.k !== 'perf' || sent < MOST - SPARE) at = Math.min(at, e.from);
    at = Math.max(at, last + PAUSE, now());
    if (at >= due) return;       // a timer comes before it anyway
    due = at;
    later(() => { if (due === at) { due = Infinity; go(); } }, at - now());
  }

  function go() {
    if (!open || sent >= MOST || now() < last + PAUSE) { plan(); return; }
    let key, best;
    for (const [k, e] of kept) {
      if (e.from > now() || (e.k === 'perf' && sent >= MOST - SPARE)) continue;
      if (!best || ORDER.indexOf(e.k) < ORDER.indexOf(best.k)) [key, best] = [k, e];
    }
    if (best) {
      if (!send(JSON.stringify({ t: 'clog', k: best.k, m: best.m, n: best.n }))) { open = false; return; }      // `open` comes again with the next link
      sent++;
      last = now();
      kept.delete(key);
      const times = seen.get(key)?.times ?? 0;
      seen.set(key, { times: times + 1, from: now() + AGAIN * 2 ** times });
    }
    plan();
  }

  return {
    /** `k` = error, warn, perf, load. */
    note(k, text, n = 1) {
      const m = clean(text), key = k === 'perf' ? k : `${k} ${m.replace(/\d+/g, '#')}`, old = kept.get(key);
      if (!m || !ORDER.includes(k) || sent >= MOST) return;
      if (old) {
        if (k === 'perf') old.m = m; else old.n += n;      // of the speed only the newest counts
        return;
      }
      if (kept.size >= KEPT && k !== 'load') return;
      kept.set(key, { k, m, n, from: k === 'perf' ? 0 : seen.get(key)?.from ?? 0 });
      plan();
    },
    /** The server of this link takes the reports, or there is no such link. */
    open(yes) { open = yes; if (yes) { due = Infinity; plan(); } },
  };
}

const text = (e) => (e instanceof Error ? `${e.name}: ${e.message}${place(e.stack)}` : String(e?.message ?? e));
const place = (stack) => { const at = stack?.match(/([\w.-]+\.(?:js|html|wasm))[^\s)]*?:(\d+:\d+)/); return at ? ` (${at[1]}:${at[2]})` : ''; };

/** The errors of the scripts of this page. */
export function listen(target, note) {
  target.addEventListener('error', (e) => {
    if (e.error) note('error', `js: ${text(e.error)}`);
    else if (e.message) { if (e.filename) note('error', `js: ${e.message} (${e.filename.split('/').pop()}:${e.lineno})`); }      // without a file: another host
    else if (e.target?.src) note('error', `js: ${e.target.src.split('/').pop()} did not load`);
  }, true);
  target.addEventListener('unhandledrejection', (e) => { if (e.reason?.name !== 'AbortError') note('error', `js: ${text(e.reason)}`); });
}
