#!/usr/bin/env python3
"""Makes game/weapons/flamer.json, the model of the flamethrower: python3 tools/flamer.py <parts of the PKP.json>

The stock, the grip and the texture are those of the PKP (models/LICENSE_weapons.txt), so the poses, the reload and the material
are there already: the tank has the place of the belt box. The tank, the lance, the nozzle and the hose are made here. The
argument is the output of tools/flamer_parts.gd. Axes of the game: -z to the front, +y up, m."""
import json
import sys
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent.parent / 'game/weapons/flamer.json'
# places of the texture of the PKP (of 900 px): worn green paint, gun metal, black polymer
PAINT, METAL, DARK = (194, 576, 276, 724), (392, 562, 436, 756), (6, 700, 40, 760)
DIAL = (218, 731, 246, 736)      # the bare white of worn paint


class Part:
    def __init__(self):
        self.p, self.n, self.uv, self.i = [], [], [], []

    def grid(self, p, n, uv, flip=False):
        """A net of rows x columns of places."""
        rows, cols = p.shape[:2]
        at = len(self.p)
        self.p += p.reshape(-1, 3).tolist()
        self.n += n.reshape(-1, 3).tolist()
        self.uv += uv.reshape(-1, 2).tolist()
        for r in range(rows - 1):
            for c in range(cols - 1):
                a, b, d, e = at + r * cols + c, at + r * cols + c + 1, at + (r + 1) * cols + c, at + (r + 1) * cols + c + 1
                quad = [a, d, b, b, d, e]
                for t in (quad[:3], quad[3:]):
                    x = [np.array(self.p[k]) for k in t]
                    side = np.cross(x[1] - x[0], x[2] - x[0])
                    if np.linalg.norm(side) < 1e-10:
                        continue
                    # the front of a face is clockwise in the engine
                    self.i += t if np.dot(side, sum(np.array(self.n[k]) for k in t)) < 0 else [t[0], t[2], t[1]]

    def add(self, row, keep):
        """The faces of a part of the PKP whose three corners `keep` allows."""
        p = np.array(row['p'])
        ok = keep(p)
        tri = np.array(row['i']).reshape(-1, 3)
        tri = tri[ok[tri].all(1)]
        used = np.unique(tri)
        new = np.full(len(p), -1)
        new[used] = np.arange(len(used)) + len(self.p)
        self.p += p[used].tolist()
        self.n += np.array(row['n'])[used].tolist()
        self.uv += np.array(row['uv'])[used].tolist()
        self.i += new[tri].ravel().tolist()

    def out(self):
        r = lambda a, k: [round(float(x), k) for row in a for x in row]
        return {'p': r(self.p, 4), 'n': r(self.n, 3), 'uv': r(self.uv, 4), 'i': [int(x) for x in self.i]}


def spot(rect, u, v):
    """u, v = 0..1 and on: the place goes to and fro, so there is no seam."""
    fold = lambda x: 1 - np.abs((x % 2) - 1)
    x0, y0, x1, y1 = rect
    return np.stack([(x0 + (x1 - x0) * fold(u)) / 900, (y0 + (y1 - y0) * fold(v)) / 900], -1)


def frame(way):
    way = np.array(way, float) / np.linalg.norm(way)
    a = np.cross(way, [0, 1, 0] if abs(way[1]) < 0.9 else [1, 0, 0])
    a /= np.linalg.norm(a)
    return a, np.cross(way, a), way


def lathe(part, a, way, profile, rect, sides=24, turns=2.0, around=(0, 2 * np.pi), v=None):
    """A turned shape from `a` along `way`: profile = [(m along, radius)], each piece with its own hard edge."""
    x, y, z = frame(way)
    t = np.linspace(around[0], around[1], sides + 1)
    ring = np.outer(np.cos(t), x) + np.outer(np.sin(t), y)
    total = profile[-1][0] - profile[0][0] or 1.0
    for (s0, r0), (s1, r1) in zip(profile, profile[1:]):
        slope = np.array([r0 - r1, s1 - s0], float)
        slope /= np.linalg.norm(slope) or 1.0
        n = ring * slope[1] + z * slope[0]
        p = np.stack([np.array(a) + z * s + ring * r for s, r in ((s0, r0), (s1, r1))])
        vs = [(s - profile[0][0]) / total if v is None else v for s in (s0, s1)]
        if s0 == s1:
            vs = [vs[0], vs[0] + 0.06]
        uv = np.stack([spot(rect, t / (2 * np.pi) * turns, np.full_like(t, k)) for k in vs])
        part.grid(p, np.stack([n, n]), uv)


def dome(r, depth, steps=6, out=True):
    """The profile of a round end, from its rim (out) or to its rim."""
    a = np.linspace(0, np.pi / 2, steps + 1)
    row = [(depth * np.sin(k), r * np.cos(k)) for k in a]
    return row if out else [(-s, q) for s, q in row][::-1]


def tube(part, pts, r, rect, sides=10, steps=28):
    """A hose along a smooth way through `pts`."""
    pts = np.array(pts, float)
    ext = np.vstack([2 * pts[0] - pts[1], pts, 2 * pts[-1] - pts[-2]])
    line = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = ext[i:i + 4]
        for t in np.linspace(0, 1, steps // (len(pts) - 1) + 1)[(1 if i else 0):]:
            line.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    line = np.array(line)
    way = np.gradient(line, axis=0)
    way /= np.linalg.norm(way, axis=1)[:, None]
    x = frame(way[0])[0]
    t = np.linspace(0, 2 * np.pi, sides + 1)
    p, n, uv = [], [], []
    for k, (c, z) in enumerate(zip(line, way)):
        x = x - z * np.dot(x, z)
        x /= np.linalg.norm(x)
        ring = np.outer(np.cos(t), x) + np.outer(np.sin(t), np.cross(z, x))
        rib = r * (1.0 + 0.08 * (k % 2))
        p.append(c + ring * rib), n.append(ring), uv.append(spot(rect, t / np.pi, np.full_like(t, k * 0.2)))
    part.grid(np.array(p), np.array(n), np.array(uv))


def block(part, lo, hi, rect, cut=0.004):
    """A box with cut edges."""
    lo, hi = np.array(lo, float), np.array(hi, float)
    for axis in range(3):
        for sign in (-1, 1):
            u, v = [k for k in range(3) if k != axis]
            q = np.zeros((4, 4, 3))
            n = np.zeros((4, 4, 3))
            a = [lo[u], lo[u] + cut, hi[u] - cut, hi[u]]
            b = [lo[v], lo[v] + cut, hi[v] - cut, hi[v]]
            uv = np.zeros((4, 4, 2))
            for i in range(4):
                for j in range(4):
                    rim = (i in (0, 3)) + (j in (0, 3))
                    q[i, j, u], q[i, j, v] = a[i], b[j]
                    q[i, j, axis] = (hi if sign > 0 else lo)[axis] - sign * cut * (0.5 if rim else 0)
                    n[i, j, axis] = sign
                    n[i, j, u] = (i == 3) * 0.8 - (i == 0) * 0.8
                    n[i, j, v] = (j == 3) * 0.8 - (j == 0) * 0.8
                    n[i, j] /= np.linalg.norm(n[i, j])
                    uv[i, j] = spot(rect, np.array(0.1 + (a[i] - lo[u]) * 8), np.array(0.1 + (b[j] - lo[v]) * 5))
            part.grid(q, n, uv)


def ring(part, z, r, wide, rect, centre=(0, 0), deep=0.003, sides=24):
    lathe(part, (centre[0], centre[1], z + wide / 2), (0, 0, -1), [(0, r - deep), (0, r), (wide, r), (wide, r - deep)], rect, sides, v=0.5)


def gun(pkp):
    body, tank, valve = Part(), Part(), Part()
    # without the works of the PKP, which are open there: the valve house closes the gap
    body.add(pkp['w_pkp_body'], lambda p: (p[:, 2] > 0.088) | (p[:, 2] > -0.05) & (p[:, 1] < -0.034))
    front = (0, 0, -1)
    # the valve house between the stock and the lance
    block(body, (-0.026, -0.034, -0.205), (0.026, 0.030, 0.024), METAL, 0.009)
    block(body, (-0.020, -0.036, 0.020), (0.020, 0.012, 0.108), METAL, 0.006)
    lathe(body, (0, 0.010, 0.106), (0, 0, -1), [(0, 0.0), (0, 0.014), (0.006, 0.018), (0.09, 0.018)], METAL, 20)
    for x in (-1, 1):
        for z in (-0.17, -0.12, -0.07, -0.02):
            lathe(body, (x * 0.026, 0.020, z), (x, 0, 0), [(0, 0.0055), (0.0035, 0.0055), (0.0045, 0.004), (0.0045, 0.0)], METAL, 6)
        block(body, (x * 0.0265 - 0.003, -0.022, -0.185), (x * 0.0265 + 0.003, -0.008, 0.010), DARK, 0.002)
    block(body, (-0.014, 0.027, -0.19), (0.014, 0.0455, -0.010), METAL, 0.005)
    lathe(body, (0, 0.0, -0.200), front, [(0, 0.031), (0.004, 0.034), (0.022, 0.034), (0.030, 0.024)], METAL)
    # the manometer looks at the player
    lathe(body, (-0.024, 0.060, -0.060), (0, 0.45, 1), [(-0.012, 0.0), (-0.012, 0.0130), (0.004, 0.0130), (0.006, 0.0115)], DARK, 20)
    lathe(body, (-0.024, 0.060, -0.060), (0, 0.45, 1), [(0.0045, 0.0118), (0.0045, 0.0)], DIAL, 20)
    block(body, (-0.0248, 0.0605, -0.0555), (-0.0232, 0.0700, -0.0535), DARK, 0.0003)
    lathe(body, (-0.020, 0.0455, -0.066), (0, 1, 0), [(0, 0.005), (0.012, 0.005)], METAL, 10)
    # the handle of the left hand
    lathe(body, (0, -0.006, -0.236), front, [(0, 0.024), (0, 0.031), (0.012, 0.0335), (0.168, 0.0315), (0.176, 0.028), (0.176, 0.0)], DARK, 20)
    for k in range(9):
        ring(body, -0.262 - 0.0155 * k, 0.0345, 0.006, DARK, (0, -0.006), 0.004, 20)
    # the lance, its heat shield with rings and four rails
    lathe(body, (0, 0, -0.225), front, [(0, 0.0125), (0.48, 0.0125)], METAL, 16, v=None)
    for k in range(8):
        ring(body, -0.440 - 0.031 * k, 0.0265, 0.011, METAL, deep=0.0055)
    for a in np.arange(4) * np.pi / 2 + np.pi / 4:
        c = np.array([np.cos(a), np.sin(a)]) * 0.0245
        lathe(body, (c[0], c[1], -0.432), front, [(0, 0.0), (0, 0.0028), (0.236, 0.0028), (0.236, 0.0)], METAL, 8)
    # the nozzle: a bell with a dark throat
    lathe(body, (0, 0, -0.690), front, [(0, 0.0125), (0, 0.021), (0.010, 0.0225), (0.024, 0.0225), (0.030, 0.0185), (0.045, 0.0205), (0.080, 0.0300), (0.085, 0.0300), (0.085, 0.0265), (0.050, 0.0150), (0.050, 0.0)], METAL, 28)
    # the pilot burner under it
    tube(body, [(0.012, -0.030, -0.215), (0.012, -0.042, -0.27), (0.008, -0.0455, -0.40), (0, -0.0415, -0.56), (0, -0.0375, -0.69)], 0.0042, METAL, 8, 24)
    lathe(body, (0, -0.0375, -0.685), (0, 0.16, -1), [(0, 0.0), (0, 0.0075), (0.052, 0.0075), (0.060, 0.0095), (0.074, 0.0095), (0.074, 0.0065), (0.055, 0.0045), (0.055, 0.0)], METAL, 14)
    block(body, (-0.004, -0.040, -0.700), (0.004, -0.016, -0.688), METAL, 0.001)
    # the front sight on the last ring, the rear one on the house
    block(body, (-0.0025, 0.024, -0.728), (0.0025, 0.062, -0.720), METAL, 0.0008)
    for x in (-1, 1):
        block(body, (x * 0.0125 - 0.002, 0.024, -0.730), (x * 0.0125 + 0.002, 0.068, -0.718), METAL, 0.0008)
        block(body, (x * 0.0075 - 0.0025, 0.045, -0.165), (x * 0.0075 + 0.0025, 0.0625, -0.155), METAL, 0.0008)
    ring(body, -0.7185, 0.0285, 0.013, METAL, deep=0.016)
    # the hose from the tank to the lance
    tube(body, [(0.030, -0.010, -0.180), (0.056, -0.018, -0.215), (0.052, -0.022, -0.31), (0.040, -0.016, -0.39), (0.014, -0.004, -0.425)], 0.0075, DARK, 10, 40)
    lathe(body, (0.0265, -0.009, -0.176), (1, -0.2, -0.6), [(0, 0.011), (0.012, 0.011), (0.012, 0.0)], METAL, 6)

    # the tank in the place of the box: two bottles that lie along the gun
    for x, r, a, long, rect in ((-0.034, 0.047, 0.005, 0.215, PAINT), (0.045, 0.030, -0.005, 0.190, PAINT)):
        y = -0.105 if r > 0.04 else -0.092
        row = [(s + 0.5 * r, q) for s, q in dome(r, 0.5 * r, out=False)] + [(long - 0.5 * r, r)] + [(long - 0.5 * r + s, q) for s, q in dome(r, 0.5 * r)][1:]
        lathe(tank, (x, y, a), front, row, rect, 28, 2.0)
        for k in (0.22, 0.78):
            ring(tank, a - long * k, r + 0.0022, 0.013, METAL, (x, y), 0.004, 28)
        lathe(tank, (x, y, a - long + 0.004), front, [(0, 0.012), (0.012, 0.012), (0.014, 0.009), (0.026, 0.009), (0.026, 0.0)], METAL, 6)
    block(tank, (-0.012, -0.076, -0.170), (0.030, -0.036, -0.045), METAL, 0.003)
    # the lever of the valve
    lathe(valve, (0.028, 0.008, -0.085), (1, 0, 0), [(0, 0.009), (0.010, 0.009), (0.012, 0.007), (0.012, 0.0)], METAL, 14)
    block(valve, (0.036, 0.003, -0.128), (0.042, 0.013, -0.080), METAL, 0.002)
    lathe(valve, (0.034, 0.008, -0.126), (1, 0, 0), [(0, 0.0), (0, 0.007), (0.018, 0.007), (0.018, 0.0)], DARK, 12)
    return body, tank, valve


def wide():
    """The wide nozzle: a flat fan that goes over the bell. Its origin is the end of the lance."""
    out = Part()
    sides = 33
    t = np.linspace(0, 2 * np.pi, sides)
    rows = [(0.050, 0.034, 0.034), (0.012, 0.034, 0.034), (0.004, 0.036, 0.031), (-0.050, 0.070, 0.0135), (-0.055, 0.070, 0.0135), (-0.055, 0.065, 0.0095), (-0.010, 0.030, 0.020)]
    for (z0, a0, b0), (z1, a1, b1) in zip(rows, rows[1:]):
        inner = z1 > z0 and a1 < a0 and z0 < -0.02
        p = np.stack([np.stack([a * np.sign(np.cos(t)) * np.abs(np.cos(t)) ** 0.7, b * np.sign(np.sin(t)) * np.abs(np.sin(t)) ** 0.7, np.full_like(t, z)], -1) for z, a, b in ((z0, a0, b0), (z1, a1, b1))])
        n = np.stack([np.cos(t) / max(a0, a1), np.sin(t) / max(b0, b1), np.full_like(t, 0)], -1)
        n /= np.linalg.norm(n, axis=1)[:, None]
        if z0 == z1:
            n = np.tile([0.0, 0.0, -1.0], (sides, 1))
        n = -n if inner else n
        out.grid(p, np.stack([n, n]), np.stack([spot(METAL, t / np.pi, np.full_like(t, v)) for v in (0.2, 0.7)]))
    ring(out, 0.040, 0.0365, 0.010, METAL)
    return out


def main():
    pkp = json.loads(Path(sys.argv[1]).read_text())
    body, tank, valve = gun(pkp)
    at = lambda role, p: {'role': role, 'at': p}
    model = {
        'w_flamer': {'like': 'w_pkp', 'parts': {'body': body.out(), 'mag': tank.out(), 'bolt': valve.out()},
                     'places': [at('eye', [0.013, 0.062, 0.15]), at('sight', [0.0, 0.062, -0.724]), at('muzzle', [0, 0, -0.775]), at('pilot', [0, -0.026, -0.765]), at('mount_muzzle', [0, 0, -0.775]),
                                at('grip_r', [0.014, -0.118, 0.105]), at('grip_l', [-0.013, -0.036, -0.322])]},
        'a_wide': {'like': 'w_pkp', 'parts': {'': wide().out()}, 'places': [at('tip', [0, 0, -0.055])]},
    }
    # the line of the sights lies over the middle: the rear notch stands beside the manometer
    model['w_flamer']['places'][0]['at'][0] = 0.0
    OUT.write_text(json.dumps(model, separators=(',', ':')) + '\n')
    print(OUT, OUT.stat().st_size, {k: {r: len(p['i']) // 3 for r, p in m['parts'].items()} for k, m in model.items()})


if __name__ == '__main__':
    main()
