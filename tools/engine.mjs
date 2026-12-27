#!/usr/bin/env bun
// Changes the exported index.js of the engine: names of WebGL objects are used again (web/src/glNames.js).
//   engine.mjs <index.js>      ends with 1 when the text of the engine is not the known one (a new version of Godot)
import { readFileSync, writeFileSync } from 'node:fs';
import { newName } from '../web/src/glNames.js';

const FILE = process.argv[2], OLD = 'getNewId:table=>{var ret=GL.counter++;for(var i=table.length;i<ret;i++){table[i]=null}return ret}';
const text = readFileSync(FILE, 'utf8');
if (text.split(OLD).length !== 2) {
  console.error(`engine.mjs: GL.getNewId in ${FILE} is not the one of Godot 4.7.2: look at it again`);
  process.exit(1);
}
writeFileSync(FILE, text.replace(OLD, () => `getNewId:table=>(${newName.toString()})(GL,table)`));
