#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
H=buildroot/package/dsos-tools/src/logo.h
[ -f "$H" ] || fail "$H not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 tools/mklogo.py buildroot/board/rgds-plus/logo/slot-ds.svg "$T/logo.dsl" --duration 0.2 --fps 60 >/dev/null
gcc -O2 -Wall -Werror -I buildroot/package/dsos-tools/src -o "$T/t" tests/logo_test.c || fail "logo_test does not build"
got=$("$T/t" "$T/logo.dsl" 0 11)
want=$(python3 - "$T/logo.dsl" <<'PY'
import sys
sys.path.insert(0, "tools")
import mklogo
b = open(sys.argv[1], "rb").read()
h = mklogo.read_header(b)
f = mklogo.read_frames(b)
print(0, sum(f[0]))
print(11, sum(f[11]))
print("frames %d fps %d w %d h %d x %d y %d bg %06x fg %06x" % (h["frames"], h["fps"], h["w"], h["h"], h["x"], h["y"], h["bg"], h["fg"]))
PY
)
[ "$got" = "$want" ] || fail "C decode differs from Python: got [$got] want [$want]"
printf 'XXXX' > "$T/bad.dsl"
"$T/t" "$T/bad.dsl" 0 >/dev/null 2>&1 && fail "bad magic accepted"
echo "PASS logo-blit"
