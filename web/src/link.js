// The link to the game server, away from the thread of the game (game/net/link.gd). The browser gives a frame of a WebSocket
// to its own thread only. When the graphics card compiles, the thread of the game stands still for seconds: it reads
// nothing, answers nothing and asks for nothing, and the server closes a link that is silent for 30 s, that takes a frame for
// more than 5 s, or that opens and does not join in 10 s. A worker goes on.
//
// The worker keeps what comes until the page took the batch before (`take`). Only the poses get old: of a page that stood
// still for a minute the last seconds are enough, because each second the server sends all poses.
const PING = 2000;               // ms
const OLD = 3000;                // ms: an older pose, shot or ricochet that waits is dropped
const SILENT = 180000;           // ms: a page that does not take a batch for so long is gone
const MOST = 32 << 20;           // bytes that wait
const POSES = new Set([2, 3, 5, 7, 8]);      // snapshot, shot, ricochet, cars, zombies (`land` breaks glass: it stays)

/**
 * @param {object} o
 * @param {(url: string) => WebSocket} o.connect
 * @param {(message: object, transfer?: Transferable[]) => void} o.tell   to the page: { batch, state, ping, serial, why }
 * @param {() => number} o.now   ms
 */
export function createLink({ connect, tell, now }) {
  let ws = null, serial = 0, waiting = [], bytes = 0, free = true, pinged = 0, ping = -1, given = 0, told = 3, why = '';
  const state = () => (ws ? ws.readyState : 3);

  function flush() {
    if (!free) return;
    const from = now() - OLD, list = waiting.filter((f) => !(f.pose && f.at < from));
    const batch = new Uint8Array(list.reduce((n, f) => n + 5 + f.data.length, 0)), view = new DataView(batch.buffer);
    let at = 0;
    for (const { data, text } of list) {
      view.setUint32(at, data.length, true);
      batch[at + 4] = text ? 1 : 0;
      batch.set(data, at + 5);
      at += 5 + data.length;
    }
    waiting = [];
    bytes = 0;
    free = false;
    given = now();
    told = state();
    tell({ batch: batch.buffer, state: state(), ping, serial, why }, [batch.buffer]);
  }

  function drop() {
    const old = ws;
    ws = null;
    waiting = [];
    bytes = 0;
    ping = -1;
    old?.close();
  }

  const answers = {
    open({ url, serial: n }) {
      drop();
      serial = n;
      why = '';
      let socket;
      try { socket = connect(url); } catch { flush(); return; }
      ws = socket;
      socket.binaryType = 'arraybuffer';
      socket.onopen = () => {
        if (ws !== socket) return;
        pinged = 0;
        flush();
      };
      socket.onclose = (e) => {
        if (ws !== socket) return;
        why = e ? `${e.code} ${e.reason}`.trim() : '';
        flush();
      };
      socket.onmessage = ({ data }) => {
        if (ws !== socket) return;
        const text = typeof data === 'string';
        if (text && data.startsWith('{"t":"pong"')) {
          const trip = now() - JSON.parse(data).c;
          ping = ping < 0 ? trip : ping + (trip - ping) * 0.3;
          return;
        }
        const frame = text ? new TextEncoder().encode(data) : new Uint8Array(data);
        waiting.push({ data: frame, text, at: now(), pose: !text && POSES.has(frame[0]) });
        bytes += frame.length;
        if (bytes > MOST) {
          const from = now() - OLD;
          waiting = waiting.filter((f) => !(f.pose && f.at < from));
          bytes = waiting.reduce((n, f) => n + f.data.length, 0);
          if (bytes > MOST) socket.close();
        }
        flush();
      };
    },
    text({ text }) { if (state() === 1) ws.send(text); },
    data({ data }) { if (state() === 1) ws.send(data); },
    /** The page took the last batch. */
    more() {
      free = true;
      if (waiting.length || state() !== told) flush();
    },
    close: drop,
  };

  return {
    take: (message) => answers[message.do](message),
    /** Each second. */
    tick() {
      if (state() !== 1) return;
      if (!free && now() - given > SILENT) { ws.close(); return; }
      if (now() - pinged >= PING) {
        pinged = now();
        ws.send(`{"t":"ping","c":${pinged}}`);
      }
    },
  };
}

/** The side of the page, for link.gd: `take()` gives the frames since the last call as [length u32][1 = text][bytes] … or null. */
export function pageLink(worker) {
  let serial = 0, state = 3, ping = -1, why = '', batches = [];
  const send = (message, transfer) => worker.postMessage(message, transfer);
  worker.onmessage = ({ data }) => {
    if (data.serial !== serial) {
      send({ do: 'more' });      // of a link before this one
      return;
    }
    ({ state, ping, why } = data);
    batches.push(data.batch);
  };
  return {
    open(url) {
      serial++;
      state = 0;
      ping = -1;
      for (const _ of batches.splice(0)) send({ do: 'more' });
      send({ do: 'open', url, serial });
    },
    text(text) { send({ do: 'text', text }); },
    /** `data` in base64: the engine gives no bytes to JavaScript. */
    data(data) {
      const bytes = Uint8Array.from(atob(data), (c) => c.charCodeAt(0));
      send({ do: 'data', data: bytes.buffer }, [bytes.buffer]);
    },
    close() {
      serial++;
      state = 3;
      for (const _ of batches.splice(0)) send({ do: 'more' });
      send({ do: 'close' });
    },
    take() {
      if (!batches.length) return null;
      const batch = batches.shift();
      send({ do: 'more' });
      return batch;
    },
    state: () => (batches.length ? 1 : state),      // the frames before the end come first
    ping: () => ping,
    /** The code of the end of the link with the words of the server, '' = it did not end or nobody knows. */
    why: () => why,
  };
}
