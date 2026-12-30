#!/usr/bin/env bun
// What the sound graph of the page (web/src/audio.js) does with one sound, as numbers: game/tests/data/sound.json. The player of the app
// (game/audio/godot_sound.gd) must set the same: game/tests/test_sound.gd compares them. web/test/audio.test.mjs fails when the file is old.
//   tools/sound_ways.mjs          writes the file again
// The graph is the real one of audio.js with nodes that only keep their numbers. The panner is computed as the standard says
// (inverse distance, equal power), so a near sound has no HRTF here.
import { join } from 'node:path';
import GRAPH from '../game/audio/graph.json';
import { createAudio, impulse } from '../web/src/audio.js';

const FILE = join(import.meta.dir, '../game/tests/data/sound.json');
const RATE = 44100;      // of the mixer in the tests of the game
const NOW = 10, SECONDS = 1.4, round = (v) => +v.toPrecision(7);

class Param {
  constructor(v = 0) { this.value = v; }
  setTargetAtTime(v) { this.goal = v; }
  setValueAtTime() {}
  linearRampToValueAtTime() {}
  get end() { return this.goal ?? this.value; }
}
class Part {
  constructor(_, o = {}) {
    this.outs = [];
    for (const k of ['gain', 'frequency', 'positionX', 'positionY', 'positionZ', 'playbackRate']) if (o[k] !== undefined) this[k] = new Param(o[k]);
    this.refDistance = o.refDistance;
  }
  connect(to) { this.outs.push(to); return to; }
}
class Gain extends Part {}
class Filter extends Part {}
class Panner extends Part {}
class Convolver extends Part {}
class Limiter extends Part {}
class Line extends Part { delayTime = new Param(); }
class Source extends Part { start(t) { this.at = t; } stop() {} }
const NODES = { GainNode: Gain, BiquadFilterNode: Filter, PannerNode: Panner, ConvolverNode: Convolver, DynamicsCompressorNode: Limiter, AudioBufferSourceNode: Source, DelayNode: Line };
const buffer = (n, size) => { const all = Array.from({ length: n }, () => new Float32Array(size)); return { getChannelData: (i) => all[i] }; };

/** The sides of a sound at `at` for the ears: the standard of Web Audio for one side in, the model `equalpower`. */
function sides(at, [ex, ey, ez, fx, fy, fz, ux, uy, uz], ref) {
  const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  const unit = (a) => { const l = Math.hypot(...a); return l ? a.map((v) => v / l) : a; };
  const to = [at[0] - ex, at[1] - ey, at[2] - ez], d = Math.hypot(...to), fall = ref / (ref + Math.max(d, ref) - ref);
  if (!d) return [fall * Math.SQRT1_2, fall * Math.SQRT1_2];
  const front = unit([fx, fy, fz]), right = unit(cross(front, [ux, uy, uz])), up = cross(right, front), way = unit(to);
  const level = unit(way.map((v, i) => v - dot(way, up) * up[i]));
  let turn = 180 * Math.acos(Math.max(-1, Math.min(1, dot(level, right)))) / Math.PI;
  if (dot(level, front) < 0) turn = 360 - turn;
  turn = turn <= 270 ? 90 - turn : 450 - turn;
  turn = turn < -90 ? -180 - turn : turn > 90 ? 180 - turn : turn;      // behind = in front
  const x = (turn + 90) / 180;
  return [fall * Math.cos(x * Math.PI / 2), fall * Math.sin(x * Math.PI / 2)];
}

/** All ways from `node` to the limiter: the product of the volumes, the cut-offs, the panner, through a convolver or not. */
function ways(node, way = { gain: 1, cuts: [], pan: null, echo: false, line: 0 }) {
  let next = way;
  if (node instanceof Limiter) return [way];
  if (node instanceof Gain) next = { ...way, gain: way.gain * node.gain.end };
  if (node instanceof Filter) next = { ...way, cuts: [...way.cuts, node.frequency.end] };
  if (node instanceof Panner) next = { ...way, pan: node };
  if (node instanceof Convolver) next = { ...way, echo: true };
  if (node instanceof Line) next = { ...way, line: node.delayTime.value };
  return node.outs.flatMap((to) => ways(to, next));
}

// name, the ears [place, front, up], in a house, the function and its arguments
const EARS = [2, 1.6, 3, 0, 0, -1, 0, 1, 0], at = (d) => [2 + d * 0.5, 1.6 + d * 0.1, 3 - d * Math.sqrt(0.74)];
const CASES = [
  ...[1, 10, 50, 200, 700].flatMap((d) => [false, true].map((wall) => [`rifle ${d} m${wall ? ' wall' : ''}`, EARS, false, 'play', ['rifle', true, ...at(d), 1, 0, false, 0, 0, 0, 1, wall]])),
  ...[1, 10, 50, 200, 700].map((d) => [`rifle ${d} m in a room`, EARS, true, 'play', ['rifle', true, ...at(d), 0.7, 0.2, false, 0, 0, 0, 1, true]]),
  ['step behind', EARS, false, 'play', ['step_concrete', true, 2, 0, 9, 1, 0, false, 0, 0, 0, 1, false]],
  ['own shot', EARS, false, 'play', ['ak', false, 0, 0, 0, 1, 0, false, 0, 0, 0, 1, false]],
  ['own shot in a room', EARS, true, 'play', ['ak', false, 0, 0, 0, 1, 0, false, 0, 0, 0, 1, false]],
  ['click of the HUD', EARS, false, 'play', ['ui_click', false, 0, 0, 0, 1, 0, false, 0, 0, 0, 1, false]],
  ['bubbles', EARS, false, 'play', ['bubbles', false, 0, 0, 0, 1, 0, false, 0, 0, 0, 1, false]],
  ['battle far away', EARS, false, 'far', ['shot_far', 702, 1.6, -747, 0.01, 1, 1]],
  ['battle behind a hill', EARS, false, 'far', ['shot_far', 2, 1.6, -900, 0.02, 0.9, 0.6]],
  ['TV behind a door', EARS, true, 'voice', ['flat_tv_loop', true, 5, 1.6, -2, true, 0.8, 520, 0, 1, false, false, 0, 0, 0]],
  ['wind', EARS, false, 'voice', ['wind_loop', false, 0, 0, 0, true, 0.5, 20000, 0, 1, true, false, 0, 0, 0]],
  ['wind in a house', EARS, true, 'voice', ['wind_loop', false, 0, 0, 0, true, 0.5, 20000, 0, 1, true, false, 0, 0, 0]],
  ['crow in a house', EARS, true, 'voice', ['bird_crow', true, -20, 9, -30, false, 1, 20000, 0, 1, true, false, 0, 0, 0]],
  ['engine', EARS, false, 'loop', ['car_idle', 30, 1, -40, false]],
  ['engine behind a wall', EARS, false, 'loop', ['car_idle', 30, 1, -40, true]],
];

export async function compute() {
  const mix = (await Bun.file(join(import.meta.dir, '../game/audio/mix.json')).json()).mix, was = {}, out = { rate: RATE, ways: [], echo: {} }, random = Math.random;
  Math.random = () => 0.5;      // each take has its middle speed
  for (const [name, type] of Object.entries(NODES)) { was[name] = globalThis[name]; globalThis[name] = type; }
  try {
    for (const [name, ears, inside, call, args] of CASES) {
      const made = [];
      class Heard extends Source { constructor(c, o) { super(c, o); made.push(this); } }
      globalThis.AudioBufferSourceNode = Heard;
      const listener = Object.fromEntries(['positionX', 'positionY', 'positionZ', 'forwardX', 'forwardY', 'forwardZ', 'upX', 'upY', 'upZ'].map((k) => [k, new Param()]));
      class Context { state = 'running'; sampleRate = 8000; currentTime = NOW; destination = new Part(); listener = listener; createBuffer = buffer; async decodeAudioData() { return { duration: SECONDS }; } }
      const audio = createAudio({ read: async () => new ArrayBuffer(1), Context });
      audio.open(JSON.stringify(mix));
      audio.ears(...ears);
      audio.indoors(inside);
      const title = args[0];
      await new Promise((ok) => audio.load(title, 1, ok));
      audio[call](...args);
      const source = made.at(-1), all = ways(source), dry = all.filter((w) => !w.echo), wet = all.filter((w) => w.echo && w.gain > 0);
      if (dry.length !== 1 || wet.length > 1) throw new Error(`${name}: ${dry.length} ways and ${wet.length} to the echo`);
      const [left, right] = dry[0].pan ? sides(['positionX', 'positionY', 'positionZ'].map((k) => dry[0].pan[k].value), ears, dry[0].pan.refDistance) : [1, 1];
      out.ways.push({ name, ears, inside, call, args, delay: round((source.at ?? NOW) - NOW + dry[0].line), rate: source.playbackRate ? round(source.playbackRate.end) : 1,
        left: round(dry[0].gain * left), right: round(dry[0].gain * right), cuts: dry[0].cuts.map(round), echo: round(wet[0]?.gain ?? 0) });
    }
  } finally { Object.assign(globalThis, was); Math.random = random; }
  // some samples of the impulse responses of the places
  for (const [place, shape] of Object.entries(GRAPH.places)) {
    const response = impulse({ sampleRate: RATE, createBuffer: buffer }, ...shape), at = Array.from({ length: 480 }, (_, i) => 40 + 37 * i);
    out.echo[place] = { at, left: at.map((i) => round(response.getChannelData(0)[i])), right: at.map((i) => round(response.getChannelData(1)[i])) };
  }
  return out;
}

export const text = async () => JSON.stringify(await compute(), null, 1).replace(/\[\n\s+([^\[\]{}]*?)\n\s+\]/g, (_, list) => `[${list.replace(/\n\s+/g, ' ')}]`) + '\n';
export const stored = () => Bun.file(FILE).text();
if (import.meta.main) { await Bun.write(FILE, await text()); console.log(FILE); }
