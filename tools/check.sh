#!/usr/bin/env bash
# The checks of a pull request. Godot ends with 0 after a script error, so the log counts too.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/test_sectors.py
python3 tools/test_war_sim.py
(cd web && bun install --frozen-lockfile && bun test --timeout 60000 test/)
(cd tools/mcp && bun install --frozen-lockfile && bun test --timeout 60000 test/)
mkdir -p build
godot --headless --path game --import > build/import.log 2>&1 || { cat build/import.log; exit 1; }
godot --headless --path game --script res://tests/run.gd 2>&1 | tee build/test.log
if grep -E '^[[:space:]]*(SCRIPT ERROR:|ERROR:|Parse Error:)' build/import.log build/test.log; then exit 1; fi
grep -Eq '^Results: [1-9][0-9]* passed, 0 failed' build/test.log
