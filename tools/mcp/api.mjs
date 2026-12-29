// The admin API of a server (README of kalkune-16-server, "Admin API"). The token goes only into the header: `scrub` takes each known secret out of a
// text before it leaves this program.
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

export const LIVE = 'https://k16.70-34-221-126.sslip.io', PAGE = 'https://edgarmeinart.github.io/Kalkune/';
const TOKEN_FILE = join(homedir(), '.config/k16/admin.token'), TIMEOUT_MS = 20_000;

const secrets = new Set();
export const secret = (text) => { if (text?.length >= 8) secrets.add(text); return text; };
export const scrub = (text) => { for (const s of secrets) text = text.replaceAll(s, '[secret]'); return text; };

/** An error whose text tells an agent what to do next. */
export class Problem extends Error {}

const local = (host) => ['127.0.0.1', 'localhost', '[::1]'].includes(host);

const HINTS = {
  400: 'A field is wrong: compare the arguments with the description of the tool.',
  401: 'The token is wrong. Ask the owner for the present one (K16_ADMIN_TOKEN or ~/.config/k16/admin.token). Do not try again: ten wrong tries lock the address for a minute.',
  403: 'The server refuses this.',
  409: 'The server cannot do it now. Look at room_list: a room that nobody needs can go with room_close, or use where=local.',
  429: 'Wait a minute. If the text does not say that a search is busy, too many calls had a wrong token: check the token first.',
  503: 'The server is busy. Try again in some seconds, or use a local room (room_create where=local).',
};

export class Api {
  /** `token` = a text, or nothing: then the environment, then the file of the owner. */
  constructor(base = process.env.K16_URL || LIVE, token = null) {
    const url = new URL(base);
    if (url.protocol !== 'https:' && !local(url.hostname)) throw new Problem(`K16_URL must be https, or a server on this computer: ${url.origin}`);
    this.base = url.origin;
    this.local = local(url.hostname);
    this.given = secret(token);
  }

  get ws() { return `${this.base.replace(/^http/, 'ws')}/ws`; }

  token() {
    if (this.given) return this.given;
    const text = process.env.K16_ADMIN_TOKEN?.trim() || (existsSync(TOKEN_FILE) ? readFileSync(TOKEN_FILE, 'utf8').trim() : '');
    if (!text) throw new Problem('There is no admin token. Set K16_ADMIN_TOKEN, or write it to ~/.config/k16/admin.token (mode 600). Without it page_check, docs_search, data_get, map_find, deploys and local clean rooms still work.');
    return secret(text);
  }

  async fetch(method, path, { query = {}, body, signal = AbortSignal.timeout(TIMEOUT_MS), tries = 0 } = {}) {
    const url = new URL(`${this.base}/admin/${path}`);
    for (const [k, v] of Object.entries(query)) if (v !== undefined && v !== null && v !== '') url.searchParams.set(k, v);
    const headers = { Authorization: `Bearer ${this.token()}`, ...(body && { 'Content-Type': 'application/json' }) };
    let r;
    try {
      // a redirect would carry the token to another host
      r = await fetch(url, { method, headers, body: body && JSON.stringify(body), signal, redirect: 'error' });
    } catch (e) {
      throw new Problem(`${this.base} does not answer (${e.name === 'TimeoutError' ? 'no answer in time' : e.message}). page_check tells if the server is up.`);
    }
    if (r.ok) return r;
    const text = await r.text(), said = (() => { try { return JSON.parse(text).error; } catch { return ''; } })();
    // the server reads the log for one question at a time
    if (r.status === 429 && /busy/.test(said) && tries < 20) { await Bun.sleep(1000); return this.fetch(method, path, { query, body, tries: tries + 1 }); }
    // a server without the API, or without its token, has no path at all
    const hint = r.status === 404
      ? (said ? 'Check the name: room_list has the rooms, data_get name=sectors the sectors, logs_list the files.' : 'This server has no admin API, or it is off. deploys tells which release runs.')
      : HINTS[r.status] ?? 'This is a fault of the server: look at errors.';
    throw new Problem(`${method} /admin/${path}: ${r.status}${said ? `, ${said}` : ''}. ${hint}`);
  }

  async get(path, query) { return (await this.fetch('GET', path, { query })).json(); }
  async post(path, body) { return (await this.fetch('POST', path, { body })).json(); }
  async del(path) { const text = await (await this.fetch('DELETE', path)).text(); return text ? JSON.parse(text) : {}; }

  /** The lines of the event log as they come, for `seconds`, at most `limit`. */
  async tail(seconds, limit, keep, query) {
    const stop = new AbortController(), timer = setTimeout(() => stop.abort(), seconds * 1000), lines = [];
    let seen = 0;
    try {
      const r = await this.fetch('GET', 'logs/tail', { signal: stop.signal, query });
      let rest = '';
      const decoder = new TextDecoder();
      for await (const part of r.body) {
        const rows = (rest + decoder.decode(part, { stream: true })).split('\n');
        rest = rows.pop();
        for (const row of rows) {
          if (!row.startsWith('data:')) continue;
          const line = row.slice(5).trim();
          seen++;
          if (keep(line)) lines.push(line);
          if (lines.length >= limit) return { lines, seen, full: true };
        }
      }
    } catch (e) {
      if (!stop.signal.aborted) throw e;
    } finally {
      clearTimeout(timer);
      stop.abort();
    }
    return { lines, seen, full: false };
  }
}
