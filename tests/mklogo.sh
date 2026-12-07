#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
[ -f tools/mklogo.py ] || fail "tools/mklogo.py not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
LOGO=buildroot/board/rgds-plus/logo
python3 - "$LOGO/slot-ds.svg" "$LOGO/slot-cart.svg" <<'PY' || fail "keyframe values"
import sys
sys.path.insert(0, "tools")
import mklogo
NS = "{http://www.w3.org/2000/svg}"

def near(x, y, what):
    if abs(x - y) > 1e-3:
        raise SystemExit(f"{what}: {x} != {y}")

def nums(text):
    return [float(v) for v in mklogo.re.findall(mklogo.NUM, text)]

a = mklogo.Animation(open(sys.argv[1]).read())
d = a.duration
near(d, 4.2, "ds duration")
def circle(t):
    return nums(next(a.at(t).iter(NS + "circle")).get("transform"))
near(circle(0)[2], 1, "scale at 0")
near(circle(0.6145 * d)[2], 0.523, "scale at 0.6145")
x, y, s = circle(d)
near(x, -115, "motion x at end")
near(y, -750, "motion y at end")
near(s, 0.349, "scale at end")
def strokes(t):
    return [p for p in a.at(t).iter(NS + "path") if p.get("stroke-dasharray")]
near(float(strokes(0.5663 * d)[0].get("stroke-dashoffset")), 0, "stroke 0 drawn")
near(float(strokes(0.6627 * d)[1].get("stroke-dashoffset")), 2894, "stroke 1 not started")
assert strokes(0.5 * d)[1].get("visibility") == "hidden", "stroke 1 hidden early"
assert strokes(0.7 * d)[1].get("visibility") == "visible", "stroke 1 visible late"
still = a.still(0.5 * d).decode()
assert "pathLength" not in still, "still frame relies on pathLength"
assert "animate" not in still, "still frame keeps animations"
assert strokes(0)[0].get("stroke-dasharray") == "2894 2894", "dash length is not the real path length"

c = mklogo.Animation(open(sys.argv[2]).read())
d = c.duration
near(d, 4.1, "cart duration")
def cart(t):
    return next(g for g in c.at(t).iter(NS + "g") if g.get("visibility") is not None)
assert cart(0).get("visibility") == "hidden", "cart visible at start"
near(nums(cart(0).get("transform"))[1], 706, "cart starts below")
assert cart(0.7 * d).get("visibility") == "visible", "cart hidden late"
near(nums(cart(0.7195 * d).get("transform"))[1], -70, "cart overshoot")
near(nums(cart(d).get("transform"))[1], 0, "cart rests at 0")
src = next(p for p in c.root.iter(NS + "path") if p.find(NS + "animate") is not None and p.find(NS + "animate").get("attributeName") == "d")
vals = [nums(v) for v in src.find(NS + "animate").get("values").split(";")]
def morph(t):
    return nums(next(cart(t).iter(NS + "path")).get("d"))
for got, want, what in ((morph(0), vals[0], "start"), (morph(d), vals[-1], "end"), (morph(0.9634 * d), vals[2], "key 2")):
    assert len(got) == len(want), f"morph {what} point count"
    near(max(abs(g - w) for g, w in zip(got, want)), 0, f"morph {what}")
mid = morph(0.91 * d)
assert any(abs(m - v) > 1 for m, v in zip(mid, vals[1])), "morph does not move between keys"
assert c.fg == 0xf4f5f9 and c.bg == 0x1b1b21, "cart colors"
PY
for s in slot-ds slot-cart; do
python3 tools/mklogo.py "$LOGO/$s.svg" "$T/$s.dsl" --duration 1.0 --fps 60 --width 760 >/dev/null || fail "mklogo $s exited nonzero"
python3 - "$T/$s.dsl" <<'PY' || fail "frame file $s"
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
done
python3 - <<'PY' || fail "timing"
import sys
sys.path.insert(0, "tools")
import mklogo
k = mklogo.knots("0:0,2:1,4:3")
for out, src in ((0, 0), (0.5, 1), (1, 2), (2, 3), (3, 4), (9, 4)):
    got = mklogo.source_time(k, out)
    if abs(got - src) > 1e-9:
        raise SystemExit(f"out {out}: source {got} != {src}")
for bad in ("0:0", "1:0,2:1", "0:0,2:1,1:2", "0:0,2:1,3:1"):
    try:
        mklogo.knots(bad)
    except ValueError:
        continue
    raise SystemExit(f"bad timing accepted: {bad}")
PY
python3 tools/mklogo.py "$LOGO/slot-cart.svg" "$T/warp.dsl" --timing 0:0,4.1:2.3 --fps 60 --width 760 >/dev/null || fail "mklogo --timing exited nonzero"
python3 - "$T/warp.dsl" "$T/slot-cart.dsl" <<'PY' || fail "timed frame file"
import sys
sys.path.insert(0, "tools")
import mklogo
w = open(sys.argv[1], "rb").read()
h = mklogo.read_header(w)
assert h["frames"] == 139, h
f = mklogo.read_frames(w)
g = mklogo.read_frames(open(sys.argv[2], "rb").read())
assert f[0] == g[0] and f[-1] == g[-1], "timed logo does not start and end on the same frames"
PY
! grep -q 'mklogo' buildroot/board/rgds-plus/post-build.sh || fail "the image plays a boot logo (OSperate shows DSperate as soon as it is ready)"
grep -q 'rm -f "$T/usr/share/dsos/bootlogo.dsl"' buildroot/board/rgds-plus/post-build.sh || fail "a boot logo from an earlier build stays in the target"
echo "PASS mklogo"
