#!/usr/bin/env bun
// unpack.mjs [--flat] <in.glb> <out.glb>: what the worker of the page does, for headless Godot and the editor.
import { flattenGlb } from '../web/src/flattenGlb.js';
import { unpackGlb } from '../web/src/unpackGlb.js';
const args = process.argv.slice(2), flat = args[0] === '--flat' && args.shift();
await Bun.write(args[1], await (flat ? flattenGlb : unpackGlb)(await Bun.file(args[0]).arrayBuffer()));
