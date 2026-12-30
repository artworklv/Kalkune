#!/usr/bin/env python3
"""Makes game/weapons/chainsaw.json, the model of the chainsaw (#261): python3 tools/chainsaw.py

All of it is made here; the texture is that of the PKP, the orange and the steel are paints of `GunModels.SKINS`. The rear handle is where a hand holds the
grip of the PKP and the front handle where it holds the lance, so the others need no new clips. Axes of the game: -z to the front, +y up, m."""
import json
from pathlib import Path

import numpy as np

from flamer import DARK, METAL, Part, block, lathe, spot, tube

OUT = Path(__file__).resolve().parent.parent / 'game/weapons/chainsaw.json'
BAR = np.array([0.050, -0.155])            # x, y of the middle of the bar
FROM, TO, HALF = -0.285, -0.860, 0.043     # z of its foot and of its end, half of its height
LINKS = 46


def rim(s, grow=0.0):
    """The place and the way of the chain at the part s = 0..1 of its round: over the top to the end, round the nose, back below."""
    r = HALF + grow
    straight = abs(TO - FROM) - HALF
    arc, back = np.pi * r, np.pi * r
    total = 2 * straight + arc + back
    d = (s % 1.0) * total
    if d < straight:
        return np.array([r, FROM - d]), np.array([0, -1.0])
    d -= straight
    if d < arc:
        a = d / r
        return np.array([r * np.cos(a), FROM - straight - r * np.sin(a)]), np.array([-np.sin(a), -np.cos(a)])
    d -= arc
    if d < straight:
        return np.array([-r, FROM - straight + d]), np.array([0, 1.0])
    a = (d - straight) / r
    return np.array([-r * np.cos(a), FROM + r * np.sin(a)]), np.array([np.sin(a), np.cos(a)])


def outline(n=26):
    """The edge of the bar, a closed line in (y, z)."""
    a = np.linspace(np.pi / 2, -np.pi / 2, n)
    nose = np.stack([HALF * np.sin(a), TO + HALF - HALF * np.cos(a)], -1)
    return np.vstack([[[HALF, FROM + 0.03]], nose, [[-HALF, FROM + 0.03]]])


def plate(part, line, x, thick, rect, turns=4.0):
    """A flat piece with the outline `line` (y, z): two faces and the rim between them."""
    y, z = line[:, 0], line[:, 1]
    n = len(line)
    for side in (1, -1):
        rows = np.stack([np.stack([np.full(n, x + side * thick / 2), y * k, z], -1) for k in (1.0, 0.0)])
        nn = np.zeros((2, n, 3)) + [side, 0, 0]
        u = (z - z.min()) * turns
        part.grid(rows, nn, np.stack([spot(rect, u, np.full(n, 0.15)), spot(rect, u, np.full(n, 0.75))]))
    way = np.gradient(line, axis=0)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
    out = np.stack([np.zeros(n), -way[:, 1], way[:, 0]], -1)
    mid = np.stack([np.zeros(n), y, z - (FROM + TO) / 2], -1)
    out = np.where((out * mid).sum(1, keepdims=True) < 0, -out, out)
    rows = np.stack([np.stack([np.full(n, x + s * thick / 2), y, z], -1) for s in (1, -1)])
    part.grid(rows, np.stack([out, out]), np.stack([spot(rect, (z - z.min()) * turns, np.full(n, v)) for v in (0.3, 0.5)]))


def bar():
    part = Part()
    line = outline()
    plate(part, line, BAR[0], 0.0046, METAL)
    part.p = [[x, y + BAR[1], z] for x, y, z in part.p]
    # the spikes that hold the wood
    for k in range(4):
        y = BAR[1] - 0.052 + 0.024 * k
        tri = np.array([[y - 0.010, -0.300], [y, -0.326], [y + 0.010, -0.300]])
        spikes = Part()
        for x in (BAR[0] - 0.014, BAR[0] + 0.014):
            for side in (1, -1):
                q = np.stack([np.stack([np.full(3, x + side * 0.0015), tri[:, 0], tri[:, 1]], -1), np.stack([np.full(3, x + side * 0.0015), np.full(3, y), np.full(3, -0.300)], -1)])
                spikes.grid(q, np.zeros((2, 3, 3)) + [side, 0, 0], np.zeros((2, 3, 2)) + spot(METAL, np.array(0.3), np.array(0.3)))
        at = len(part.p)
        part.p += spikes.p
        part.n += spikes.n
        part.uv += spikes.uv
        part.i += [i + at for i in spikes.i]
    return part


def chain(shift):
    """The links; every second one has a tooth. Two of these, half a link apart: one and then the other shows, and the chain runs."""
    part = Part()
    for k in range(LINKS):
        s = (k + shift) / LINKS
        (y, z), (wy, wz) = rim(s, 0.0025)
        tooth = k % 2 == 0
        long, high, wide = 0.0125, 0.0105 if tooth else 0.0060, 0.0088 if tooth else 0.0064
        n = np.array([-wz, wy]) if (np.array([-wz, wy]) @ np.array([y, z - np.clip(z, TO + HALF, FROM)])) > 0 else np.array([wz, -wy])
        c = np.array([y, z])
        corners = lambda a, b: c + np.array([wy, wz]) * a * long / 2 + n * b
        lean = 0.35 if tooth else 0.0
        q = [corners(-1, -0.002), corners(1, -0.002), corners(1 - lean, high), corners(-1, high * (0.62 if tooth else 1.0))]
        for side in (1, -1):
            x = BAR[0] + side * wide / 2
            grid = np.array([[[x, *q[0]], [x, *q[1]]], [[x, *q[3]], [x, *q[2]]]])
            part.grid(grid, np.zeros((2, 2, 3)) + [side, 0, 0], np.array([[spot(METAL, 0.1, 0.1), spot(METAL, 0.3, 0.1)], [spot(METAL, 0.1, 0.4), spot(METAL, 0.3, 0.4)]]))
        for a, b in ((3, 2), (2, 1), (0, 3)):
            d = np.array(q[b]) - np.array(q[a])
            nn = np.array([-d[1], d[0]])
            nn = nn / max(np.linalg.norm(nn), 1e-9)
            mid = (np.array(q[a]) + np.array(q[b])) / 2 - sum(np.array(v) for v in q) / 4
            nn = nn if nn @ mid > 0 else -nn
            grid = np.array([[[BAR[0] - wide / 2, *q[a]], [BAR[0] - wide / 2, *q[b]]], [[BAR[0] + wide / 2, *q[a]], [BAR[0] + wide / 2, *q[b]]]])
            part.grid(grid, np.zeros((2, 2, 3)) + [0, *nn], np.array([[spot(METAL, 0.5, 0.6), spot(METAL, 0.7, 0.6)], [spot(METAL, 0.5, 0.8), spot(METAL, 0.7, 0.8)]]))
    part.p = [[x, y + BAR[1], z] for x, y, z in part.p]
    return part


def strip():
    """The chain at full speed: a smooth band with streaks."""
    part, n = Part(), 90
    s = np.linspace(0, 1, n)
    rows, nn, uv = [], [], []
    for off, grow in ((-0.0044, 0.0), (-0.0036, 0.0100), (0.0036, 0.0100), (0.0044, 0.0)):
        pts = np.array([rim(k, 0.0)[0] for k in s])
        ways = np.array([rim(k, 0.0)[1] for k in s])
        out = np.stack([-ways[:, 1], ways[:, 0]], -1)
        core = np.stack([pts[:, 0], pts[:, 1] - np.clip(pts[:, 1], TO + HALF, FROM)], -1)
        out = np.where((out * core).sum(1, keepdims=True) < 0, -out, out)
        q = pts + out * grow
        rows.append(np.stack([np.full(n, BAR[0] + off), q[:, 0] + BAR[1], q[:, 1]], -1))
        side = np.sign(off) * (1.0 if grow == 0 else 0.5)
        v = np.stack([np.full(n, side), out[:, 0] * (0.3 if grow == 0 else 1), out[:, 1] * (0.3 if grow == 0 else 1)], -1)
        nn.append(v / np.linalg.norm(v, axis=1, keepdims=True))
        uv.append(spot(METAL, s * 3, np.full(n, 0.2 + 0.15 * len(uv))))
    part.grid(np.array(rows), np.array(nn), np.array(uv))
    return part


def shell():
    """The orange housing."""
    part = Part()
    block(part, (-0.070, -0.225, -0.275), (0.034, -0.095, -0.030), METAL, 0.014)
    block(part, (-0.052, -0.105, -0.255), (0.022, -0.068, -0.060), METAL, 0.012)      # the cover of the filter
    block(part, (0.030, -0.215, -0.300), (0.078, -0.105, -0.120), METAL, 0.012)       # the cover of the clutch
    lathe(part, (-0.066, -0.150, -0.150), (-1, 0, 0), [(0, 0.062), (0.010, 0.062), (0.020, 0.054), (0.022, 0.030), (0.022, 0.0)], METAL, 28)      # the starter
    return part


def dark():
    part = Part()
    # the front handle goes round the housing, the rear one is a loop
    tube(part, [(-0.060, -0.222, -0.215), (-0.098, -0.205, -0.235), (-0.112, -0.120, -0.285), (-0.092, -0.050, -0.318), (-0.013, -0.034, -0.326), (0.060, -0.044, -0.318), (0.086, -0.090, -0.285)], 0.0135, DARK, 12, 60)
    tube(part, [(-0.012, -0.112, -0.040), (0.0, -0.088, 0.030), (0.006, -0.090, 0.095), (0.006, -0.120, 0.160), (0.004, -0.180, 0.168), (0.0, -0.216, 0.100), (-0.012, -0.216, -0.040)], 0.0165, DARK, 12, 66)
    block(part, (-0.004, -0.122, 0.045), (0.014, -0.104, 0.080), METAL, 0.003)        # the trigger
    # the guard of the front hand
    guard = Part()
    block(guard, (-0.085, -0.062, -0.004), (0.050, 0.008, 0.004), DARK, 0.003)
    c, s = np.cos(0.35), np.sin(0.35)
    part_at = len(part.p)
    part.p += [[x, c * y + s * z - 0.010, -s * y + c * z - 0.372] for x, y, z in guard.p]
    part.n += [[x, c * y + s * z, -s * y + c * z] for x, y, z in guard.n]
    part.uv += guard.uv
    part.i += [i + part_at for i in guard.i]
    # the exhaust, the ribs of the cylinder, the caps of the tanks, the feet
    block(part, (-0.050, -0.190, -0.318), (0.020, -0.115, -0.270), METAL, 0.006)
    lathe(part, (-0.020, -0.150, -0.316), (-0.3, -0.1, -1), [(0, 0.012), (0.016, 0.012), (0.016, 0.008), (0.002, 0.008)], METAL, 14)
    for k in range(7):
        block(part, (-0.074, -0.118 - 0.0125 * k, -0.262), (-0.066, -0.112 - 0.0125 * k, -0.215), METAL, 0.001)
    for z in (-0.235, -0.070):
        lathe(part, (-0.066, -0.200, z), (-1, 0, 0), [(0, 0.017), (0.009, 0.017), (0.012, 0.013), (0.012, 0.0)], DARK, 16)
        block(part, (-0.055, -0.236, z - 0.02), (0.020, -0.222, z + 0.02), DARK, 0.004)
    lathe(part, (-0.087, -0.150, -0.150), (-1, 0, 0), [(0, 0.026), (0.004, 0.026), (0.006, 0.020), (0.006, 0.0)], METAL, 20)
    for k in range(3):
        lathe(part, (0.077, -0.160, -0.270 + 0.045 * k), (1, 0, 0), [(0, 0.0075), (0.007, 0.0075), (0.007, 0.0)], METAL, 6)
    return part


def cord():
    """The handle of the starter. Its origin is where it rests."""
    part = Part()
    tube(part, [(-0.010, 0.0, -0.028), (-0.012, 0.0, 0.0), (-0.010, 0.0, 0.028)], 0.0085, DARK, 10, 12)
    lathe(part, (0.004, 0, 0), (-1, 0, 0), [(0, 0.005), (0.010, 0.005)], DARK, 10)
    return part


def blood():
    """Splashes on the housing, the guard and the bar: a skin 0.4 mm over them."""
    part, rng = Part(), np.random.default_rng(11)

    def drop(c, u, v, n, r):
        c, u, v, n = (np.asarray(k, float) for k in (c, u, v, n))
        t = np.linspace(0, 2 * np.pi, 13)
        r = r * (1 + 0.45 * np.sin(t * 3 + rng.uniform(0, 6)) * rng.uniform(0.3, 1) + 0.25 * np.sin(t * 5))
        rimline = c + np.outer(r * np.cos(t), u) + np.outer(r * np.sin(t) * rng.uniform(1.0, 2.6), v)
        part.grid(np.stack([rimline, np.zeros((13, 3)) + c]), np.zeros((2, 13, 3)) + n, np.zeros((2, 13, 2)) + spot(METAL, np.array(0.2), np.array(0.2)))

    for _ in range(34):
        drop((rng.uniform(-0.060, 0.026), -0.0944 if rng.random() < 0.3 else -0.0676, rng.uniform(-0.250, -0.065)), (1, 0, 0), (0, 0, 1), (0, 1, 0), rng.uniform(0.003, 0.011))
    for _ in range(26):
        drop((-0.0704, rng.uniform(-0.21, -0.105), rng.uniform(-0.268, -0.04)), (0, 0, 1), (0, 1, 0), (-1, 0, 0), rng.uniform(0.003, 0.012))
    for _ in range(18):
        drop((0.0784, rng.uniform(-0.205, -0.115), rng.uniform(-0.29, -0.13)), (0, 0, 1), (0, 1, 0), (1, 0, 0), rng.uniform(0.003, 0.012))
    for _ in range(54):
        side = 1 if rng.random() < 0.5 else -1
        drop((BAR[0] + side * 0.0027, BAR[1] + rng.uniform(-0.024, 0.024), rng.uniform(TO + 0.03, FROM - 0.03)), (0, 1, 0), (0, 0, 1), (side, 0, 0), rng.uniform(0.003, 0.010))
    return part


def main():
    parts = {}
    for role, part, skin in (('body', shell(), 'orange'), ('dark', dark(), 'stock'), ('bar', bar(), 'steel'), ('chain', chain(0.0), 'stock'), ('chain_b', chain(0.5), 'stock'), ('run', strip(), 'stock'), ('blood', blood(), 'gore')):
        parts[role] = {**part.out(), 'skin': skin}
    rest = np.array([-0.092, -0.118, -0.108])
    c = cord()
    c.p = (np.array(c.p) + rest).tolist()
    parts['cord'] = {**c.out(), 'skin': 'stock'}
    rope = Part()
    lathe(rope, (0, 0, 0), (0, 0, 1), [(0, 0.0014), (1.0, 0.0014)], DARK, 6)      # 1 m: the page makes it as long as the pull
    parts['rope'] = {**rope.out(), 'skin': 'black'}
    at = lambda role, p: {'role': role, 'at': [round(float(v), 4) for v in p]}
    places = [at('eye', [0, 0.062, 0.15]), at('sight', [0, 0.062, -0.724]), at('muzzle', [BAR[0], BAR[1], TO]), at('exhaust', [-0.024, -0.151, -0.335]), at('starter', rest)]
    OUT.write_text(json.dumps({'w_chainsaw': {'like': 'w_pkp', 'parts': parts, 'places': places}}, separators=(',', ':')) + '\n')
    print(OUT, OUT.stat().st_size, {k: len(v['i']) // 3 for k, v in parts.items()})


if __name__ == '__main__':
    main()
