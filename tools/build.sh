#!/usr/bin/env bash
# The web build: build/web. Needs `tools/models.mjs pull`.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/web && mkdir -p build/web
(cd web && bun install --frozen-lockfile && bun run build)
godot --headless --path game --import
godot --headless --path game --export-release Web ../build/web/index.html
test -s build/web/index.pck
mkdir build/web/models
tar -C models --exclude=data.tar.gz -cf - . | tar -C build/web/models -xf -
