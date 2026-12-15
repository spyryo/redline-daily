"""Renders the REDLINE DAILY app icon: the low-poly skull model, flat-shaded
in warm amber tones on black, then writes every platform size.

Run from the project root:  python tool/generate_app_icon.py
Needs Pillow and NumPy (dev machine only; not an app dependency).

Outputs
  assets/app_icon/icon_1024.png          master, square, black background
  assets/app_icon/icon_foreground.png    Android adaptive foreground (transparent)
  assets/app_icon/icon_background.png    Android adaptive background (black)
  assets/app_icon/icon.ico               Windows (16..256)
  windows/runner/resources/app_icon.ico  Windows runner icon
  android/app/src/main/res/mipmap-*/ic_launcher.png
  android/app/src/main/res/mipmap-*/ic_launcher_foreground.png
  android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml
"""

import math
import os

import numpy as np
from PIL import Image, ImageDraw  # noqa: F401

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 2  # supersampling factor

# Warm flat-shading ramp, dark to light (spec: 3 to 5 warm tones).
RAMP = [(0x5A, 0x2A, 0x00), (0xB0, 0x4E, 0x00), (0xFF, 0x6A, 0x00),
        (0xFF, 0xB0, 0x00), (0xFF, 0xD5, 0x4A)]
BLACK = (0, 0, 0)
AMBER = (0xFF, 0xB0, 0x00)


def load_obj(path):
    vs, fs = [], []
    with open(path) as f:
        for line in f:
            p = line.split()
            if not p:
                continue
            if p[0] == 'v':
                vs.append([float(x) for x in p[1:4]])
            elif p[0] == 'f':
                idx = [int(x.split('/')[0]) - 1 for x in p[1:]]
                for i in range(1, len(idx) - 1):
                    fs.append((idx[0], idx[i], idx[i + 1]))
    return np.array(vs), fs


def rot(yaw, pitch):
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    return rx @ ry


def render_skull(size, fill_frac, transparent):
    """Flat-shaded skull centred in a size x size image."""
    S = size * SS
    v, faces = load_obj(os.path.join(ROOT, 'assets/models/skull.obj'))
    v = v - (v.max(0) + v.min(0)) / 2
    v = v @ rot(math.radians(-12), math.radians(4)).T
    span = (v[:, :2].max(0) - v[:, :2].min(0)).max()
    scale = S * fill_frac / span
    pts = np.stack([S / 2 + v[:, 0] * scale, S / 2 - v[:, 1] * scale], 1)

    light = np.array([-0.45, 0.6, 0.66])
    light /= np.linalg.norm(light)
    # Per-pixel depth buffer: the viewer is on +z, nearest = largest z.
    zbuf = np.full((S, S), -np.inf)
    rgba = np.zeros((S, S, 4), np.uint8)
    if not transparent:
        rgba[..., 3] = 255
    for a, b, c in faces:
        n = np.cross(v[b] - v[a], v[c] - v[a])
        ln = np.linalg.norm(n)
        if ln == 0:
            continue
        n /= ln
        if n[2] < 0:  # winding is not consistent in the model: face the viewer
            n = -n
        lum = max(0.0, float(n @ light))
        col = RAMP[min(len(RAMP) - 1, int(lum * len(RAMP)))]
        p0, p1, p2 = pts[a], pts[b], pts[c]
        x0 = int(max(0, np.floor(min(p0[0], p1[0], p2[0]))))
        x1 = int(min(S - 1, np.ceil(max(p0[0], p1[0], p2[0]))))
        y0 = int(max(0, np.floor(min(p0[1], p1[1], p2[1]))))
        y1 = int(min(S - 1, np.ceil(max(p0[1], p1[1], p2[1]))))
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
        if abs(den) < 1e-9:
            continue
        w0 = ((p1[1] - p2[1]) * (xs - p2[0]) + (p2[0] - p1[0]) * (ys - p2[1])) / den
        w1 = ((p2[1] - p0[1]) * (xs - p2[0]) + (p0[0] - p2[0]) * (ys - p2[1])) / den
        w2 = 1 - w0 - w1
        eps = -1e-3
        inside = (w0 >= eps) & (w1 >= eps) & (w2 >= eps)
        z = w0 * v[a][2] + w1 * v[b][2] + w2 * v[c][2]
        sub = zbuf[y0:y1 + 1, x0:x1 + 1]
        win = inside & (z > sub)
        sub[win] = z[win]
        rgba[y0:y1 + 1, x0:x1 + 1][win] = col + (255,)
    img = Image.fromarray(rgba, 'RGBA')
    return img.resize((size, size), Image.LANCZOS)


def framed_master(size):
    """Black tile, amber chamfered frame, skull inside."""
    S = size * SS
    img = Image.new('RGBA', (S, S), BLACK + (255,))
    d = ImageDraw.Draw(img)
    m, cut, w = S * 0.07, S * 0.12, max(SS, int(S * 0.028))
    frame = [(m + cut, m), (S - m, m), (S - m, S - m - cut),
             (S - m - cut, S - m), (m, S - m), (m, m + cut)]
    d.polygon(frame, outline=AMBER + (255,), width=w)
    img = img.resize((size, size), Image.LANCZOS)
    skull = render_skull(size, 0.66, transparent=True)
    img.alpha_composite(skull)
    return img


def main():
    out = os.path.join(ROOT, 'assets/app_icon')
    os.makedirs(out, exist_ok=True)

    master = framed_master(1024)
    master.convert('RGB').save(os.path.join(out, 'icon_1024.png'))
    # Adaptive foreground: content inside the 66% safe zone of 108 dp.
    fg = render_skull(1024, 0.48, transparent=True)
    fg.save(os.path.join(out, 'icon_foreground.png'))
    Image.new('RGB', (1024, 1024), BLACK).save(os.path.join(out, 'icon_background.png'))

    ico_sizes = [(s, s) for s in (16, 24, 32, 48, 64, 128, 256)]
    master.save(os.path.join(out, 'icon.ico'), sizes=ico_sizes)
    master.save(os.path.join(ROOT, 'windows/runner/resources/app_icon.ico'), sizes=ico_sizes)

    res = os.path.join(ROOT, 'android/app/src/main/res')
    for name, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        dirp = os.path.join(res, f'mipmap-{name}')
        os.makedirs(dirp, exist_ok=True)
        master.resize((px, px), Image.LANCZOS).convert('RGB').save(
            os.path.join(dirp, 'ic_launcher.png'))
        fpx = px * 108 // 48
        fg.resize((fpx, fpx), Image.LANCZOS).save(
            os.path.join(dirp, 'ic_launcher_foreground.png'))
    any_dpi = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(any_dpi, exist_ok=True)
    with open(os.path.join(any_dpi, 'ic_launcher.xml'), 'w') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background"/>\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                '</adaptive-icon>\n')
    values = os.path.join(res, 'values/ic_launcher_background.xml')
    with open(values, 'w') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                '    <color name="ic_launcher_background">#000000</color>\n</resources>\n')
    print('icons written')


if __name__ == '__main__':
    main()
