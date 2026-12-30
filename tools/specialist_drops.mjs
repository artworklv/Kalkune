#!/usr/bin/env bun
// Optional offline check after installing the preview. Exercise every
// detached mesh in Godot using exactly the worker output sent to the game.
import { mkdtempSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { checkBakes } from './specialists.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const dir = mkdtempSync(join(tmpdir(), 'siege-'));
const base = join(root, 'build/specialists/models');
try {
  await checkBakes(join(base, 'specialists'), base, (id, data) => Bun.write(join(dir, id + '.pack'), data));
  const game = Bun.spawnSync(['godot', '--headless', '--path', join(root, 'game'), '--script',
    join(root, 'tools/specialist_drops.gd'), '--', dir], {
    env: { ...process.env, XDG_DATA_HOME: dir }, timeout: 120000,
  });
  const result = game.stdout.toString() + game.stderr.toString();
  console.log(result.trim());
  if (!game.success || /ERROR:/.test(result) || !result.includes('PASS 5280 drops'))
    throw Error('Problem with a moving fragment or its ground contact');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
