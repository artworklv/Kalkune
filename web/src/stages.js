// Where the time of a visit goes: the part of the page in the line `load` that the server writes (game/net/report.gd has the other part).
// engine = s until the engine runs; net = MB that the page asked for (packed when the host tells it, with the tiles
// of the town, also what the cache of the browser gave) and s in which something was on its way; kept = MB from an earlier visit; unpack = s for
// the site; programs = how many, and between which seconds the driver made them; hidden = s in which nobody saw the tab: then a browser gives no frames.

/** `seen` = [{ bytes, from, to, kept }] in ms; -> [MB, s, MB kept] */
export function traffic(seen) {
  let bytes = 0, own = 0, busy = 0, end = 0;
  for (const f of seen.toSorted((a, b) => a.from - b.from)) {
    if (f.kept) { own += f.bytes; continue; }
    bytes += f.bytes;
    busy += Math.max(0, f.to - Math.max(f.from, end));
    end = Math.max(end, f.to);
  }
  return [bytes / 1e6, busy / 1000, own / 1e6];
}

export function createStages({ page = document, now = () => performance.now() } = {}) {
  const at = {}, files = [];
  let hidden = 0, since = page.hidden ? 0 : null;
  page.addEventListener('visibilitychange', () => {
    if (page.hidden) since ??= now();
    else if (since !== null) { hidden += now() - since; since = null; }
  });
  const s = (ms) => (ms / 1000).toFixed(1);
  return {
    /** The first time counts. */
    mark(name) { at[name] ??= now(); },
    seen(file) { files.push(file); },
    /** `programs` = { n, from, to } of shaders.js. */
    text(programs) {
      const [mb, busy, own] = traffic(files), away = hidden + (since === null ? 0 : now() - since);
      return `engine=${s(at.engine ?? 0)} net=${mb.toFixed(0)}MB/${busy.toFixed(1)} kept=${own.toFixed(0)}MB unpack=${s(Math.max(0, (at.site ?? 0) - (at.here ?? 0)))}`
        + `${programs ? ` programs=${programs.n}@${s(programs.from)}-${s(programs.to)}` : ''} hidden=${s(away)}`;
    },
  };
}
