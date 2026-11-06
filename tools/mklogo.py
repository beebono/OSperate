import argparse
import io
import re
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET

from PIL import Image

NS = "http://www.w3.org/2000/svg"
ET.register_namespace("", NS)
MAGIC = b"DSL1"
HEADER = "<4sHHHHHHII"
SCREEN_W = 1024
SCREEN_H = 768


def q(tag):
    return "{%s}%s" % (NS, tag)


def floats(text):
    return [float(v) for v in re.split(r"[;\s,]+", text.strip()) if v]


def bezier(x1, y1, x2, y2, p):
    lo, hi = 0.0, 1.0
    for _ in range(60):
        s = (lo + hi) / 2
        x = 3 * (1 - s) ** 2 * s * x1 + 3 * (1 - s) * s ** 2 * x2 + s ** 3
        if x < p:
            lo = s
        else:
            hi = s
    s = (lo + hi) / 2
    return 3 * (1 - s) ** 2 * s * y1 + 3 * (1 - s) * s ** 2 * y2 + s ** 3


def progress(anim, t):
    dur = float(anim.get("dur").rstrip("s"))
    times = floats(anim.get("keyTimes"))
    f = min(max(t / dur, 0.0), 1.0)
    k = 0
    while k < len(times) - 2 and f >= times[k + 1]:
        k += 1
    span = times[k + 1] - times[k]
    p = 0.0 if span == 0 else min(max((f - times[k]) / span, 0.0), 1.0)
    mode = anim.get("calcMode", "linear")
    if mode == "discrete":
        return k + (1 if f >= times[k + 1] else 0), 0.0
    if mode == "spline":
        splines = [floats(s) for s in anim.get("keySplines").split(";")]
        p = bezier(*splines[k], p)
    return k, p


def interpolate(values, k, p):
    if k >= len(values) - 1:
        return values[-1]
    return values[k] + (values[k + 1] - values[k]) * p


def polyline(d):
    tokens = re.findall(r"[MmLlHhVvZz]|-?\d*\.?\d+", d)
    x = y = 0.0
    pts = []
    cmd = None
    i = 0
    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
            if cmd in "Zz" and pts:
                pts.append(pts[0])
            continue
        if cmd in "Mm":
            nx, ny = float(tokens[i]), float(tokens[i + 1])
            x, y = (x + nx, y + ny) if cmd == "m" else (nx, ny)
            i += 2
        elif cmd in "Ll":
            nx, ny = float(tokens[i]), float(tokens[i + 1])
            x, y = (x + nx, y + ny) if cmd == "l" else (nx, ny)
            i += 2
        elif cmd in "Hh":
            v = float(tokens[i])
            x = x + v if cmd == "h" else v
            i += 1
        else:
            v = float(tokens[i])
            y = y + v if cmd == "v" else v
            i += 1
        pts.append((x, y))
    return pts


def length(pts):
    return sum(((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5 for a, b in zip(pts, pts[1:]))


def point_at(pts, frac):
    lengths = [((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5 for a, b in zip(pts, pts[1:])]
    target = frac * sum(lengths)
    for (a, b), n in zip(zip(pts, pts[1:]), lengths):
        if target <= n and n > 0:
            r = target / n
            return a[0] + (b[0] - a[0]) * r, a[1] + (b[1] - a[1]) * r
        target -= n
    return pts[-1]


ANIMS = ("animate", "animateTransform", "animateMotion")
NUM = r"-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"


def fmt(v):
    return "%.10g" % v


def lerp_text(values, k, p):
    if k >= len(values) - 1:
        return values[-1]
    a, b = values[k], values[k + 1]
    pa, pb = re.split(NUM, a), re.split(NUM, b)
    na, nb = [float(v) for v in re.findall(NUM, a)], [float(v) for v in re.findall(NUM, b)]
    if pa != pb or len(na) != len(nb):
        return a if p < 1 else b
    out = [pa[0]]
    for i, (x, y) in enumerate(zip(na, nb)):
        out.append(fmt(x + (y - x) * p))
        out.append(pa[i + 1])
    return "".join(out)


def value_at(anim, t):
    k, p = progress(anim, t)
    if anim.tag == q("animateMotion"):
        frac = interpolate(floats(anim.get("keyPoints")), k, p)
        return point_at(polyline(anim.get("path")), frac)
    values = [v.strip() for v in anim.get("values").split(";")]
    if anim.get("calcMode") == "discrete":
        return values[min(k, len(values) - 1)]
    return lerp_text(values, k, p)


class Animation:
    def __init__(self, text):
        self.root = ET.fromstring(text)
        anims = [a for a in self.root.iter() if a.tag in [q(n) for n in ANIMS]]
        self.duration = max(float(a.get("dur").rstrip("s")) for a in anims)
        rect = next(r for r in self.root.iter(q("rect")) if r.get("fill"))
        self.bg = rgb(rect.get("fill"))
        self.fg = next(rgb(e.get(k)) for e in self.root.iter() for k in ("fill", "stroke")
                       if e is not rect and (e.get(k) or "").startswith("#"))

    def at(self, t):
        root = ET.fromstring(ET.tostring(self.root))
        for el in list(root.iter()):
            anims = [a for a in el if a.tag in [q(n) for n in ANIMS]]
            if not anims:
                continue
            motion = None
            for a in anims:
                el.remove(a)
                v = value_at(a, t)
                if a.tag == q("animateMotion"):
                    motion = v
                elif a.tag == q("animateTransform"):
                    tr = "%s(%s)" % (a.get("type"), v)
                    old = el.get("transform")
                    el.set("transform", old + " " + tr if old and a.get("additive") == "sum" else tr)
                else:
                    el.set(a.get("attributeName"), v)
            if motion:
                tr = "translate(%s %s)" % (fmt(motion[0]), fmt(motion[1]))
                old = el.get("transform")
                el.set("transform", tr + " " + old if old else tr)
        for path in root.iter(q("path")):
            if path.get("pathLength") is None:
                continue
            scale = length(polyline(path.get("d"))) / float(path.attrib.pop("pathLength"))
            for k in ("stroke-dasharray", "stroke-dashoffset"):
                if path.get(k) is not None:
                    path.set(k, " ".join(fmt(v * scale) for v in floats(path.get(k))))
        return root

    def still(self, t):
        return ET.tostring(self.at(t))


def knots(text):
    k = [tuple(float(v) for v in pair.split(":")) for pair in text.split(",")]
    if len(k) < 2 or k[0] != (0.0, 0.0):
        raise ValueError("timing must start at 0:0 and have two knots")
    for (s0, o0), (s1, o1) in zip(k, k[1:]):
        if s1 <= s0 or o1 <= o0:
            raise ValueError("timing knots must increase")
    return k


def source_time(k, out):
    if out >= k[-1][1]:
        return k[-1][0]
    for (s0, o0), (s1, o1) in zip(k, k[1:]):
        if out <= o1:
            return s0 + (s1 - s0) * (out - o0) / (o1 - o0)


def rgb(text):
    return int(text.lstrip("#"), 16)


def render(svg, width, bg, fg):
    png = subprocess.run(["rsvg-convert", "-w", str(width), "-f", "png"], input=svg, capture_output=True, check=True).stdout
    img = Image.open(io.BytesIO(png)).convert("RGB")
    lo = (bg >> 16) & 0xff
    hi = (fg >> 16) & 0xff
    out = bytes(max(0, min(255, round((r - lo) * 255 / (hi - lo)))) for r, _, _ in img.getdata())
    return img.size, out


def rle(data):
    out = bytearray()
    i = 0
    while i < len(data):
        v = data[i]
        n = 1
        while i + n < len(data) and data[i + n] == v and n < 255:
            n += 1
        out += bytes((n, v))
        i += n
    return bytes(out)


def unrle(data):
    out = bytearray()
    for i in range(0, len(data), 2):
        out += bytes((data[i + 1],)) * data[i]
    return bytes(out)


def read_header(b):
    magic, frames, fps, w, h, x, y, bg, fg = struct.unpack_from(HEADER, b)
    if magic != MAGIC:
        raise ValueError("not a dsOS boot logo")
    return {"frames": frames, "fps": fps, "w": w, "h": h, "x": x, "y": y, "bg": bg, "fg": fg}


def read_frames(b):
    h = read_header(b)
    off = struct.calcsize(HEADER)
    frames = []
    for _ in range(h["frames"]):
        (n,) = struct.unpack_from("<I", b, off)
        off += 4
        frames.append(unrle(b[off:off + n]))
        off += n
    return frames


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("svg")
    ap.add_argument("out")
    ap.add_argument("--duration", type=float, default=1.0)
    ap.add_argument("--timing", type=knots)
    ap.add_argument("--fps", type=int, default=60)
    ap.add_argument("--width", type=int, default=760)
    args = ap.parse_args()
    anim = Animation(open(args.svg).read())
    bg, fg = anim.bg, anim.fg
    if args.timing:
        end = args.timing[-1][1]
        n = round(end * args.fps) + 1
        times = [source_time(args.timing, end * i / (n - 1)) for i in range(n)]
    else:
        n = max(2, round(args.duration * args.fps))
        times = [anim.duration * i / (n - 1) for i in range(n)]
    body = bytearray()
    size = None
    for i in range(n):
        size, data = render(anim.still(times[i]), args.width, bg, fg)
        packed = rle(data)
        body += struct.pack("<I", len(packed)) + packed
    w, h = size
    header = struct.pack(HEADER, MAGIC, n, args.fps, w, h, (SCREEN_W - w) // 2, (SCREEN_H - h) // 2, bg, fg)
    open(args.out, "wb").write(header + body)
    print("%d frames, %dx%d, %d bytes" % (n, w, h, len(header) + len(body)))


if __name__ == "__main__":
    main()
