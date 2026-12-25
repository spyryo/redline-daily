"""Draws the REDLINE DAILY app icon, a flat rising graph on azure, and writes
every platform size.

Run from the project root:  python tool/generate_app_icon.py
Needs Pillow (dev machine only; not an app dependency).
"""

import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 8  # supersampling

AZURE = (0x14, 0x67, 0xBE)
WHITE = (0xFF, 0xFF, 0xFF)
SKY = (0x8F, 0xDB, 0xFF)
GREEN = (0xB4, 0xFF, 0x94)

# On a 100-unit grid: the graph fills 18..82.
BARS = [(18, 60, SKY), (35, 50, SKY), (52, 38, SKY), (69, 26, GREEN)]
BAR_W, BASE = 13, 82
LINE = [(24.5, 47), (41.5, 36), (58.5, 25), (75.5, 12)]


def graph(size, scale=1.0, line=True):
    """The mark alone, centred, transparent. Small sizes drop the line."""
    S = size * SS
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    top = 8 if line else 26
    # Centre the ink, not the grid.
    ox, oy = 50 - (18 + 82) / 2, 50 - (top + BASE) / 2
    grow = scale if line else scale * 1.2

    def at(x, y):
        return (S / 2 + (x + ox - 50) * grow * S / 100,
                S / 2 + (y + oy - 50) * grow * S / 100)

    r = (3 if line else 2) * grow * S / 100
    for x, y, c in BARS:
        d.rounded_rectangle([at(x, y), at(x + BAR_W, BASE)], r, fill=c + (255,))
    if line:
        w = 4.4 * grow * S / 100
        pts = [at(*p) for p in LINE]
        d.line(pts, fill=WHITE + (255,), width=round(w))
        for i, (x, y) in enumerate(pts):
            k = w * (0.95 if i in (0, len(pts) - 1) else 0.5)
            d.ellipse([x - k, y - k, x + k, y + k], fill=WHITE + (255,))
    return img.resize((size, size), Image.LANCZOS)


def tile(size, rounded=True):
    """The finished icon: azure square with the graph."""
    S = size * SS
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(img).rounded_rectangle(
        [0, 0, S - 1, S - 1], S * 0.22 if rounded else 0, fill=AZURE + (255,))
    img = img.resize((size, size), Image.LANCZOS)
    img.alpha_composite(graph(size, 0.92, line=size >= 40))
    return img


def main():
    out = os.path.join(ROOT, 'assets/app_icon')
    tile(1024, rounded=False).convert('RGB').save(os.path.join(out, 'icon_1024.png'))
    # Adaptive icons are cropped to a circle or squircle: stay in the middle.
    graph(1024, 0.56).save(os.path.join(out, 'icon_foreground.png'))
    Image.new('RGB', (1024, 1024), AZURE).save(os.path.join(out, 'icon_background.png'))

    sizes = (16, 20, 24, 32, 40, 48, 64, 128, 256)
    tiles = [tile(s) for s in sizes]
    for path in (os.path.join(out, 'icon.ico'),
                 os.path.join(ROOT, 'windows/runner/resources/app_icon.ico')):
        # Each size is drawn on its own instead of being scaled down.
        tiles[-1].save(path, sizes=[(s, s) for s in sizes], append_images=tiles[:-1])

    web = os.path.join(ROOT, 'web')
    tile(64).save(os.path.join(web, 'favicon.png'))
    for s in (192, 512):
        tile(s, rounded=False).convert('RGB').save(os.path.join(web, f'icons/Icon-{s}.png'))

    res = os.path.join(ROOT, 'android/app/src/main/res')
    for name, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        dirp = os.path.join(res, f'mipmap-{name}')
        tile(px).save(os.path.join(dirp, 'ic_launcher.png'))
        graph(px * 108 // 48, 0.56).save(os.path.join(dirp, 'ic_launcher_foreground.png'))
    with open(os.path.join(res, 'values/ic_launcher_background.xml'), 'w', newline='\n') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                '    <color name="ic_launcher_background">#%02X%02X%02X</color>\n'
                '</resources>\n' % AZURE)
    print('icons written')


if __name__ == '__main__':
    main()
