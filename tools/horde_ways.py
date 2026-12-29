#!/usr/bin/env python3
"""Writes data/horde.json of the server: where the dead of a held sector stand and wander (issue #185), from the map of the game.

  TILES=<local copy of all tiles> python3 tools/horde_ways.py <data/horde.json of the server>

It needs what tools/sectors.py needs, and it uses the same ground (tools/sector_ground.mjs): one window for each tile, in build/sectors/.
How many there are: `horde` in data/war.json. `per_ha` = [[up to so many m to the nearest hole, zombies for each hectare], ...] x `level` of the sector, `group` = the
smallest and the largest group in the same rows.

The file: { v, ways: [[x, z, y, x, z, y, group], ...] }: the two ends of a way of up to 26 m that a zombie can walk without a wall, a tree, a fence, water
or a steep slope; the same end twice = no room, it stands. x and z in 0.1 m, y in 0.01 m. A group
has one number, its ways are side by side, and one follows the other in the list. Home has none, and the ground beside a strongpoint has none.
"""
import json
import math
import os
import sys
from pathlib import Path

import numpy as np

import sectors as S

SEED = 185
PATCH = 16                           # cells: 8 m, so many come by chance in each patch of this size
SIDE = 1.2                           # m to a wall and a tree: the way bends by up to 0.5 m
WATER, STEEP, UNEVEN = 2.5, 0.6, 0.35
LONG, SHORT = (10.0, 26.0), 6.0      # m: the wished length, the shortest way
TURNS = 14
CLEAR = 15.0                         # m round a strongpoint
BESIDE = (1.6, 4.5)                  # m from the first one of a group to the others


def main(args):
    rules = json.loads((S.ROOT / 'data/war.json').read_text(encoding='utf-8'))['horde']
    row = lambda far: next(i for i, (most, _) in enumerate(rules['per_ha']) if most is None or far <= most)
    meta = json.loads((S.ROOT / 'models/town_meta.json').read_text(encoding='utf-8'))
    pairs = lambda l: [(l[i] / 10, l[i + 1] / 10) for i in range(0, len(l), 2)]
    fence = [tuple(p) for p in meta['polygon']]
    houses, waters = [pairs(h['p']) for h in meta['houses'] if not h.get('gone')], [pairs(r) for w in meta['water'] for r in w['rings'] if len(r) >= 6]
    list_ = json.loads(S.OUT.read_text(encoding='utf-8'))['sectors']
    seeds, levels = {s['id']: s['seed'] for s in list_}, {s['id']: s['level'] for s in list_}
    holes = np.array([b['p'] for s in list_ if s['ring'] for b in s['breach']])[:, [0, 2]]
    points = np.array([s['sp']['p'] for s in list_])[:, [0, 2]]
    size = meta['tiles']['size']
    n = int(size / S.CELL)
    windows = [{'id': f'tile_{i}_{j}', 'x0': meta['tiles']['x0'] + size * i, 'z0': meta['tiles']['z0'] + size * j, 'n': n} for i, j in meta['tiles']['built']]
    out = S.grid_of(windows, os.environ.get('TILES'))
    rng, ways, still, empty, groups = np.random.default_rng(SEED), [], 0, 0, 0
    for w in windows:
        raw = (out / f'{w["id"]}.bin').read_bytes()
        part = lambda a, b, t: np.frombuffer(raw[a * n * n:b * n * n], t).reshape(n, n).copy()
        touch = lambda ring: min(p[0] for p in ring) < w['x0'] + size and max(p[0] for p in ring) > w['x0'] and min(p[1] for p in ring) < w['z0'] + size and max(p[1] for p in ring) > w['z0']
        g = S.Ground(w['x0'], w['z0'], part(0, 4, '<f4'), part(4, 5, 'u1'), part(5, 6, 'u1'), fence, [r for r in houses if touch(r)], [r for r in waters if touch(r)])
        mine = np.zeros(g.h.shape, bool)
        g.fill(mine, fence)
        ok = mine & ~g.none & (g.to_wall >= SIDE) & (g.to_pole >= SIDE) & (g.to_water >= WATER) & (g.rise < STEEP)
        edge = int(SIDE / S.CELL) + 1      # what stands behind the edge of the tile is not in this window
        ok[:edge] = ok[-edge:] = ok[:, :edge] = ok[:, -edge:] = False
        for k in range(0, n, PATCH):
            for i in range(0, n, PATCH):
                at = w['x0'] + (i + PATCH / 2) * S.CELL, w['z0'] + (k + PATCH / 2) * S.CELL
                here, id_ = row(np.hypot(*(holes - at).T).min()), S.nearest(seeds, *at)
                least, most = rules['group'][here]
                many = rules['per_ha'][here][1] * rules['level'][levels[id_] - 1] * (PATCH * S.CELL) ** 2 / 1e4 / ((least + most) / 2)
                for _ in range(int(many + rng.random())):
                    kk, ii = np.nonzero(ok[k:k + PATCH, i:i + PATCH])
                    if not len(kk):
                        empty += 1
                        break
                    c = rng.integers(len(kk))
                    a = (float(g.x[0, i + ii[c]]), float(g.z[k + kk[c], 0]))
                    if S.nearest(seeds, *a) == 'home' or np.hypot(*(points - a).T).min() < CLEAR:
                        continue
                    b, to = way(g, ok, a, rng), []
                    for one in beside(g, ok, a, int(rng.integers(least, most + 1)), rng):
                        # all go to the same place, each one on its own line
                        end = (b[0] + (one[0] - a[0]) * 0.8, b[1] + (one[1] - a[1]) * 0.8)
                        to.append((one, b if one == a else end if clear(g, ok, one, end) else way(g, ok, one, rng)))
                    for one, end in to:
                        if S.nearest(seeds, round(one[0] * 10) / 10, round(one[1] * 10) / 10) == 'home':
                            continue      # the others of a group stand beside the first one, also over the border
                        still += one == end
                        ways.append([v for p in (one, end) for v in (round(p[0] * 10), round(p[1] * 10), round(g.y(p) * 100))] + [groups])
                    groups += 1
    text = '{"v":1,"ways":[\n' + ',\n'.join(json.dumps(w, separators=(',', ':')) for w in ways) + '\n]}\n'
    Path(args[0]).write_text(text, encoding='utf-8')
    print(f'{len(ways)} ways, {groups} groups, {still} of them without room, {empty} patches without ground, {len(text)} bytes')
    return 0


def beside(g, ok, a, n, rng):
    """Up to `n` places round `a`, the first one is `a`."""
    out = [a]
    for _ in range(12 * n):
        if len(out) >= n:
            break
        turn, far = rng.random() * math.tau, rng.uniform(*BESIDE)
        p = (a[0] + far * math.cos(turn), a[1] + far * math.sin(turn))
        k, i = g.cell(p)
        if 0 <= k < g.n and 0 <= i < g.n and ok[k, i] and clear(g, ok, a, p) and all(math.dist(p, q) >= 1.2 for q in out):
            out.append(p)
    return out


def clear(g, ok, a, b):
    """One can walk straight from `a` to `b`."""
    far = math.dist(a, b)
    if far < 1e-6:
        return True
    t = np.linspace(0, 1, max(2, int(far / S.CELL * 2)))
    k, i = ((a[1] + t * (b[1] - a[1]) - g.z0) / S.CELL).astype(int), ((a[0] + t * (b[0] - a[0]) - g.x0) / S.CELL).astype(int)
    if k.min() < 0 or i.min() < 0 or k.max() >= g.n or i.max() >= g.n or not ok[k, i].all():
        return False
    y = g.h[k, i]
    return bool(np.abs(y - np.linspace(y[0], y[-1], len(y))).max() <= UNEVEN)


def way(g, ok, a, rng):
    """The other end of a way from `a`: the longest one of some tries."""
    best, most = a, SHORT
    for turn in rng.random(TURNS) * math.tau:
        far = rng.uniform(*LONG)
        t = np.arange(0, far + S.CELL / 2, S.CELL / 2)
        k, i = ((a[1] + t * math.sin(turn) - g.z0) / S.CELL).astype(int), ((a[0] + t * math.cos(turn) - g.x0) / S.CELL).astype(int)
        free = (k >= 0) & (i >= 0) & (k < g.n) & (i < g.n)
        free[free] = ok[k[free], i[free]]
        m = len(t) if free.all() else int(np.argmin(free))
        if m < 2 or t[m - 1] <= most:
            continue
        y = g.h[k[:m], i[:m]]
        if np.abs(y - np.linspace(y[0], y[-1], m)).max() <= UNEVEN:
            best, most = (a[0] + float(t[m - 1]) * math.cos(turn), a[1] + float(t[m - 1]) * math.sin(turn)), float(t[m - 1])
    return best if math.isfinite(g.y(best)) else a


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
