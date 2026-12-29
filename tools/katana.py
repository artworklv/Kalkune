#!/usr/bin/env python3
"""Makes game/weapons/katana.json, the model of the katana (#259): python3 tools/katana.py

All of it is made here; the texture is that of the PKP, the steel and the brass are paints of `GunModels.SKINS`. In the axes of the blade: +y to
the point, -z the edge, 0 = the guard. `turn` puts it in the axes of a pistol, so the hands of the others hold the handle as a grip."""
import json
from pathlib import Path

import numpy as np

from flamer import DARK, METAL, Part, lathe, spot

OUT = Path(__file__).resolve().parent.parent / 'game/weapons/katana.json'
LONG, CURVE = 0.70, 0.016
LEAN = np.radians(24)
HAND = np.array([0.0, -0.045, 0.045])      # the middle of the right fist on the grip of a pistol
GRIP = -0.055                              # … and on the handle


def turn(p, place=True):
    p = np.asarray(p, float)
    if place:
        p = p - [0, GRIP, 0]
    c, s = np.cos(-LEAN), np.sin(-LEAN)
    q = np.stack([p[..., 0], c * p[..., 1] - s * p[..., 2], s * p[..., 1] + c * p[..., 2]], -1)
    return q + HAND if place else q


def strip(part, a, b, rect, v0=0.0, v1=1.0):
    """A band between two lines with its own hard edge."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    along = np.gradient(a, axis=0)
    n = np.cross(along, b - a)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    mid = (a + b) / 2
    out = mid - np.stack([np.zeros(len(a)), a[:, 1], np.full(len(a), 0.0) + bow(a[:, 1])], -1)
    n = np.where((n * out).sum(1, keepdims=True) < 0, -n, n)
    u = np.linspace(0, 6, len(a))
    uv = np.stack([spot(rect, u, np.full(len(a), v0)), spot(rect, u, np.full(len(a), v1))])
    part.grid(np.stack([a, b]), np.stack([n, n]), uv)


def bow(y):
    return CURVE * (np.clip(y, 0, LONG) / LONG) ** 2 * 2.2


def blade():
    part, y = Part(), np.concatenate([np.linspace(0.0, LONG - 0.045, 22), np.linspace(LONG - 0.040, LONG, 7)])
    tip = np.clip((y - (LONG - 0.045)) / 0.045, 0, 1)
    wide = 0.031 - 0.008 * y / LONG
    back = bow(y) + wide / 2
    edge = back - wide * (1 - tip ** 1.6)
    ridge = back - (back - edge) * 0.36
    thick = (0.0036 - 0.0011 * y / LONG) * (1 - 0.92 * tip ** 2)
    line = lambda x, z: np.stack([x, y, z], -1)
    zero = np.zeros_like(y)
    for side in (1, -1):
        # the hard edge has a brighter place of the texture: a band of 1 cm, then the flank, the ridge and the back
        temper = edge + (ridge - edge) * 0.42
        strip(part, line(zero, edge), line(side * thick * 0.42, temper), METAL, 0.05, 0.12)
        strip(part, line(side * thick * 0.42, temper), line(side * thick, ridge), METAL, 0.2, 0.45)
        strip(part, line(side * thick, ridge), line(side * thick * 0.72, back), METAL, 0.5, 0.65)
        strip(part, line(side * thick * 0.72, back), line(zero, back + 0.0012 * (1 - tip)), METAL, 0.7, 0.75)
    return part


def blood():
    """Runs and drops over the flanks: a second skin 0.3 mm over the steel."""
    part, rng = Part(), np.random.default_rng(3)
    for k in range(46):
        y0 = rng.uniform(0.10, LONG - 0.06) if k > 12 else rng.uniform(0.35, LONG - 0.05)
        long, side = rng.uniform(0.02, 0.10), 1 if k % 2 else -1
        ys = np.linspace(y0, min(y0 + long, LONG - 0.03), 7)
        wide = 0.031 - 0.008 * ys / LONG
        back = bow(ys) + wide / 2
        at, r = rng.uniform(0.1, 0.62), rng.uniform(0.08, 0.30)
        form = np.sin(np.linspace(0.15, np.pi - 0.15, 7)) ** 0.7
        zs = [back - wide * np.clip(1 - at + s * r * form * rng.uniform(0.7, 1.0, 7), 0.02, 0.98) for s in (1, -1)]
        x = lambda z: side * (0.0008 + np.interp((back - z) / wide, [0, 0.36, 1], [0.0027, 0.0038, 0.0002]))
        a, b = (np.stack([x(z), ys, z], -1) for z in zs)
        strip(part, a, b, METAL, 0.1, 0.2)
    return part


def ring(part, y0, y1, rx, rz, rect, n=28):
    """A flat round body between two heights."""
    t = np.linspace(0, 2 * np.pi, n + 1)
    e = np.stack([np.cos(t), np.zeros_like(t), np.sin(t)], -1)
    size = np.array([rx, 1, rz])
    for y, up in ((y1, 1), (y0, -1)):
        hub = np.zeros((n + 1, 3)) + [0, y, 0]
        rim = e * size + [0, y, 0]
        nn = np.zeros((2, n + 1, 3)) + [0, up, 0]
        part.grid(np.stack([hub, rim]), nn, np.stack([spot(rect, t, np.full(n + 1, 0.1)), spot(rect, t, np.full(n + 1, 0.8))]))
    part.grid(np.stack([e * size + [0, y0, 0], e * size + [0, y1, 0]]), np.stack([e, e]), np.stack([spot(rect, t, np.full(n + 1, 0.2)), spot(rect, t, np.full(n + 1, 0.4))]))


def brass():
    part = Part()
    ring(part, 0.0, 0.024, 0.0062, 0.0175, METAL)        # the collar of the blade
    ring(part, -0.0175, -0.0055, 0.0148, 0.0195, METAL)
    ring(part, -0.268, -0.252, 0.0148, 0.0190, METAL)    # the end of the handle
    ring(part, -0.135, -0.105, 0.0150, 0.0060, METAL)    # a small ornament under the wrap
    return part


def handle():
    part = Part()
    ring(part, -0.0055, 0.0, 0.0385, 0.0395, DARK, 36)     # the guard
    n, m = 66, 24
    y, t = np.linspace(-0.254, -0.016, n), np.linspace(0, 2 * np.pi, m + 1)
    Y, T = np.meshgrid(y, t, indexing='ij')
    # the wrap: two bands that cross, and the skin of a ray in the gaps between them
    cross = np.maximum(np.cos(2 * (T + Y * 105)), np.cos(2 * (T - Y * 105)))
    high = np.clip((cross - 0.05) * 2.2, 0, 1)
    waist = 1 - 0.06 * np.sin((Y + 0.254) / 0.238 * np.pi)
    r = waist * (1 + 0.10 * high)
    p = np.stack([0.0128 * r * np.cos(T), Y, 0.0172 * r * np.sin(T)], -1)
    dy, dt = np.gradient(p, axis=0), np.gradient(p, axis=1)
    nn = np.cross(dy, dt)
    nn /= np.linalg.norm(nn, axis=2, keepdims=True)
    nn = np.where((nn * np.stack([np.cos(T), 0 * T, np.sin(T)], -1)).sum(2, keepdims=True) < 0, -nn, nn)
    part.grid(p, nn, spot(DARK, T / 2 + high * 0.3, Y * 9))
    return part


def main():
    parts = {}
    for role, make, skin in (('blade', blade, 'steel'), ('blood', blood, 'gore'), ('brass', brass, 'gold'), ('handle', handle, 'stock')):
        part = make()
        part.p = turn(part.p).tolist()
        part.n = turn(part.n, False).tolist()
        parts[role] = {**part.out(), 'skin': skin}
    at = lambda p: [round(float(v), 4) for v in turn(p)]
    places = [{'role': 'sight', 'at': at([0, 0.1, 0.02])}, {'role': 'eye', 'at': at([0, 0.0, 0.3])}, {'role': 'muzzle', 'at': at([0, LONG, 0.02])}]
    OUT.write_text(json.dumps({'w_katana': {'like': 'w_pkp', 'parts': parts, 'places': places}}, separators=(',', ':')))
    print(OUT, OUT.stat().st_size, {k: len(v['i']) // 3 for k, v in parts.items()})


if __name__ == '__main__':
    main()
