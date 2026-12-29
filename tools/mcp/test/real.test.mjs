// The bot on the real binary: K16_TEST_BIN=<k16-server with the admin API> bun test. Without the variable nothing runs.
import { expect, test } from 'bun:test';
import { createHash } from 'node:crypto';
import { Api } from '../api.mjs';
import { ACTIONS, Bot } from '../bot.mjs';
import { Rooms } from '../rooms.mjs';

test.if(!!process.env.K16_TEST_BIN)('the server sees what the bot does, and only in the room', async () => {
  const saved = process.env.K16_SERVER_BIN;
  process.env.K16_SERVER_BIN = process.env.K16_TEST_BIN;
  const rooms = new Rooms(new Api('http://127.0.0.1:9', createHash('sha256').update('none').digest('hex')));
  try {
    const { room: key } = await rooms.create({ world: 'clean', minutes: 3 }), { api, id, join } = rooms.list.get(key);
    const b = await new Bot({ url: api.ws, room: join, id, name: 'real', origin: 'http://127.0.0.1:5173' }).join(), go = (what, a) => ACTIONS[what](b, a, () => false), me = async () => (await api.get('players', { room: id })).players[0];
    const act = (what, f) => api.post(`test/rooms/${id}/do`, { do: what, ...f });
    await go('walk', { to: [40, -1, -30], pace: 'run' });
    await Bun.sleep(200);
    expect((await me()).at[0]).toBeCloseTo(40, 0);
    await act('spawn', { x: 40, z: -45, n: 3 });
    await b.until(() => b.zombies.size >= 3, 3, 'the zombies');
    expect((await go('shoot', { seconds: 15, skill: 'perfect' })).kills).toBeGreaterThanOrEqual(3);
    expect((await me()).kills).toBeGreaterThanOrEqual(3);
    await go('sit', { seat: 0 });
    await go('drive', { to: [60, -1, -60] });
    await Bun.sleep(200);
    const car = (await api.get('vehicles', { room: id })).vehicles[b.seat.c];
    expect(Math.hypot(car.at[0] - 60, car.at[2] + 60)).toBeLessThan(4);
    expect((await api.get('status')).players).toBe(0);
    const lost = new Bot({ url: api.ws, room: 'r0000', name: 'lost', origin: 'http://127.0.0.1:5173' });
    await expect(lost.join()).rejects.toThrow('closed or unknown');
    b.leave();
  } finally {
    await rooms.end();
    if (saved === undefined) delete process.env.K16_SERVER_BIN; else process.env.K16_SERVER_BIN = saved;
  }
}, 60_000);
