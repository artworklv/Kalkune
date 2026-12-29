#!/usr/bin/env bun
// tools/build.sh, then tools/specialists.mjs <unpacked review pack>.
// The output is a sibling of the normal build. Pages only deploys build/web.
import { cpSync, copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { sources as roles } from '../web/src/specialists.js';

const root = fileURLToPath(new URL('../', import.meta.url));

function glb(dir, id, hash) {
  const name = 'zombies_' + id + '.glb', data = readFileSync(join(dir, name));
  if (data.length < 20 || data.toString('ascii', 0, 4) !== 'glTF' || data.readUInt32LE(4) !== 2 ||
      data.readUInt32LE(8) !== data.length || data.toString('ascii', 16, 20) !== 'JSON' ||
      (hash !== undefined && createHash('sha256').update(data).digest('hex') !== hash))
    throw Error('Damaged file: ' + name);
  return JSON.parse(data.toString('utf8', 20, 20 + data.readUInt32LE(12)));
}

// Each role uses its family's existing binary clips at doors, walls and vehicles.
// The indexes in those clips are only valid for this exact joint order.
function skeleton(doc) {
  const joints = doc.skins?.[0]?.joints;
  if (joints?.length !== 53 || new Set(joints).size !== 53) throw Error('Expected 53 different joints');
  return joints.map(i => {
    const n = doc.nodes[i];
    return [n.name, (n.children ?? []).map(j => joints.indexOf(j)).filter(j => j >= 0).sort((a, b) => a - b)];
  });
}

export function checkPack(pack, base = join(root, 'build/web/models')) {
  const meta = JSON.parse(readFileSync(join(pack, 'specialists.json'), 'utf8'));
  const original = JSON.parse(readFileSync(join(base, 'zombies_meta.json'), 'utf8'));
  const expected = Object.keys(roles);
  if (meta.revision !== 1 || meta.looks?.length !== expected.length ||
      !isDeepStrictEqual(Object.keys(meta.clips ?? {}).sort(), expected.sort()))
    throw Error('Expected the complete revision 1 specialist pack');
  const skeletons = {};
  for (const [id, source] of Object.entries(roles)) {
    const look = meta.looks.find(l => l.id === id);
    if (!look || look.rig !== id || look.source !== source || !isDeepStrictEqual(look.kinds, [id]) ||
        !(look.h > 0 && look.r > 0) || !/^[0-9a-f]{64}$/.test(look.sha256))
      throw Error('Wrong specialist or source skeleton: ' + id);
    const model = glb(pack, id, look.sha256);
    skeletons[source] ??= skeleton(glb(base, source));
    if (!isDeepStrictEqual(skeleton(model), skeletons[source])) throw Error('Incompatible skeleton: ' + id);
    if (model.materials?.length !== 1 || model.images?.length !== 4 || model.meshes?.length !== 3 ||
        !['', '_1', '_2'].every((suffix, level) => {
          const node = model.nodes.find(n => n.name === 'z_' + id + suffix && n.skin === 0);
          const parts = model.meshes[node?.mesh]?.primitives;
          return parts?.length === 1 && parts[0].material === 0 && look.tris[level] > 0 &&
            model.accessors[parts[0].indices].count === 3 * look.tris[level];
        })) throw Error('Wrong meshes or material: ' + id);
    if (!original.clips[source] || !isDeepStrictEqual(meta.clips[id], original.clips[source]) ||
        !isDeepStrictEqual(model.animations.map(c => c.name).sort(), Object.keys(meta.clips[id]).sort()))
      throw Error('Incompatible clip names or timing: ' + id);
  }
  return meta;
}

if (import.meta.main) {
  if (process.argv.length !== 3) throw Error('Use tools/specialists.mjs <directory containing specialists.json>');
  const pack = resolve(process.argv[2]), web = join(root, 'build/web'), out = join(root, 'build/specialists');
  if (pack === out || pack.startsWith(out + '/')) throw Error('Keep the source pack outside build/specialists');
  const meta = checkPack(pack);
  const html = readFileSync(join(web, 'index.html'), 'utf8');
  if (!html.includes('<head>') || html.includes('k16-specialists')) throw Error('Expected an ordinary web build');
  rmSync(out, { recursive: true, force: true });
  cpSync(web, out, { recursive: true });
  const dir = join(out, 'models/specialists');
  mkdirSync(dir);
  writeFileSync(join(dir, 'specialists.json'), JSON.stringify(meta));
  for (const id of Object.keys(roles)) {
    const body = 'zombies_' + id + '.glb';
    copyFileSync(join(pack, body), join(dir, body));
  }
  writeFileSync(join(out, 'index.html'), html.replace('<head>', '<head>\n\t\t<meta name="k16-specialists" content="1">'));
  execFileSync('bun', [join(root, 'tools/hashes.mjs'), out], { stdio: 'inherit' });
  console.log('Local siege ready in build/specialists. Use a loopback server and ?specialists=1.');
}
