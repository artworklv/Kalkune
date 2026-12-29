// The first page is silent until the player touches it, and the game takes the sound over.
import { beforeAll, expect, test } from 'bun:test';
import { createMenuSound } from '../src/menuSound.js';

const started = [];
class Node { constructor(ctx, how = {}) { Object.assign(this, how); this.gain = { setTargetAtTime: (v) => { this.level = v; }, cancelScheduledValues() {} }; } connect(to) { return to; } start() { started.push(this.buffer); } }
beforeAll(() => { for (const n of ['GainNode', 'AudioBufferSourceNode', 'StereoPannerNode']) globalThis[n] = Node; });

function open() {
  const heard = {}, read = [], timers = [], contexts = [];
  class Context { constructor() { contexts.push(this); this.currentTime = 0; } async decodeAudioData(b) { return b; } close() { this.closed = true; } }
  const page = { addEventListener: (what, f) => { heard[what] = f; } };
  started.length = 0;
  const sound = createMenuSound({ page, Context, random: () => 0.5, later: (f, s) => { timers.push([f, s]); return timers.length; }, stop() {}, read: async (f) => { read.push(f); return f; } });
  return { sound, heard, read, timers, contexts, rest: () => Bun.sleep(5) };
}

test('nothing is read before the first click, then the wind and the shots come', async () => {
  const { sound, heard, read, timers, contexts, rest } = open();
  sound.set(0.8);
  await rest();
  expect([read.length, contexts.length]).toEqual([0, 0]);
  heard.pointerdown();
  heard.keydown();
  await rest();
  expect(contexts.length).toBe(1);
  expect(started).toEqual(['wind_loop.ogg']);
  timers[0][0]();
  expect(started.length).toBe(2);
  expect(started[1]).toStartWith('shot_far_');
});

test('a player with the volume 0 loads nothing', async () => {
  const { sound, heard, read, rest } = open();
  sound.set(0);
  heard.pointerdown();
  await rest();
  expect(read).toEqual([]);
});

test('the game ends it, also while the wind still loads, and it can come back', async () => {
  const { sound, heard, timers, contexts, rest } = open();
  sound.set(1);
  heard.pointerdown();
  sound.set(0);
  await rest();
  expect([sound.on(), started]).toEqual([false, []]);
  timers.at(-1)[0]();
  expect(contexts[0].closed).toBe(true);
  sound.set(1);
  await rest();
  expect([sound.on(), started]).toEqual([true, ['wind_loop.ogg']]);
});
