"""Draws the background of the Azure theme from nothing: no photo goes into it.

    python tool/draw_sea.py sea.webp
    python tool/draw_sea.py assets/backgrounds/sea.webp tall

Needs numpy and Pillow. The same seed always gives the same picture.
"""

import math
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TALL = sys.argv[2:] == ["tall"]
W, H = (1440, 2880) if TALL else (2560, 1440)
HORIZON = 2210 if TALL else 905
rng = np.random.default_rng(1998)


def mix(a, b, t):
    return a + (b - a) * t


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


TABLE = rng.random((512, 512)).astype(np.float32)


def noise(x, y):
    """Smooth noise from 0 to 1 at any points, repeating after 512."""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    fx, fy = fx**3 * (fx * (fx * 6 - 15) + 10), fy**3 * (fy * (fy * 6 - 15) + 10)
    at = lambda i, j: TABLE[(yi + j) & 511, (xi + i) & 511]
    return mix(mix(at(0, 0), at(1, 0), fx), mix(at(0, 1), at(1, 1), fx), fy)


def fbm(x, y, octaves, gain=0.5):
    total, size, amount = 0, 0, 1.0
    for i in range(octaves):
        total = total + amount * noise(x + 37.3 * i, y + 91.7 * i)
        size += amount
        amount *= gain
        # Turned a little each time, so that no grid shows.
        x, y = 1.62 * x + 1.18 * y, 1.62 * y - 1.18 * x
    return total / size


yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
rgb = lambda *c: np.array(c, np.float32)

# --- Sky
up = np.clip((HORIZON - yy) / HORIZON, 0, 1)[..., None]
sky = mix(rgb(92, 158, 214), rgb(38, 104, 178), smooth(0, 0.35, up))
sky = mix(sky, rgb(14, 58, 124), smooth(0.3, 1, up))


def heaps(x, y):
    """How thick the clouds are: heaps, each standing on a flat foot, small ones around them."""
    # x, foot, half width, height
    where = [
        (300, 690, 290, 210), (640, 770, 260, 120), (1240, 720, 250, 130), (1560, 640, 330, 250),
        (1900, 740, 300, 170), (2330, 660, 330, 280), (880, 380, 190, 90), (2060, 300, 210, 90),
    ]
    if TALL:
        where = [
            (250, 1900, 300, 190), (720, 2010, 280, 130), (1160, 1880, 330, 300), (1390, 1520, 230, 150),
            (420, 1180, 300, 170), (1050, 900, 330, 160), (240, 560, 210, 90), (900, 300, 260, 100),
        ]
    warp = fbm(x / 95, y / 95, 6) - 0.5
    wide = fbm(x / 260 + 9, y / 260, 4) - 0.5
    x, y = x + 190 * wide, y + 110 * warp
    body = np.full(x.shape, -1.0, np.float32)
    for cx, foot, half, tall in where:
        dx, dy = (x - cx) / half, (foot - y) / tall
        dome = 1 - dx * dx - np.where(dy > 0, dy * dy, (dy * 3.4) ** 2)
        body = np.maximum(body, dome)
    return body + 1.5 * warp + 0.9 * wide


thick = heaps(xx, yy)
# Light from the upper left: what has cloud on that side is in the shade.
towards = heaps(xx - 26, yy - 34)
cover = smooth(-0.02, 0.55, thick)
shade = np.clip(0.5 + (thick - towards) * 0.95, 0, 1)
lit = mix(rgb(140, 172, 212), rgb(250, 251, 255), smooth(0.05, 0.85, shade)[..., None])
sky = mix(sky, lit, (cover * 0.95)[..., None])

# High thin streaks.
veil = fbm(xx / 520 + yy / 900, yy / 62 + xx / 800, 6, 0.55)
veil = smooth(0.52, 0.8, veil) * smooth(0, 0.4, up[..., 0]) * 0.4
sky = mix(sky, rgb(206, 226, 246), (veil * (1 - cover))[..., None])
# Air in front of what is far away.
sky = mix(sky, rgb(120, 176, 222), 0.5 * (1 - smooth(0, 0.16, up)))

# --- Sea, seen in perspective: near the horizon a pixel is many metres
down = np.maximum(yy - HORIZON, 0.6)
far = 1 / down
wx, wz = (xx - W * 0.5) * far * 5.2, far * 2600
fine = np.clip(down / 70, 0, 1)
swell = fbm(wx * 1.1, wz * 1.0, 4)
bend = fbm(wx * 1.6 + 5, wz * 1.6, 3) - 0.5


def net(x, z):
    """The bright net that waves throw on a shallow bottom."""
    lines = 1 - np.abs(2 * fbm(x + 1.6 * bend, z + 1.6 * bend, 3, 0.45) - 1)
    return lines


web = net(wx * 2.1, wz * 2.1) ** 11 + 0.55 * net(wx * 4.3 + 40, wz * 4.3) ** 13
depth = np.clip(down / (H - HORIZON), 0, 1)[..., None]
sea = mix(rgb(9, 58, 122), rgb(16, 130, 196), smooth(0, 0.07, depth))
sea = mix(sea, rgb(28, 176, 222), smooth(0.05, 0.38, depth))
sea = mix(sea, rgb(12, 146, 206), smooth(0.45, 1, depth))
sea = sea * (0.72 + 0.56 * swell)[..., None]
ripple = fbm(wx * 3.2, wz * 6.5, 4)
sea = sea * (1 + 0.42 * (ripple - 0.5) * fine)[..., None]
sea = mix(sea, rgb(196, 250, 255), np.clip(web * 0.7 * fine, 0, 0.7)[..., None])
# Glints far out.
sparks = smooth(0.7, 0.86, noise(xx / 7, yy / 1.6)) * smooth(2, 25, down) * (1 - smooth(40, 170, down))
sea = mix(sea, rgb(190, 234, 250), (0.35 * sparks)[..., None])

picture = np.where((yy >= HORIZON)[..., None], sea, sky)
image = Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8))

# --- What stands on the water, drawn at three times the size
K = 3
layer = Image.new("RGBA", (W * K, 420 * K))
TOP = HORIZON - 330
pen = ImageDraw.Draw(layer)
at = lambda x, y: (x * K, (y - TOP) * K)


def island(cx, half, tall):
    edge = [(cx - half + 2 * half * t, HORIZON + 7 - tall * math.sin(math.pi * t) ** 0.8 * (0.8 + 0.2 * math.sin(7 * t))) for t in np.linspace(0, 1, 80)]
    foot = [(cx + half * math.cos(a), HORIZON + 7 + 6 * math.sin(a)) for a in np.linspace(0, math.pi, 60)]
    pen.polygon([at(*p) for p in edge + foot], fill=(238, 222, 178, 255))
    low = [(x, y + tall * 0.55) for x, y in edge[6:-6]]
    pen.polygon([at(*p) for p in low + foot], fill=(214, 190, 142, 255))


def frond(hx, hy, angle, reach, size, tone):
    """One leaf: a rib that leaves the crown at `angle`, arches over and hangs at its tip, with a comb of thin blades."""
    spine, heading, x, y = [], angle, hx, hy
    # Away from the trunk's line, gravity turns it down on its own side.
    side = 1 if math.cos(angle) >= 0 else -1
    steps = 34
    for i in range(steps):
        t = i / steps
        spine.append((x, y))
        heading -= side * (0.012 + 0.085 * t**1.3) * (0.45 + 0.75 * abs(math.cos(angle)))
        x += math.cos(heading) * reach / steps
        y -= math.sin(heading) * reach / steps
    for i in range(3, steps):
        t = i / steps
        (ax, ay), (bx, by) = spine[i - 1], spine[i]
        along = math.atan2(by - ay, bx - ax)
        blade = reach * 0.30 * (math.sin(math.pi * (0.12 + 0.84 * t)) ** 0.75)
        for turn in (-1, 1):
            # Swept towards the tip, and a little down.
            a = along + turn * (0.95 - 0.45 * t) + rng.normal(0, 0.07)
            long = blade * rng.uniform(0.8, 1.1)
            tip = (bx + math.cos(a) * long, by + math.sin(a) * long + long * 0.22)
            middle = (bx + math.cos(a) * long * 0.5, by + math.sin(a) * long * 0.5 + long * 0.04)
            light = 14 if turn * side < 0 else -8
            colour = tuple(int(min(255, max(0, c + light + rng.uniform(-7, 7)))) for c in tone)
            pen.line([at(bx, by), at(*middle)], fill=(*colour, 255), width=max(2, int(1.15 * K * size)))
            pen.line([at(*middle), at(*tip)], fill=(*colour, 255), width=max(1, int(0.6 * K * size)))
    rib = tuple(min(255, c + 34) for c in tone)
    pen.line([at(*p) for p in spine], fill=(*rib, 255), width=max(2, int(0.95 * K * size)), joint="curve")


def palm(x, foot, tall, lean, size):
    curve = [(x + lean * t**1.7, foot - tall * t) for t in np.linspace(0, 1, 40)]
    for i, (px, py) in enumerate(curve[:-1]):
        thick = (4.4 - 2.3 * i / 40 + (1.6 if i < 3 else 0)) * size
        tone = 78 + (i % 3) * 10
        pen.line([at(px, py), at(*curve[i + 1])], fill=(tone + 34, tone + 10, tone - 20, 255), width=int(thick * K))
    hx, hy = curve[-1]
    # Old leaves hang behind, then the sides, then the young ones that stand up in the middle.
    deg = math.radians
    leaves = [(-34, 0.72, (92, 84, 40)), (214, 0.74, (88, 80, 38)), (-14, 0.92, (58, 82, 36)), (196, 0.95, (56, 80, 36)),
              (6, 1.08, (52, 92, 38)), (174, 1.05, (50, 90, 38)), (24, 1.12, (62, 104, 42)), (157, 1.1, (58, 100, 40)),
              (44, 1.05, (72, 116, 46)), (136, 1.08, (70, 112, 44)), (66, 0.92, (86, 128, 52)), (112, 0.95, (82, 126, 50)), (90, 0.74, (98, 138, 58))]
    for angle, reach, tone in leaves:
        frond(hx, hy, deg(angle + rng.normal(0, 5)), 58 * size * reach * rng.uniform(0.92, 1.08), size, tone)
    r = 3.4 * size
    pen.ellipse([*at(hx - r, hy - r), *at(hx + r, hy + r)], fill=(74, 96, 40, 255))
    for dx, dy in [(-3, 3), (3, 4), (0, 6)]:
        r = 2.4 * size
        pen.ellipse([*at(hx + dx * size - r, hy + dy * size - r), *at(hx + dx * size + r, hy + dy * size + r)], fill=(104, 72, 36, 255))


def boat(x, foot, tall):
    s = tall / 100
    pen.polygon([at(x - 30 * s, foot - 9 * s), at(x + 34 * s, foot - 10 * s), at(x + 24 * s, foot + 1), at(x - 24 * s, foot + 1)], fill=(236, 242, 250, 255))
    pen.line([at(x - 28 * s, foot - 5 * s), at(x + 29 * s, foot - 5 * s)], fill=(30, 92, 168, 255), width=int(2.4 * s * K))
    pen.line([at(x + 2 * s, foot - 9 * s), at(x + 2 * s, foot - 100 * s)], fill=(196, 208, 224, 255), width=max(1, int(1.4 * s * K)))
    pen.polygon([at(x, foot - 98 * s), at(x, foot - 14 * s), at(x - 32 * s, foot - 14 * s)], fill=(250, 252, 255, 255))
    pen.polygon([at(x + 4 * s, foot - 88 * s), at(x + 4 * s, foot - 14 * s), at(x + 33 * s, foot - 14 * s)], fill=(206, 222, 242, 255))


# Where the island is, and the boat
IX, BX = (460, 1130) if TALL else (1010, 2065)
island(IX, 235, 17)
palm(IX - 105, HORIZON - 4, 104, -34, 1.05)
palm(IX - 50, HORIZON - 6, 138, 22, 1.2)
palm(IX + 82, HORIZON - 5, 92, 40, 0.95)
boat(BX, HORIZON + 5, 84)

layer = layer.resize((W, 420), Image.LANCZOS)
# Their light on the water: turned over, pressed flat and blurred along the waves.
mirror = layer.crop((0, 0, W, 330)).transpose(Image.FLIP_TOP_BOTTOM).resize((W, 150)).filter(ImageFilter.GaussianBlur(3.2))
faint = mirror.getchannel("A").point(lambda a: int(a * 0.26))
image.paste(mirror.convert("RGB"), (0, HORIZON + 10), faint)
image.paste(layer.convert("RGB"), (0, TOP), layer.getchannel("A"))

image.save(sys.argv[1], quality=78, method=6)
