"""Tests of tools/war_sim.py: python3 -m unittest discover -s tools -p 'test_*.py'"""
import json
import unittest

import war_sim
from war_sim import (ACCEPTED, CAMPAIGN, HOUR, NIGHT, PLAYERS, PROPOSAL, STEP, Rng, Row, Rules, VARIANTS, War, fight_step, full_guns, load_rules, lose, make_war, night_state, run_campaign, run_empty, set_free,
                     start_state, turret_step)

RULES = load_rules()
FOUR = {"defence": 100, "guns": 2, "spare": 2, "few": 4}
MIXED = ["mg", "broom", "mg", "broom"]


def sector(a, d, kinds=(), spare=0):
    row = Row()
    row.st, row.A = "assault", a
    row.people = min(60.0, d) if d != 50 else 30.0
    row.wall = d - row.people
    row.turrets = full_guns(RULES, kinds, spare)
    return row


def fight(a, d, kinds=(), spare=0):
    row = sector(a, d, kinds, spare)
    while (end := fight_step(RULES, row)) is None:
        pass
    return end, row


def war(variant="current", free=14, seed=1):
    w = War(RULES, seed, variant if isinstance(variant, dict) else VARIANTS[variant])
    set_free(w, RULES.by_distance[:free])
    return w


def sid(name):
    return RULES.index[name]


class Data(unittest.TestCase):
    def test_links_go_both_ways_and_join_all_sectors(self):
        self.assertEqual(RULES.n, 29)
        for i, near in enumerate(RULES.near):
            for k in near:
                self.assertIn(i, RULES.near[k])
        self.assertEqual(len(war(free=29).routes()), 29)


class Fight(unittest.TestCase):
    def test_table_of_106_without_turrets(self):
        for a, d, end, defence, left, minutes in ((32, 50, "held", 32, None, 4), (60, 50, "lost", None, 25, 7), (80, 50, "lost", None, 51, 4),
                                                  (60, 70, "held", 25, None, 6), (80, 80, "held", None, None, 12)):
            with self.subTest(a=a, d=d):
                got, row = fight(a, d)
                self.assertEqual(got, end)
                self.assertAlmostEqual(row.steps * STEP / 60, minutes, delta=1)
                if defence:
                    self.assertAlmostEqual(row.D, defence, delta=1)
                if left:
                    self.assertAlmostEqual(min(60, max(25, row.A)), left, delta=1)

    def test_table_of_144(self):
        held, lost = "held", "lost"
        for kinds, spare, d, want in (((), 0, 50, (held, held, lost, lost)), (["mg"], 0, 50, (held, held, lost, lost)),
                                      (["broom"], 0, 50, (held, held, held, lost)), (["mg", "broom"], 0, 50, (held, held, held, lost)),
                                      (MIXED, 0, 50, (held, held, held, lost)), (MIXED, 2, 50, (held, held, held, held)),
                                      (MIXED, 0, 0, (held, lost, lost, lost)), (MIXED, 2, 0, (held, held, lost, lost))):
            with self.subTest(kinds=kinds, spare=spare, d=d):
                self.assertEqual(tuple(fight(a, d, kinds, spare)[0] for a in (32, 45, 60, 80)), want)

    def test_full_machine_gun_takes_its_box(self):
        row, used = sector(1000, 50, ["mg"]), {}
        taken = 0.0
        for _ in range(4):
            row.turrets[0][3] = 400.0
            taken += turret_step(RULES, row, 1000, used)
        self.assertEqual(used, {"mg": 150})
        self.assertAlmostEqual(taken, 5.6, delta=0.2)

    def test_sector_with_a_dead_squad_waits_for_its_last_turret(self):
        row = sector(60, 0, ["broom"])
        self.assertIsNone(fight_step(RULES, row))
        row.turrets[0][1] = 0
        self.assertEqual(fight_step(RULES, row), "lost")

    def test_loss_goes_to_the_wall_first(self):
        row = sector(0, 100)
        lose(RULES, row, 41)
        self.assertAlmostEqual(row.wall, 14)
        self.assertAlmostEqual(row.people, 45)


class Night(unittest.TestCase):
    def test_the_weak_neighbour_comes_with_the_first_step(self):
        i, k = sid("sidings"), sid("strad")
        for lost, away, again, want in ((True, 2, None, 25), (True, 1.9, None, 60), (False, 9, None, 60), (True, 7, 1, 60), (True, 9, 0, 25)):
            with self.subTest(lost=lost, away=away, again=again):
                w = war(PROPOSAL | NIGHT)
                for t, n in ((HOUR, k), (2 * HOUR, i)) if lost else ():
                    w.t = t
                    w.rows[n].A = 60.0
                    w._lose(n, w.rows[n], None)
                w.t = 20 * HOUR
                for n in (i, k):
                    w.rows[n].st, w.rows[n].S = "held", 60.0
                w.changed()
                w.seen, w.weak_at = w.t - int(away * HOUR), None if again is None else int((11.9 + again) * HOUR)
                w._presence(1)
                self.assertEqual((w.rows[i].S, w.rows[k].S), (want, 60))   # the place that fell last

    def test_a_beaten_attack_on_a_cut_place_still_leaves_20_points(self):
        w = war(PROPOSAL | NIGHT)
        i = sid("sidings")
        for name in ("manor", "tirgonu", "brick"):
            w.rows[sid(name)].st = "held"
        w.changed()
        self.assertNotIn(i, w.routes())
        w.rows[i].st, w.rows[i].people, w.rows[i].wall = "assault", 5.0, 0.0
        w._calm(w.rows[i])
        self.assertEqual(w.rows[i].D, 20)


class Bosses(unittest.TestCase):
    def test_the_load_of_the_table(self):
        from war_sim import BOSSES, boss_load
        for rows in BOSSES.values():
            self.assertEqual([sum(r) for r in rows], [100, 100])
            self.assertEqual(rows[0][3], 0)                  # one player never meets three
        self.assertAlmostEqual(boss_load(1, 1), 0.2)
        self.assertAlmostEqual(boss_load(5, 4), 0.4 + 0.4 * 1.44 + 0.2 * 1.8 - 1)


class Squads(unittest.TestCase):
    def test_table_of_131(self):
        """The rows of the server: people, walls, attackers, the defence without the rule, with 900 rounds (None = lost)."""
        for people, wall, a, free, rounds in ((30, 30, 40, 37, 35), (30, 30, 50, 24, 20), (30, 30, 60, 20, None), (60, 40, 80, 44, 26), (60, 40, 100, 20, None)):
            for ammo, want in ((None, free), (900, rounds)):
                with self.subTest(people=people, a=a, ammo=ammo):
                    w = war(PROPOSAL)
                    row = w.rows[sid("strad")]
                    row.st, row.A, row.people, row.wall, row.ammo = "assault", float(a), float(people), float(wall), ammo
                    while row.st == "assault":
                        w._fight(sid("strad"), row, 0)
                    self.assertEqual(round(row.D) if row.st == "free" else None, want)

    def test_only_a_quiet_step_brings_rounds(self):
        w = war(PROPOSAL)
        w.last, w.away = 0, False                            # nothing attacks
        quiet, fight = w.rows[sid("strad")], w.rows[sid("sidings")]
        quiet.ammo, fight.ammo, fight.st, fight.A = 100, 100, "threatened", 50.0
        w.step()
        self.assertEqual((quiet.ammo, fight.ammo), (120, 100))
        quiet.ammo = 1490
        w.step()
        self.assertEqual(quiet.ammo, 1500)


class Front(unittest.TestCase):
    def test_growth_without_players(self):
        w = war()
        home, other = w.rows[sid("home")], w.rows[sid("tower")]   # nothing attacks them on an empty server
        home.people, home.wall, other.people, other.wall = 60.0, 30.0, 20.0, 0.0
        for _ in range(48 * HOUR // STEP):
            w.step()
        self.assertAlmostEqual(home.D, 90)
        self.assertAlmostEqual(other.D, 50)

    def test_no_neighbours_fight_and_the_floor_holds(self):
        for seed in range(5):
            w = war(free=29, seed=seed)
            for _ in range(48 * HOUR // STEP):
                w.step()
                fights = [i for i, r in enumerate(w.rows) if r.fight]
                self.assertLessEqual(len(fights), 1)
                self.assertGreaterEqual(w.free_count(), 6)
            w = War(RULES, seed)
            start_state(w)
            w.evening(8, 12 * HOUR)
            for _ in range(12 * HOUR // STEP):
                w.step(8)
                fights = [i for i, r in enumerate(w.rows) if r.fight]
                self.assertFalse([1 for i in fights for k in RULES.near[i] if k in fights])

    def test_attack_ends_when_its_base_is_free(self):
        w = war()
        row = w.rows[sid("sidings")]
        row.st, row.A, row.source = "threatened", 60.0, sid("birk")
        w._free(sid("birk"), 60.0, 20.0)
        self.assertEqual((row.st, row.A), ("free", 0.0))

    def test_last_stand_needs_a_player(self):
        for players, stands in ((0, 0), (1, 1)):
            w = war(free=1)
            for _ in range(20 * 60 // STEP):
                w.step(players)
                if w.stands:
                    break
            self.assertEqual(w.stands, stands)

    def test_short_visits_do_not_move_the_grace(self):
        # ten joins of 60 s in one night (#113)
        alone, visited = war(), war()
        for w in (alone, visited):
            w.last, w.away = 0, False
        for t in range(0, 8 * HOUR, STEP):
            alone.step()
            visited.step(1 if t % (48 * 60) >= 47 * 60 else 0)
        self.assertEqual(visited.last, 0)
        self.assertGreater(visited.assaults, 0)
        self.assertAlmostEqual(visited.assaults, alone.assaults, delta=1)

    def test_no_order_in_the_first_minutes_after_the_return(self):
        for seed in range(10):
            w = war(seed=seed)
            for _ in range(5 * HOUR // STEP):
                w.step()
            before = w.assaults
            for _ in range(300 // STEP):
                w.step(1)
            self.assertEqual(w.assaults, before)


class Seed(unittest.TestCase):
    def test_generator_is_splitmix64(self):
        rng = Rng(0)
        self.assertEqual([rng.next(), rng.next()], [0xE220A8397B1DCDAF, 0x6E789E6AA1B965F4])

    def test_same_seed_gives_the_same_result(self):
        args = (VARIANTS["both"], 4, [[0, 3]], 3)
        self.assertEqual(run_campaign(RULES, 7, *args), run_campaign(RULES, 7, *args))
        self.assertNotEqual(run_campaign(RULES, 7, *args), run_campaign(RULES, 8, *args))
        self.assertEqual(run_empty(RULES, 7, {}, FOUR, [24]), run_empty(RULES, 7, {}, FOUR, [24]))

    def test_restart_changes_nothing(self):
        """The state goes to text and back at each hour, and in fights and attempts too."""
        for variant in (*VARIANTS.values(), {"levels": True, "clock": True, "routes": True}, PROPOSAL, PROPOSAL | NIGHT, CAMPAIGN):
            whole, cut = make_war(RULES, 3, variant), make_war(RULES, 3, variant)
            seen = set()
            for w in (whole, cut):
                start_state(w)
            for t in range(0, 30 * HOUR, STEP):
                players = 4 if t % (24 * HOUR) < 3 * HOUR else 0
                for w in (whole, cut):
                    if t % (24 * HOUR) == 0:
                        w.evening(4, 3 * HOUR)
                    elif t % (24 * HOUR) == 3 * HOUR:
                        w.leave()
                    w.step(players)
                states = frozenset(r.st for r in cut.rows)
                if t % HOUR == 0 or states not in seen:
                    seen.add(states)
                    cut = type(cut).restore(RULES, cut.save())
            self.assertIn("assault", set().union(*seen))
            self.assertIn("contested", set().union(*seen))
            self.assertEqual(whole.save(), cut.save())


class Levels(unittest.TestCase):
    def end(self, level, a, d=50, variant="levels", name="sidings"):
        w = war(variant)
        i = sid(name)
        row = w.rows[i]
        row.people, row.wall, row.level, row.A = 30.0, d - 30.0, level, a
        w._begin(i, row)
        row.A = a
        while row.st == "assault":
            w._fight(i, row, 0)
        return w, row

    def test_defeat_takes_one_level_or_the_sector(self):
        for level, state, after in ((1, "held", 0), (2, "held", 0), (3, "free", 2), (4, "free", 3)):
            with self.subTest(level=level):
                w, row = self.end(level, 90.0)
                self.assertEqual((row.st, row.level, row.wins), (state, after, 0))
                self.assertEqual(len(w.losses), state == "held")
                if state == "free":
                    self.assertAlmostEqual(row.D, 20)
                    self.assertGreater(row.calm, w.t)
        self.assertEqual(self.end(4, 90.0, variant="current")[1].st, "held")

    def test_two_wins_with_a_route_give_level_3(self):
        w = war("levels")
        i = sid("sidings")
        row = w.rows[i]
        for k, want in ((1, (2, 1)), (2, (3, 0))):
            row.people, row.wall, row.A = 30.0, 20.0, 20.0
            w._begin(i, row)
            row.A = 20.0
            while row.st == "assault":
                w._fight(i, row, 0)
            self.assertEqual((row.level, row.wins), want)

    def test_no_win_counts_without_a_route(self):
        w = war("levels")
        i = sid("sidings")
        for name in ("manor", "tirgonu", "transporta", "birk"):
            w.rows[sid(name)].st = "held"
        w.changed()
        row = w.rows[i]
        row.people, row.wall, row.A = 30.0, 20.0, 20.0
        w._begin(i, row)
        row.A = 20.0
        while row.st == "assault":
            w._fight(i, row, 0)
        self.assertEqual((row.st, row.level, row.wins), ("free", 2, 0))


class Clock(unittest.TestCase):
    def test_rate_by_the_hour_of_the_absence(self):
        w = war("clock")
        w.last = 0
        for hour, rate in ((0, 1.0), (5.99, 1.0), (6, 0.6), (12, 0.3), (24, 0.15), (72, 0.15)):
            w.t = hour * HOUR
            self.assertEqual(w._rate(), rate)
        w.variant = {}
        self.assertEqual(w._rate(), 1.0)


class Routes(unittest.TestCase):
    def cut(self, *names):
        w = war({"routes": True})
        for name in names:
            w.rows[sid(name)].st = "held"
        w.changed()
        return w, w.rows[sid("sidings")]

    def quiet(self, w, hours=1):
        w.last, w.away = 0, False      # the ten minutes and the grace: nothing attacks
        for _ in range(int(hours * HOUR) // STEP):
            w.step()

    def test_one_open_route_is_enough(self):
        w, row = self.cut("manor")     # tirgonu and the brick works still reach Home
        self.assertIn(sid("sidings"), w.routes())
        row.people = row.wall = 0.0
        self.quiet(w)
        self.assertAlmostEqual(row.D, 15)

    def test_no_route_stops_people_and_halves_the_repair(self):
        for people, wall, after in ((0.0, 0.0, 0.0), (30.0, 0.0, 7.5)):
            w, row = self.cut("manor", "tirgonu")
            self.assertNotIn(sid("sidings"), w.routes())
            row.people, row.wall = people, wall
            self.quiet(w)
            self.assertAlmostEqual(row.D, people + after)
        row.turrets = full_guns(RULES, ["broom"], 0)
        self.assertAlmostEqual(turret_step(RULES, row, 40), 1.83)

    def test_one_delivery_uses_one_box(self):
        w, row = self.cut()
        i = sid("sidings")
        w.stock, row.turrets = 3, full_guns(RULES, ["broom", "mg"], 0)
        w._deliver(i, row)
        self.assertEqual((w.stock, w.sent_boxes, [g[2] for g in row.turrets]), (2, 1, [1, 0]))
        w.rows[sid("manor")].st = w.rows[sid("tirgonu")].st = "held"
        w.changed()
        w._deliver(i, row)             # no road: nothing goes out, and nothing comes later for it
        w.rows[sid("manor")].st = "free"
        w.changed()
        self.assertEqual((w.stock, w.sent_boxes), (2, 1))
        w._deliver(i, row)
        self.assertEqual((w.stock, w.sent_boxes), (1, 2))


class Proposal(unittest.TestCase):
    def kept(self, hours, *held):
        w = war(PROPOSAL)
        for name in held:
            w.rows[sid(name)].st = "held"
        w.changed()
        w.t = int(hours * HOUR)
        for row in w.rows:
            row.kept = w.t if row.free else 0
        w._keep()
        return w

    def test_a_place_is_safe_after_20_hours_with_a_road_to_safe_land(self):
        self.assertFalse(self.kept(19.9).rows[sid("sidings")].safe)
        w = self.kept(20)
        self.assertTrue(w.rows[sid("sidings")].safe)
        self.assertTrue(w.rows[sid("transporta")].safe)     # its road goes over the sidings
        w = self.kept(20, "manor", "tirgonu")
        self.assertFalse(w.rows[sid("sidings")].safe)       # no road
        self.assertFalse(w.rows[sid("transporta")].safe)

    def test_a_place_without_its_road_is_not_safe_and_its_time_stands_still(self):
        w = self.kept(20)
        i, middle = sid("sidings"), sid("manor")
        w.last, w.away = w.t, False                          # nothing attacks
        for k in (middle, sid("tirgonu")):
            w._lose(k, w.rows[k], None)
        w._keep()
        cut = [k for k in range(RULES.n) if w.rows[k].free and k not in w.routes()]
        self.assertIn(i, cut)
        self.assertFalse(any(w.rows[k].safe for k in cut))
        w.step()
        self.assertEqual(w.rows[i].kept, 20 * HOUR)
        w._free(middle, 60.0, 20.0)
        w._keep()
        self.assertTrue(w.rows[i].safe)                      # the free road is enough
        self.assertFalse(w.rows[middle].safe)

    def test_a_fight_stops_the_time_of_a_place(self):
        w = self.kept(10)
        row = w.rows[sid("strad")]
        row.st, row.A = "threatened", 50.0
        w.step()
        self.assertEqual(row.kept, 10 * HOUR)

    def test_the_horde_leaves_safe_land_alone_only_while_nobody_plays(self):
        w = self.kept(20)
        self.assertIsNone(w._target(False))
        self.assertIsNotNone(w._target(True))
        w.rows[sid("strad")].safe = False
        self.assertEqual(w._target(False)[0], sid("strad"))

    def test_a_lost_place_is_not_safe_when_it_is_free_again(self):
        w = self.kept(20)
        i = sid("strad")
        w._lose(i, w.rows[i], None)
        w._free(i, 60.0, 20.0)
        w._keep()
        self.assertFalse(w.rows[i].safe)

    def test_safe_land_does_not_make_the_horde_faster(self):
        w, other = self.kept(0), self.kept(20)
        self.assertGreater(other._gap(2), w._gap(2) * 1.5)

    def test_the_night_follows_the_largest_group_of_three_days(self):
        w = war(PROPOSAL)
        w.t = 100 * HOUR
        w.groups = [[10 * HOUR, 8], [50 * HOUR, 4], [98 * HOUR, 1]]
        self.assertEqual(w.group(), 4)
        w.groups = [[10 * HOUR, 2]]                          # nobody for days: the last group counts
        self.assertEqual(w.group(), 2)

    def test_a_group_counts_after_10_min_together(self):
        for minutes, group in ((9, 2), (11, 8)):
            w = war(PROPOSAL)
            w.groups = [[0, 2]]
            for _ in range(minutes * 60 // STEP):
                w.step(8)
            self.assertEqual(w.group(), group)

    def test_a_short_visit_does_not_end_the_absence(self):
        for minutes, last in ((29, 0), (31, 131 * 60)):
            w = war(PROPOSAL)
            w.last, w.away, w.t = 0, True, 100 * 60
            for _ in range(minutes * 60 // STEP):
                w.step(1)
            self.assertEqual(w.last, last - STEP if last else 0)
        for _ in range(600 // STEP):
            w.step()
        self.assertEqual((w.away, w.grace_s), (True, 31 * 60))   # the grace is as long as the visit

    def test_each_clock_stands_still_while_the_other_runs(self):
        w = war(PROPOSAL)
        w.last, w.away, w.empty_gap, w.wait, w.day_wait = 0, True, True, 500 * 60.0, 90 * 60.0
        for minute in range(60):                             # 6 min of play each 20 min
            for _ in range(60 // STEP):
                w.step(1 if minute % 20 < 6 else 0)
        self.assertEqual((w.day_wait, w.wait), (72 * 60, 458 * 60))
        self.assertEqual(w.assaults, 0)

    def test_a_pause_below_10_min_is_a_part_of_the_visit(self):
        for play, each in ((1, 9), (5, 6)):                  # a login of 1 min each 9 min, and a new login each 6 min
            with self.subTest(play=play, each=each):
                w = war(PROPOSAL)
                w.last, w.away, w.day_wait = 0, False, 20 * 60.0
                for t in range(0, 30 * 60, STEP):
                    w.step(1 if t % (each * 60) < play * 60 else 0)
                self.assertFalse(w.away)
                self.assertEqual(w.met_there, 1)

    def test_a_squad_leaves_an_attempt_only_for_a_place_that_falls(self):
        for answer, attack, left, task in ((True, 90.0, 600, "defend"), (True, 20.0, 600, "free"), (True, 90.0, 200, "free"), (False, 90.0, 600, "free")):
            with self.subTest(answer=answer, attack=attack, left=left):
                w = War(RULES, 1, PROPOSAL, answer=answer)
                set_free(w, RULES.by_distance[:14])
                w.evening(2, 2 * HOUR)
                w.squads = [[2, "free", sid("birk"), left]]
                w.rows[sid("birk")].st = "contested"
                w.rows[sid("strad")].st, w.rows[sid("strad")].A = "threatened", attack
                w._squads(2)
                self.assertEqual(w.squads[0][1], task)
                self.assertEqual(w.rows[sid("birk")].st, "held" if task == "defend" else "contested")

    def test_final_operation_needs_safe_places_and_a_road_to_a_gate(self):
        w = War(RULES, 1, PROPOSAL)
        set_free(w, RULES.by_distance[:22])
        w.t = 20 * HOUR
        for row in w.rows:
            row.kept = w.t if row.free else 0
        w._keep()
        self.assertIsNone(w._final_gate())
        w = War(RULES, 1, PROPOSAL)
        set_free(w, RULES.by_distance[:24])
        w.t = 20 * HOUR
        for row in w.rows:
            row.kept = w.t if row.free else 0
        w._keep()
        self.assertTrue(RULES.sectors[w._final_gate()]["gate"])
        for i, row in enumerate(w.rows):
            if RULES.sectors[i]["gate"]:
                row.st = "held"
        w.changed()
        self.assertIsNone(w._final_gate())


class Commander(unittest.TestCase):
    def led(self, seed=1, **more):
        w = make_war(RULES, seed, ACCEPTED | {"led": True} | more)
        set_free(w, RULES.by_distance[:14])
        w.p = 2
        return w

    def test_each_of_the_four_can_be_the_first(self):
        self.assertEqual({self.led(seed).mind["who"] for seed in range(40)}, set(self.led().people))

    def test_a_feint_takes_nothing(self):
        w = self.led()
        i, k = sid("strad"), next(k for k in RULES.near[sid("strad")] if w.rows[k].st == "held")
        w.rows[k].S, before = 40.0, w.rows[i].D
        w.rows[i].st, w.rows[i].A, w.mind["feints"][i] = "assault", 40.0, [k, 40.0]
        while w.rows[i].st == "assault":
            w._fight(i, w.rows[i], 0)
        self.assertEqual((w.rows[i].st, w.rows[i].D, w.rows[k].S, w.losses), ("free", before, 80.0, []))

    def test_five_freed_places_without_a_loss_end_his_rule(self):
        w = self.led()
        first = w.mind["who"]
        held = [i for i, r in enumerate(w.rows) if r.st == "held"]
        for n, i in enumerate(held[:5]):
            self.assertEqual(w.mind["who"], first)
            w._free(i, 30.0, 20.0)
        self.assertNotEqual(w.mind["who"], first)
        self.assertGreaterEqual(w.quiet, w.t + 600)

    def test_the_last_place_counts_only_while_somebody_plays(self):
        w = self.led()
        order = ["assault", sid("strad"), sid("birk"), 60.0, False]
        for active, part in ((True, 0.3), (False, 1)):
            w.mind["last"] = None
            before = w._weight(order, active)
            w.mind["last"] = ["assault", sid("strad")]
            self.assertAlmostEqual(w._weight(order, active), before * part)

    def test_by_night_he_spares_the_prepared_places(self):
        w = self.led()
        strad, birk, ring = sid("strad"), sid("birk"), sid("sidings")
        orders = [["assault", i, None, 60.0, False] for i in (strad, ring, birk)]
        for (a, b, c), want in (((100, 60, 50), {ring, birk}), ((100, 65, 45), {birk}), ((100, 90, 80), {ring, birk}), ((100, 100, 80), {birk})):
            for i, d in zip((strad, ring, birk), (a, b, c)):
                w.rows[i].st, w.rows[i].people, w.rows[i].wall, w.rows[i].turrets = "free", min(60.0, d), max(0.0, d - 60.0), []
            self.assertEqual({o[1] for o in w._spare_the_prepared(orders)}, want)

    def test_a_nest_grows_only_while_somebody_plays(self):
        w = self.led()
        i = sid("birk")
        for active, want in ((True, 41.0), (False, 40.0)):
            w.mind["nests"], w.rows[i].S = [i], 40.0
            w.day_wait = w.wait = 9e9
            w.mind["small_at"] = w.t
            for _ in range(3):
                w._orders(active)
            self.assertAlmostEqual(w.rows[i].S, want, places=6)


class Final(unittest.TestCase):
    def ready(self, **more):
        w = War(RULES, 1, ACCEPTED | {"final_open": True, "final_level": 5} | more)
        set_free(w, range(RULES.n))
        for row in w.rows:
            row.kept = 20 * HOUR
        w._keep()
        w.squads = [[1, "rest", -1, 0]]
        return w

    def test_it_opens_once_and_waits_for_its_gate(self):
        w = self.ready()
        gate = w._final_gate()
        self.assertEqual(gate, sid("lake"))
        for row in w.rows:
            row.kept = 0
        w._keep()
        self.assertEqual(w._final_gate(), gate)
        w.rows[gate].st = w.rows[sid("strad")].st = "held"
        w.changed()
        self.assertIsNone(w._final_gate())                   # another gate is free, but it does not open
        w._look_for_land(w.squads[0], 9e9, 1)
        self.assertEqual(w.squads[0][1:3], ["free", gate])   # they take it back first
        w._free(gate, 30.0, 20.0)
        self.assertEqual(w._final_gate(), gate)

    def test_the_second_gate_and_the_gate_of_the_last_war(self):
        self.assertEqual(self.ready(gate_rank=1)._final_gate(), sid("muitas"))
        self.assertEqual(self.ready(last_gate="lake")._final_gate(), sid("muitas"))

    def test_it_is_an_attempt_at_level_5(self):
        war = self.ready(boss=[0, 0])
        win, seconds = war._final_plan()
        self.assertAlmostEqual(win, war.rules.with_hold(0.81 - 0.15, 5))
        self.assertAlmostEqual(seconds, (24 + 9 + 5) * 60)


class Live(unittest.TestCase):
    """The data of the live fights change the chances of the players (#114)."""

    def rules(self, hold, base):
        data = json.loads(war_sim.DATA.read_text())
        data["capture"]["hold"], data["assault"]["base"] = hold, base
        return Rules(data, json.loads(war_sim.SECTORS.read_text())["sectors"])

    def test_the_reference_changes_nothing(self):
        ref = PLAYERS["ref"]
        r = self.rules(ref["hold"], [[1, ref["base"]]])
        self.assertEqual([round(r.with_hold(0.7, k), 9) for k in range(1, 6)], [0.7] * 5)
        self.assertEqual({r.live_load(s, 4) for s in (40, 60, 80, 100)}, {1.0})

    def test_fewer_zombies_and_larger_assaults(self):
        r = self.rules([12, 3], [[1, 6]])
        self.assertAlmostEqual(r.with_hold(0.68, 2), 0.68 / (0.68 + 0.32 * 0.75 ** 2))
        self.assertEqual(r.live_load(40, 1), 1.0)               # the smallest assault stays
        self.assertAlmostEqual(r.live_load(100, 2), 202 / 142)

    def test_a_group_meets_more(self):
        r = self.rules([12, 3], [[1, 6], [4, 9]])
        self.assertEqual(r.live_load(40, 4), 1.0)
        self.assertAlmostEqual(r.live_load(100, 3), 202 / 142)
        self.assertAlmostEqual(r.live_load(100, 4), (202 + 4 * 15) / 142)


class Empty(unittest.TestCase):
    def test_four_armed_sectors(self):
        w = War(RULES, 1)
        armed, others = night_state(w, **FOUR)
        self.assertEqual((len(armed), len(others)), (4, 3))
        self.assertEqual({w.rows[i].D for i in armed}, {100.0})
        self.assertEqual({w.rows[i].D for i in others}, {50.0})


if __name__ == "__main__":
    unittest.main()
