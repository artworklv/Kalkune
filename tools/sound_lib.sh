#!/usr/bin/env bash
# The library of the echo for a run without a page (native/k16sound.c): build/native/. It needs only a C compiler and the engine.
set -euo pipefail
cd "$(dirname "$0")/.."
out=build/native
mkdir -p $out
case "$(uname -s)" in
	Darwin) lib=libk16sound.dylib; how="-dynamiclib -arch arm64" ;;
	*) lib=libk16sound.so; how="-shared -fPIC" ;;
esac
if [ ! $out/$lib -ot native/k16sound.c ]; then exit 0; fi
(cd $out && godot --headless --dump-gdextension-interface > /dev/null)
test -s $out/gdextension_interface.h
${CC:-cc} -std=c11 -O3 -Wall -Wextra -Wno-cast-function-type -fvisibility=hidden $how -I$out native/k16sound.c -o $out/$lib -lm
cat > $out/k16sound.gdextension <<EOF
[configuration]
entry_symbol = "k16sound_init"
compatibility_minimum = "4.7"

[libraries]
linux.x86_64 = "libk16sound.so"
linux.arm64 = "libk16sound.so"
macos = "libk16sound.dylib"
EOF
