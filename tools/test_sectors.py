#!/usr/bin/env python3
"""The tests of tools/sectors.py: python3 tools/test_sectors.py. They need no map; those of the ground need NumPy."""
import copy
import json
import math
import unittest

import sectors as S

try:
    import numpy as np
except ImportError:
    np = None

GOOD = json.loads(S.OUT.read_text(encoding='utf-8'))


class List(unittest.TestCase):
    def broken(self, change, words):
        """A list with one fault: the check names it."""
        data = copy.deepcopy(GOOD)
        change(data, {s['id']: s for s in data['sectors']})
        faults = S.check(data)
        self.assertTrue(any(words in f for f in faults), faults)

    def test_the_list_is_good(self):
        self.assertEqual(S.check(GOOD), [])

    def test_the_list_is_that_of_the_table_in_the_tool(self):
        self.assertEqual([s['id'] for s in GOOD['sectors']], [s[0] for s in S.SECTORS])
        links = {frozenset((s['id'], j)): road for s in GOOD['sectors'] for j, road in s['near']}
        self.assertEqual((len(GOOD['sectors']), len(links), sum(links.values())), (29, 60, 49))

    def test_ground(self):
        def corner(d, r):
            r['tower']['poly'][0][0] += 40
        self.broken(corner, 'gap or lie over each other')

        def both(d, r):
            r['tower']['poly'] = copy.deepcopy(r['manor']['poly'])
        self.broken(both, 'manor lie over each other')

        def without(d, r):      # an outer sector goes: the rest is one closed ground, but the links and the edges are not
            d['sectors'].remove(r['ziedoni'])
        self.broken(without, 'which is no other sector')
        self.broken(lambda d, r: d['edges'].pop(), 'common sides')
        self.broken(lambda d, r: r['home'].update(area=0.3), 'the area or the centre')

    def test_the_middle_is_free(self):
        def hole(d, r):      # nothing lies there: the outer sides are two lines
            d['sectors'].remove(r['tower'])
        self.broken(hole, 'not one closed line')

    def test_links(self):
        self.broken(lambda d, r: r['home']['near'].pop(), 'not the same from both sides')

        def road(d, r):
            r['home']['near'][0][1] = False
        self.broken(road, 'not the same from both sides')

        def far(d, r):
            r['home']['near'].append(['lielaa', True])
            r['lielaa']['near'].append(['home', True])
        self.broken(far, 'a link without a common border')

        def cut(d, r):
            for a, b in (('darza', 'strad'), ('strad', 'darza')):
                r[a]['near'] = [n for n in r[a]['near'] if n[0] != b]
        self.broken(cut, 'a long border without a link')

        def alone(d, r):
            for a, _ in r['ziedoni']['near']:
                r[a]['near'] = [n for n in r[a]['near'] if n[0] != 'ziedoni']
            r['ziedoni']['near'] = []
        self.broken(alone, "no way from Home to ['ziedoni']")

    def test_rows(self):
        self.broken(lambda d, r: r['tower'].update(id='home'), 'the same id')
        self.broken(lambda d, r: r['tower'].update(ring=0), 'exactly one Home')
        self.broken(lambda d, r: d.update(sectors=d['sectors'][:20]), '20 sectors')
        self.broken(lambda d, r: r['tower']['name'].pop(), 'names')
        self.broken(lambda d, r: r['tower'].update(name=r['manor']['name']), 'names')
        self.broken(lambda d, r: r['tower'].update(level=3), 'the level')
        self.broken(lambda d, r: r['birk'].update(ring=1), 'the ring')
        self.broken(lambda d, r: r['home'].update(gate=True), 'does not touch the fence')
        self.broken(lambda d, r: r['lake'].update(gate=False), 'gates')
        self.broken(lambda d, r: r['sidings'].pop('stand'), 'the place of the gift')
        self.broken(lambda d, r: d['m1'].__setitem__(-1, 'lake'), 'do not hang together')
        self.broken(lambda d, r: d.update(m1=d['m1'][:3]), '5 to 11')

    def test_places(self):
        self.broken(lambda d, r: r['tower']['sp'].update(p=r['manor']['sp']['p']), 'the strongpoint is not in the sector')
        self.broken(lambda d, r: r['tower']['sp'].update(yaw=r['tower']['sp']['yaw'] + math.pi), 'does not look')
        self.broken(lambda d, r: r['tower']['breach'].pop(), '1 breach places')
        self.broken(lambda d, r: r['tower']['breach'][0].update(p=r['tower']['sp']['p']), '0 m from the strongpoint')
        self.broken(lambda d, r: r['tower']['breach'][0].update(p=r['tower']['breach'][1]['p']), 'nearer than 60 m')
        self.broken(lambda d, r: r['tower']['breach'][0]['spots'].pop(), '7 spots')

        def close(d, r):
            spots = r['tower']['breach'][0]['spots']
            spots[1] = [spots[0][0] + 1, *spots[0][1:]]
        self.broken(close, 'nearer than 3 m')

        def slab(d, r):
            r['tower']['breach'][0]['spots'][0][3] = 4
        self.broken(slab, 'not on soft ground')

    def test_each_point_belongs_to_the_nearest_seed(self):
        """`sector_at` of the server and the polygons of the map say the same."""
        seeds, n = {s['id']: s['seed'] for s in GOOD['sectors']}, 0
        for x in range(-3900, 2700, 90):
            for z in range(-1950, 2850, 90):
                of = [s['id'] for s in GOOD['sectors'] if S.inside(s['poly'], x + 0.37, z + 0.37)]
                self.assertLessEqual(len(of), 1)
                if of:
                    n += 1
                    self.assertEqual(of[0], S.nearest(seeds, x + 0.37, z + 0.37))
        self.assertGreater(n, 1800)


@unittest.skipUnless(np, 'NumPy is not here')
class Places(unittest.TestCase):
    """The limits on made ground of 200 x 200 m: the middle is at 0, 0."""

    def ground(self, height=lambda x, z: 0 * x, kind=0, what=None, **more):
        n = 400
        at = (np.arange(n) + 0.5) * S.CELL - 100
        x, z = np.meshgrid(at, at)
        bits = np.zeros((n, n), 'u1')
        for test, bit in what or []:
            bits[test(x, z)] |= bit
        ring = [(-100, -100), (100, -100), (100, 100), (-100, 100)]
        return S.Ground(-100, -100, np.asarray(height(x, z), 'f4'), np.full((n, n), kind, 'u1'), bits, ring, **more)

    def test_a_level_field_is_good(self):
        g = self.ground()
        self.assertEqual(g.pad_faults((0, 0)), [])
        got = S.breaches(g, (0, 0), 3, [0.0])
        self.assertEqual(len(got), 3)
        for i, (p, spots, seen) in enumerate(got):
            self.assertTrue(S.BREACH[0] <= math.dist(p, (0, 0)) <= S.BREACH[1] and seen)
            self.assertTrue(all(math.dist(p, q[0]) >= S.APART for q in got[:i]))
            self.assertEqual(len(spots), S.SPOTS)
            self.assertTrue(all(math.dist(a, b) >= S.SPOT_GAP for k, a in enumerate(spots) for b in spots[:k]))

    def test_slope_of_a_strongpoint(self):
        self.assertEqual(self.ground(lambda x, z: 0.09 * x).pad_faults((0, 0)), [])
        for tilt in (lambda x, z: 0.101 * x, lambda x, z: 0.072 * (x + z)):
            self.assertIn('slope', ' '.join(self.ground(tilt).pad_faults((0, 0))))
        self.assertIn('hole', ' '.join(self.ground(lambda x, z: np.where(x > 8, np.nan, 0)).pad_faults((0, 0))))
        self.assertIn('uneven', ' '.join(self.ground(lambda x, z: np.where(np.hypot(x, z) < 2, -0.8, 0)).pad_faults((0, 0))))

    def test_house_and_water_at_a_strongpoint(self):
        house = lambda x: [(x, -20), (x + 10, -20), (x + 10, 20), (x, 20)]
        self.assertEqual(self.ground(houses=[house(10)]).pad_faults((0, 0)), [])
        self.assertIn('a house', ' '.join(self.ground(houses=[house(8.5)]).pad_faults((0, 0))))
        self.assertEqual(self.ground(waters=[house(10)]).pad_faults((0, 0)), [])
        self.assertIn('water', ' '.join(self.ground(waters=[house(8.5)]).pad_faults((0, 0))))
        self.assertIn('water', ' '.join(self.ground(waters=[house(-5)]).pad_faults((0, 0))))
        self.assertIn('a tree', ' '.join(self.ground(what=[(lambda x, z: np.hypot(x - 5, z) < 0.5, S.POLE)]).pad_faults((0, 0))))

    def test_where_a_burrow_can_open(self):
        legal = lambda **k: bool(self.ground(**k).legal[self.ground().cell((0.25, 0.25))])
        self.assertTrue(legal())
        self.assertTrue(legal(kind=6))
        self.assertFalse(legal(kind=4))
        self.assertFalse(legal(height=lambda x, z: 0.4 * x))
        self.assertTrue(legal(height=lambda x, z: 0.3 * x))
        for bit, limit in ((S.WALL, 2.5), (S.POLE, 1.5), (S.WATER, 4.0)):
            beside = lambda d: [(lambda x, z: x > d, bit)]
            self.assertFalse(legal(what=beside(limit - 0.1)))
            self.assertTrue(legal(what=beside(limit + 1)))
        for side, good in ((0, False), (S.SLEEPER + 1, False), (S.SLEEPER + S.SPOT_RAIL + 1, True)):      # not between the rails, nor on the ends of the sleepers
            self.assertEqual(legal(rails=[[(-50, side), (50, side)]]), good)

    def test_the_dead_leap_over_a_fence_and_a_player_needs_its_gate(self):
        round_ = lambda x, z: (np.hypot(x, z) > 20) & (np.hypot(x, z) < 22)
        gate = lambda x, z: round_(x, z) & (x > 0) & (np.abs(z) < 2)
        shut = self.ground(what=[(round_, S.WALL)])
        self.assertLess(shut.ways((0, 0))[shut.cell((60, 0))], math.inf)
        self.assertEqual(S.breaches(shut, (0, 0), 2, [0.0]), [])
        self.assertEqual(len(S.breaches(self.ground(what=[(round_, S.WALL), (gate, S.GATE)]), (0, 0), 2, [0.0])), 2)
        self.assertEqual(S.breaches(self.ground(what=[(round_, S.WALL | S.HIGH)]), (0, 0), 2, [0.0]), [])

    def test_no_breach_place_near_a_road_or_on_stone(self):
        roads = [([(-100, 60), (100, 60)], 4.5)]
        for p, _, _ in S.breaches(self.ground(roads=roads), (0, 0), 3, [math.pi / 2]):
            self.assertGreaterEqual(abs(p[1] - 60), 4.5 + S.BREACH_ROAD)
        self.assertEqual(S.breaches(self.ground(kind=4), (0, 0), 2, [0.0]), [])


if __name__ == '__main__':
    unittest.main()
