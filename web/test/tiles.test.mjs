// tools/tiles.mjs for the app: a file of the host that does not come is asked for again, with the rules of the page (again.js).
import { expect, test } from 'bun:test';
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createGet } from '../src/again.js';
import { download } from '../../tools/tiles.mjs';

const BYTES = Uint8Array.from({ length: 200000 }, (_, i) => i % 251);
/** A host on this computer that speaks HTTP by hand: `plan` = what each link in turn gets, the last one again and again. */
async function host(plan) {
  let n = 0;
  const server = createServer((socket) => {
    socket.on('error', () => {});
    socket.once('data', () => {
      const what = plan[Math.min(n++, plan.length - 1)];
      if (what === 'dead') socket.destroy();      // the link breaks before an answer: as without a network
      else if (typeof what === 'number') socket.end(`HTTP/1.1 ${what} No\r\nContent-Length: 2\r\nConnection: close\r\n\r\nno`);
      else {
        socket.write(`HTTP/1.1 200 OK\r\nContent-Length: ${BYTES.length}\r\nConnection: close\r\n\r\n`);
        if (what === 'cut') socket.write(BYTES.subarray(0, 70000), () => socket.destroy());
        else socket.end(BYTES);
      }
    });
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  return { url: `http://127.0.0.1:${server.address().port}/v1/t_1_2.glb`, asked: () => n, [Symbol.dispose]() { server.close(); } };
}
const patient = (naps = []) => createGet({ sleep: async (ms) => { naps.push(ms); }, random: () => 0.5 });
function place() {
  const dir = mkdtempSync(join(tmpdir(), 'kalkune-tiles-'));
  return { dir, to: join(dir, 'v1/t_1_2.glb'), [Symbol.dispose]() { rmSync(dir, { recursive: true, force: true }); } };
}

test('a tile comes after a link that broke, after 503 and after a download that was cut', async () => {
  using h = await host(['dead', 503, 'cut', 'whole']), p = place();
  const naps = [];
  await download(h.url, p.to, patient(naps));
  expect(new Uint8Array(readFileSync(p.to))).toEqual(BYTES);
  expect(h.asked()).toBe(4);
  expect(naps).toEqual([500, 1000, 2000]);
  expect(readdirSync(join(p.dir, 'v1'))).toEqual(['t_1_2.glb']);
});

test('a tile that the host does not have is asked for once, and a host that stays down leaves no file', async () => {
  using none = await host([404]), down = await host([503]), p = place();
  await expect(download(none.url, p.to, patient())).rejects.toThrow('t_1_2.glb: 404');
  expect(none.asked()).toBe(1);
  await expect(download(down.url, p.to, patient())).rejects.toThrow('t_1_2.glb: 503');
  expect(down.asked()).toBe(7);
  expect(existsSync(join(p.dir, 'v1'))).toBe(false);
});
