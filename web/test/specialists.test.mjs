import { test, expect, afterAll } from 'bun:test';
import { existsSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { checkPack } from '../../tools/specialists.mjs';

const dir = mkdtempSync(join(tmpdir(), 'k16-specialists-'));
afterAll(() => rmSync(dir, { recursive: true }));

// The fields that the preflight reads, without any real model files.
function model(id, reversed = false) {
  const joints = Array.from({ length: 53 }, (_, i) => i);
  const doc = {
    skins: [{ joints: reversed ? [...joints].reverse() : joints }],
    nodes: [...joints.map(i => ({ name: 'joint' + i })), ...['', '_1', '_2'].map((suffix, mesh) => ({ name: 'z_' + id + suffix, mesh, skin: 0 }))],
    meshes: [0, 1, 2].map(indices => ({ primitives: [{ material: 0, indices }] })),
    materials: [{}], images: [{}, {}, {}, {}],
    accessors: [{ count: 300 }, { count: 150 }, { count: 60 }],
    animations: [{ name: 'Bite' }],
  };
  const entry = Buffer.from(JSON.stringify(doc));
  const header = Buffer.alloc(20);
  header.write('glTF');
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(20 + entry.length, 8);
  header.writeUInt32LE(entry.length, 12);
  header.write('JSON', 16);
  const file = Buffer.concat([header, entry]);
  writeFileSync(join(dir, 'zombies_' + id + '.glb'), file);
  return createHash('sha256').update(file).digest('hex');
}

function fixture() {
  const sources = { avg: ['chainsawhead', 'incubus'], brute: ['pinhead'], fat: ['vomit', 'gas'],
    fem: ['succubus', 'witch'], thin: ['sprinter', 'jumper', 'frog', 'sharkhead'] };
  const timing = { Bite: { dur: 1.27, hit: 0.5, loop: false } };
  const clips = {}, looks = [], base = {};
  for (const [source, ids] of Object.entries(sources)) {
    base[source] = timing;
    model(source);
    for (const id of ids) {
      looks.push({ id, source, rig: id, kinds: [id], h: 1.7, r: 0.25, tris: [100, 50, 20], sha256: model(id) });
      clips[id] = structuredClone(timing);
    }
  }
  writeFileSync(join(dir, 'zombies_meta.json'), JSON.stringify({ clips: base }));
  return { revision: 1, clips, looks };
}

function check(meta) {
  writeFileSync(join(dir, 'specialists.json'), JSON.stringify(meta));
  return checkPack(dir, dir);
}

test('the preview needs a complete, undamaged pack of the right revision', () => {
  const meta = fixture();
  expect(check(meta).looks).toHaveLength(11);
  expect(() => check({ ...meta, revision: 2 })).toThrow(/revision/);
  expect(() => check({ ...meta, looks: meta.looks.slice(1) })).toThrow(/complete/);
  meta.looks[1].sha256 = 'f'.repeat(64);
  expect(() => check(meta)).toThrow(/Damaged/);
});

test('reject a correct hash with wrong joints, triangle counts or hit times', () => {
  const meta = fixture();
  const first = meta.looks[0];
  first.sha256 = model(first.id, true);
  expect(() => check(meta)).toThrow(/skeleton/);
  first.sha256 = model(first.id);
  first.tris[1] = 51;
  expect(() => check(meta)).toThrow(/meshes/);
  first.tris[1] = 50;
  meta.clips.gas.Bite.hit += 0.1;
  expect(() => check(meta)).toThrow(/timing/);
});

import { rigFiles, sources } from '../src/specialists.js';
import { buildRig, MOST_ROWS } from '../src/zombieRig.js';

test('ordinary rigs keep the default file names and clip selection', () => {
  expect(rigFiles('models/zombies_fat.glb')).toEqual({ binary: 'models/clips_fat.bin', keep: [] });
  expect(() => rigFiles('models/specialists/zombies_mistake.glb')).toThrow(/Unknown/);
  for (const [role, source] of Object.entries(sources)) {
    const rig = rigFiles('./models/specialists/zombies_' + role + '.glb');
    expect(rig.binary).toBe('./models/clips_' + source + '.bin');
  }
});

const models = new URL('../../models/', import.meta.url).pathname;
test.skipIf(!existsSync(models + 'clips_avg.bin'))('the packed GPU clips include spit and rally only for the roles that need them', async () => {
  for (const [id, action] of [['vomit', 'Spit'], ['gas', 'Spit'], ['incubus', 'Scream']]) {
    const { binary, keep } = rigFiles(models + 'specialists/zombies_' + id + '.glb');
    for (const selected of [[], keep]) {
      const out = await buildRig(await Bun.file(models + 'zombies_' + sources[id] + '.glb').arrayBuffer(),
        await Bun.file(binary).arrayBuffer(), selected);
      const n = new DataView(out).getUint32(0, true);
      const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, n)));
      expect(doc.rows).toBeLessThanOrEqual(MOST_ROWS);
      expect(Boolean(doc.clips[action])).toBe(selected.length > 0);
      expect(doc.clips.DigOut).toBeUndefined();
    }
  }
});
