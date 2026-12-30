#!/usr/bin/env bash
# The files beside the engine in an app: Resources/kalkune and MacOS/bun in the directory $1.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$1/Resources/kalkune
mkdir -p "$root"/{build/tile,data/ui,models} "$1/MacOS"
cp -R build/{flat,body,rig,raw,site,noise,lamps,curtains,plants} "$root/build/"
cp build/tile/{parts,far,city,site} "$root/build/tile/"
tools/sound_lib.sh      # the echo of the sounds (game/audio/godot_sound.gd)
mkdir -p "$root/build/native"
cp build/native/libk16sound.* build/native/k16sound.gdextension "$root/build/native/"
cp data/ui/{guide,evening,wars}.webp "$root/data/ui/"
tools/credits.mjs models "$root/build/raw/ui/credits.json"
cp models/*.json build/models/{k16,kvartal,town_parts,detail_parts}.glb "$root/models/"
for script in web/src/destruction/native.js web/src/ways/native.js web/src/map/native.js tools/tiles.mjs; do
	bun build $script --target=bun --outfile="$root/$script"
done
cp "$(bun -e 'console.log(process.execPath)')" "$1/MacOS/bun"
