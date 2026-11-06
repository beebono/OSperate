#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
[ -f tools/mklogo.py ] || fail "tools/mklogo.py not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
SVG=buildroot/board/rgds-plus/logo/slot-ds.svg
python3 - "$SVG" <<'PY' || fail "keyframe values"
import sys
sys.path.insert(0, "tools")
import mklogo
a = mklogo.Animation(open(sys.argv[1]).read())
d = a.duration
def near(x, y, what):
    if abs(x - y) > 1e-3:
        raise SystemExit(f"{what}: {x} != {y}")
near(d, 4.2, "duration")
near(a.dot_scale(0), 1, "scale at 0")
near(a.dot_scale(0.6145 * d), 0.523, "scale at 0.6145")
near(a.dot_scale(d), 0.349, "scale at end")
x, y = a.dot_offset(0)
near(x, 0, "motion x at 0")
near(y, 0, "motion y at 0")
x, y = a.dot_offset(d)
near(x, -115, "motion x at end")
near(y, -750, "motion y at end")
near(a.stroke_offset(0, 0.5663 * d), 0, "stroke 0 drawn")
near(a.stroke_offset(1, 0.6627 * d), 1, "stroke 1 not started")
assert not a.stroke_visible(1, 0.5 * d), "stroke 1 hidden early"
assert a.stroke_visible(1, 0.7 * d), "stroke 1 visible late"
still = a.still(0.5 * d).decode()
assert "pathLength" not in still, "still frame relies on pathLength"
assert 'stroke-dasharray="2894.0000 2894.0000"' in still, "dash length is not the real path length"
PY
python3 tools/mklogo.py "$SVG" "$T/logo.dsl" --duration 1.0 --fps 60 --width 760 >/dev/null || fail "mklogo exited nonzero"
python3 - "$T/logo.dsl" <<'PY' || fail "frame file"
import sys, struct
sys.path.insert(0, "tools")
import mklogo
b = open(sys.argv[1], "rb").read()
h = mklogo.read_header(b)
assert h["frames"] == 60, h
assert h["fps"] == 60, h
assert (h["w"], h["h"]) == (760, 331), h
assert (h["x"], h["y"]) == (132, 218), h
assert h["bg"] == 0x1b1b21 and h["fg"] == 0xf4f5f9, h
frames = mklogo.read_frames(b)
assert len(frames) == 60
for f in frames:
    assert len(f) == 760 * 331
assert frames[0] != frames[-1], "first and last frame are the same"
assert max(frames[-1]) == 255 and min(frames[-1]) == 0, "last frame lacks both colors"
PY
echo "PASS mklogo"
