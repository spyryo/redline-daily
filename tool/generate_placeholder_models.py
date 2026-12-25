"""Generates the placeholder low-poly models in assets/models/ (spec 17.4).

Procedural, standard library only:
    python tool/generate_placeholder_models.py

Every mesh is centred on the origin, scaled to fit a 1 x 1 x 1 box, Y up,
counter-clockwise faces seen from outside, and kept under its triangle
budget. Replace any file with a real model of the same name (see
assets/models/README.md).
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'models')


class Mesh:
    def __init__(self):
        self.v = []
        self.f = []

    def vert(self, x, y, z):
        self.v.append((x, y, z))
        return len(self.v)  # OBJ is 1-based

    def tri(self, a, b, c):
        self.f.append((a, b, c))

    def quad(self, a, b, c, d):
        self.f.append((a, b, c))
        self.f.append((a, c, d))

    def add(self, other, dx=0.0, dy=0.0, dz=0.0, sx=1.0, sy=1.0, sz=1.0):
        base = len(self.v)
        for x, y, z in other.v:
            self.v.append((x * sx + dx, y * sy + dy, z * sz + dz))
        for a, b, c in other.f:
            self.f.append((a + base, b + base, c + base))
        return self

    def rotate_y(self, ang):
        c, s = math.cos(ang), math.sin(ang)
        self.v = [(x * c + z * s, y, -x * s + z * c) for x, y, z in self.v]
        return self

    def rotate_x(self, ang):
        c, s = math.cos(ang), math.sin(ang)
        self.v = [(x, y * c - z * s, y * s + z * c) for x, y, z in self.v]
        return self

    def rotate_z(self, ang):
        c, s = math.cos(ang), math.sin(ang)
        self.v = [(x * c - y * s, x * s + y * c, z) for x, y, z in self.v]
        return self

    def fix_winding(self):
        """Orient every face to point away from the mesh centre."""
        cx = sum(p[0] for p in self.v) / len(self.v)
        cy = sum(p[1] for p in self.v) / len(self.v)
        cz = sum(p[2] for p in self.v) / len(self.v)
        out = []
        for a, b, c in self.f:
            pa, pb, pc = self.v[a - 1], self.v[b - 1], self.v[c - 1]
            u = [pb[i] - pa[i] for i in range(3)]
            w = [pc[i] - pa[i] for i in range(3)]
            n = (u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0])
            m = [(pa[i] + pb[i] + pc[i]) / 3 for i in range(3)]
            d = (m[0] - cx) * n[0] + (m[1] - cy) * n[1] + (m[2] - cz) * n[2]
            out.append((a, b, c) if d >= 0 else (a, c, b))
        self.f = out
        return self

    def normalise(self):
        xs, ys, zs = zip(*self.v)
        mn = (min(xs), min(ys), min(zs))
        mx = (max(xs), max(ys), max(zs))
        c = [(mn[i] + mx[i]) / 2 for i in range(3)]
        s = max(mx[i] - mn[i] for i in range(3))
        self.v = [((x - c[0]) / s, (y - c[1]) / s, (z - c[2]) / s) for x, y, z in self.v]
        return self

    def write(self, name, budget, comment):
        assert len(self.f) <= budget, (name, len(self.f), budget)
        with open(os.path.join(OUT, name), 'w', newline='\n') as fh:
            fh.write(f'# REDLINE DAILY placeholder: {comment}\n')
            fh.write(f'# {len(self.v)} vertices, {len(self.f)} triangles (budget {budget})\n')
            fh.write('o ' + name[:-4] + '\n')
            for x, y, z in self.v:
                fh.write(f'v {x:.5f} {y:.5f} {z:.5f}\n')
            for a, b, c in self.f:
                fh.write(f'f {a} {b} {c}\n')
        print(f'{name}: {len(self.f)} tris')


# ------------------------------------------------------------ primitives

def lathe(profile, segments, twist=0.0):
    """Revolves (radius, y) points around Y. Closed with caps when r=0."""
    m = Mesh()
    rings = []
    for k, (r, y) in enumerate(profile):
        ring = []
        for i in range(segments):
            a = 2 * math.pi * i / segments + twist * k
            ring.append(m.vert(r * math.cos(a), y, r * math.sin(a)) if r > 0 else None)
        if r <= 0:
            ring = [m.vert(0, y, 0)] * segments
        rings.append(ring)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(segments):
            j = (i + 1) % segments
            if a[i] == a[j]:
                m.tri(a[i], b[j], b[i])
            elif b[i] == b[j]:
                m.tri(a[i], a[j], b[i])
            else:
                m.quad(a[i], a[j], b[j], b[i])
    return m.fix_winding()


def box(w, h, d):
    m = Mesh()
    p = [m.vert(x * w / 2, y * h / 2, z * d / 2)
         for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    # indices: (x,y,z) -> p[(x>0)*4 + (y>0)*2 + (z>0)]
    q = lambda x, y, z: p[x * 4 + y * 2 + z]
    for a, b, c, d in [
        (q(0, 0, 0), q(0, 0, 1), q(0, 1, 1), q(0, 1, 0)),
        (q(1, 0, 0), q(1, 1, 0), q(1, 1, 1), q(1, 0, 1)),
        (q(0, 0, 0), q(1, 0, 0), q(1, 0, 1), q(0, 0, 1)),
        (q(0, 1, 0), q(0, 1, 1), q(1, 1, 1), q(1, 1, 0)),
        (q(0, 0, 0), q(0, 1, 0), q(1, 1, 0), q(1, 0, 0)),
        (q(0, 0, 1), q(1, 0, 1), q(1, 1, 1), q(0, 1, 1)),
    ]:
        m.quad(a, b, c, d)
    return m.fix_winding()


def octahedron(rx=0.5, ry=0.7, rz=0.5):
    m = Mesh()
    top, bot = m.vert(0, ry, 0), m.vert(0, -ry, 0)
    eq = [m.vert(rx, 0, 0), m.vert(0, 0, rz), m.vert(-rx, 0, 0), m.vert(0, 0, -rz)]
    for i in range(4):
        j = (i + 1) % 4
        m.tri(top, eq[i], eq[j])
        m.tri(bot, eq[j], eq[i])
    return m.fix_winding()


def prism(points2d, depth):
    """Extrudes a convex-ish polygon (x, y) along Z."""
    m = Mesh()
    n = len(points2d)
    front = [m.vert(x, y, depth / 2) for x, y in points2d]
    back = [m.vert(x, y, -depth / 2) for x, y in points2d]
    cf = m.vert(sum(p[0] for p in points2d) / n, sum(p[1] for p in points2d) / n, depth / 2)
    cb = m.vert(sum(p[0] for p in points2d) / n, sum(p[1] for p in points2d) / n, -depth / 2)
    for i in range(n):
        j = (i + 1) % n
        m.tri(cf, front[i], front[j])
        m.tri(cb, back[j], back[i])
        m.quad(front[i], back[i], back[j], front[j])
    return m.fix_winding()


def ellipsoid(rx, ry, rz, seg=8, rings=6):
    prof = []
    for k in range(rings + 1):
        t = math.pi * k / rings
        prof.append((math.sin(t), -math.cos(t)))
    m = lathe(prof, seg)
    m.v = [(x * rx, y * ry, z * rz) for x, y, z in m.v]
    return m


# --------------------------------------------------------------- models

def skull():
    m = Mesh()
    # Cranium: faceted ellipsoid, flattened at the back of the jaw line.
    m.add(ellipsoid(0.5, 0.45, 0.55, seg=10, rings=7), dy=0.15)
    # Face plate / cheekbones: an angular prism across the front.
    m.add(prism([(-0.42, 0.0), (0.42, 0.0), (0.34, -0.22), (-0.34, -0.22)], 0.5), dy=-0.05, dz=0.12)
    # Jaw: tapered block.
    m.add(prism([(-0.3, 0.0), (0.3, 0.0), (0.2, -0.22), (-0.2, -0.22)], 0.38), dy=-0.27, dz=0.14)
    # Eye sockets: open pyramids sunk into the cranium front. With no cap,
    # their inner faces show (dark recesses when flat shaded, hollow
    # diamonds in line art).
    for sx in (-1, 1):
        e = Mesh()
        a = e.vert(-0.14, 0.1, 0)
        b = e.vert(0.13, 0.1, 0)
        c = e.vert(0.11, -0.09, 0)
        d = e.vert(-0.12, -0.09, 0)
        tip = e.vert(sx * 0.02, 0, -0.16)
        e.tri(a, tip, b); e.tri(b, tip, c); e.tri(c, tip, d); e.tri(d, tip, a)
        m.add(e, dx=sx * 0.19, dy=0.1, dz=0.53)
    # Nose: small inverted triangle.
    n = Mesh()
    a, b, c, tip = n.vert(-0.06, 0, 0), n.vert(0.06, 0, 0), n.vert(0, -0.1, 0), n.vert(0, -0.04, -0.08)
    n.tri(a, b, c); n.tri(a, tip, b); n.tri(b, tip, c); n.tri(c, tip, a)
    m.add(n, dy=-0.07, dz=0.5)
    # Teeth: a row of small blocks.
    for i in range(-2, 3):
        m.add(box(0.07, 0.07, 0.05), dx=i * 0.09, dy=-0.22, dz=0.33)
    return m.normalise()


def rank_d():
    m = Mesh()
    # Cracked shard: two irregular splinters that do not quite touch.
    s1 = Mesh()
    p = [s1.vert(*q) for q in [(0, 0.6, 0), (0.18, -0.1, 0.1), (-0.15, -0.05, 0.12), (0.02, -0.15, -0.16), (0.05, -0.55, 0)]]
    for f in [(0, 1, 2), (0, 2, 3), (0, 3, 1), (4, 2, 1), (4, 3, 2), (4, 1, 3)]:
        s1.tri(*(p[i] for i in f))
    s1.fix_winding()
    m.add(s1)
    m.add(Mesh().add(s1).rotate_z(0.5), dx=0.32, dy=-0.12, sx=0.6, sy=0.6, sz=0.6)
    return m.normalise()


def rank_c():
    m = Mesh()
    top = m.vert(0, 0.8, 0)
    base = [m.vert(0.45 * math.cos(a), -0.2, 0.45 * math.sin(a)) for a in (0, 2.094, 4.189)]
    m.tri(top, base[0], base[1]); m.tri(top, base[1], base[2]); m.tri(top, base[2], base[0])
    m.tri(base[0], base[2], base[1])
    return m.fix_winding().normalise()


def rank_b():
    return octahedron(0.45, 0.7, 0.45).normalise()


def rank_a():
    m = Mesh()
    m.add(octahedron(0.4, 0.62, 0.4))
    m.add(octahedron(0.4, 0.62, 0.4), dx=-0.5, dy=-0.12, sx=0.85, sy=0.85, sz=0.85)
    m.add(octahedron(0.2, 0.3, 0.2), dx=0.25, dy=0.85)  # floating gem
    return m.normalise()


def rank_s():
    m = Mesh()
    shield = [(0, 0.55), (0.38, 0.4), (0.36, -0.05), (0, -0.55), (-0.36, -0.05), (-0.38, 0.4)]
    m.add(prism(shield, 0.14))
    m.add(prism([(0, 0.25), (0.18, 0), (0, -0.25), (-0.18, 0)], 0.1), dz=0.1)  # boss
    for sx in (-1, 1):
        wing = [(0, 0), (sx * 0.5, 0.42), (sx * 0.75, 0.28), (sx * 0.62, 0.05), (sx * 0.72, -0.12), (sx * 0.4, -0.18)]
        if sx < 0:
            wing = list(reversed(wing))
        m.add(prism(wing, 0.05), dx=sx * 0.3, dy=0.12)
    return m.normalise()


def rank_sss():
    m = Mesh()
    # Crown: band with five spikes.
    m.add(lathe([(0.3, -0.12), (0.32, 0.08)], 10))
    for i in range(5):
        a = 2 * math.pi * i / 5
        sp = Mesh()
        b1 = sp.vert(-0.07, 0, 0); b2 = sp.vert(0.07, 0, 0); b3 = sp.vert(0, 0, -0.06); t = sp.vert(0, 0.28, 0)
        sp.tri(b1, b2, t); sp.tri(b2, b3, t); sp.tri(b3, b1, t); sp.tri(b1, b3, b2)
        sp.fix_winding().rotate_y(-a)
        m.add(sp, dx=0.3 * math.sin(a), dy=0.08, dz=0.3 * math.cos(a))
    # Spiked halo ring above.
    ring = Mesh()
    seg = 12
    for i in range(seg):
        a0, a1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
        r_in, r_out = 0.46, 0.54
        p = [ring.vert(r * math.cos(a), 0, r * math.sin(a)) for r in (r_in, r_out) for a in (a0, a1)]
        q = [ring.vert(r * math.cos(a), 0.05, r * math.sin(a)) for r in (r_in, r_out) for a in (a0, a1)]
        ring.quad(p[0], p[1], q[1], q[0]); ring.quad(p[2], q[2], q[3], p[3])
        ring.quad(q[0], q[1], q[3], q[2]); ring.quad(p[0], p[2], p[3], p[1])
        am = (a0 + a1) / 2
        t = ring.vert(0.72 * math.cos(am), 0.025, 0.72 * math.sin(am))
        ring.tri(q[1], q[3], t); ring.tri(p[3], p[1], t)
    m.add(ring.rotate_x(0.35), dy=0.62)
    return m.normalise()


def trophy():
    prof = [(0, -0.5), (0.32, -0.5), (0.32, -0.42), (0.1, -0.38), (0.07, -0.1), (0.12, 0.0),
            (0.32, 0.12), (0.4, 0.5), (0.33, 0.5), (0, 0.18)]
    m = lathe(prof, 8)
    for sx in (-1, 1):
        h = prism([(0, 0), (sx * 0.16, 0.06), (sx * 0.16, 0.24), (0, 0.32)] if sx > 0
                  else [(0, 0.32), (sx * 0.16, 0.24), (sx * 0.16, 0.06), (0, 0)], 0.06)
        m.add(h, dx=sx * 0.36, dy=0.1)
    return m.normalise()


def flame():
    prof = [(0, -0.5), (0.25, -0.42), (0.34, -0.2), (0.28, 0.05), (0.18, 0.25), (0.08, 0.42), (0, 0.6)]
    m = lathe(prof, 7, twist=0.25)
    m.v = [(x * (1 + 0.15 * math.sin(y * 9)), y, z) for x, y, z in m.v]
    inner = lathe([(0, -0.35), (0.14, -0.25), (0.12, 0.0), (0, 0.22)], 5, twist=-0.3)
    m.add(inner, dz=0.12, dy=-0.05)
    return m.normalise()


def hourglass():
    prof = [(0, -0.5), (0.34, -0.5), (0.34, -0.44), (0.28, -0.4), (0.05, -0.02),
            (0.05, 0.02), (0.28, 0.4), (0.34, 0.44), (0.34, 0.5), (0, 0.5)]
    m = lathe(prof, 6)
    for i in range(3):
        a = 2 * math.pi * i / 3
        m.add(box(0.04, 1.0, 0.04), dx=0.36 * math.cos(a), dz=0.36 * math.sin(a))
    return m.normalise()


def calendar_block():
    m = Mesh()
    body = [(-0.45, 0.4), (0.3, 0.4), (0.45, 0.25), (0.45, -0.45), (-0.45, -0.45)]
    m.add(prism(body, 0.16))
    for i in range(3):  # page marks
        m.add(box(0.6, 0.04, 0.03), dy=0.12 - i * 0.18, dz=0.095)
    for sx in (-0.25, 0.15):  # binder rings
        m.add(box(0.06, 0.18, 0.06), dx=sx, dy=0.45)
    return m.normalise()


MODELS = [
    ('skull.obj', skull, 500, 'angular skull'),
    ('rank_d.obj', rank_d, 120, 'cracked shard'),
    ('rank_c.obj', rank_c, 120, 'triangular pyramid'),
    ('rank_b.obj', rank_b, 160, 'faceted gem'),
    ('rank_a.obj', rank_a, 260, 'double gem with a floating gem'),
    ('rank_s.obj', rank_s, 400, 'winged shield'),
    ('rank_sss.obj', rank_sss, 580, 'crown over a spiked halo'),
    ('trophy.obj', trophy, 300, 'faceted trophy cup'),
    ('flame.obj', flame, 200, 'stylised flame'),
    ('hourglass.obj', hourglass, 180, 'angular hourglass'),
    ('calendar_block.obj', calendar_block, 160, 'calendar block with page marks'),
]

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, fn, budget, comment in MODELS:
        fn().write(name, budget, comment)
