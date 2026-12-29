#!/usr/bin/env bun
// The MCP server of the game for agents, on stdin and stdout (docs/mcp.md):
//   bun tools/mcp/server.mjs
// K16_URL = the server (without it the live one), K16_ADMIN_TOKEN or ~/.config/k16/admin.token = the token of the admin API.
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { scrub } from './api.mjs';
import { make } from './tools.mjs';

// stdout belongs to the protocol
console.log = console.info = console.debug = console.error;
const { server, end } = make();
let over = false;
const quit = async (code = 0) => {
  if (over) return;
  over = true;
  await Promise.race([end(), Bun.sleep(4000)]);
  process.exit(code);
};
process.stdin.on('end', () => quit());
process.stdin.on('close', () => quit());
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, () => quit());
process.on('unhandledRejection', (e) => console.error('k16:', scrub(String(e?.message ?? e))));
await server.connect(new StdioServerTransport());
