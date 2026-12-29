#!/usr/bin/env python3
"""The war for the 29 sectors as numbers (issues #92, #106, #113, #114, #144, #156, #157).

A strategic simulation: steps of 20 s, one explicit seed, no clock and no network. The rules are in data/war.json, the sectors in data/sectors.json.
The players are a model: PLAYERS below has its numbers, and ASSUMPTIONS names each rule that no issue defines.
How to run it and how to read the results: docs/war-sim.md.

  tools/war_sim.py tables      the tables of #92 again, with the difference
  tools/war_sim.py empty       an empty server for 8 to 240 h, four variants
  tools/war_sim.py campaign    evenings of 1 to 20 players, four variants
  tools/war_sim.py proposal    the proposal for a campaign that a small group can finish
  tools/war_sim.py all         everything, with results.json and results.md in build/war
"""
import argparse
import json
import math
import os
import statistics
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data" / "war.json"
SECTORS = ROOT / "data" / "sectors.json"
COMMANDERS = ROOT / "data" / "commanders.json"
STEP = 20
HOUR = 3600
DAY = 24 * HOUR
MASK = (1 << 64) - 1
GROUP_S = 600           # players count as a group for the night after this time together
OLD_VISIT_S = 300       # #113 before the rule of the two clocks. The variants without this rule use it

VARIANTS = {
    "current": {},
    "levels": {"levels": True},
    "clock": {"clock": True},
    "both": {"levels": True, "clock": True},
}
SQUAD = {"rounds": 1500, "back": 20, "empty": 1.5}      # #131: full rounds, back in a quiet step, the loss of a squad without rounds
PROPOSAL = {"proposal": True, "squad": SQUAD}
NIGHT = {"weak_first": True, "routes": True, "stock": 0}      # #113, #157 as the server has them: nobody can pay for the stock yet
# #192: the chances for 0, 1, 2 and 3 bosses in the counterattack by level, for one player and for 2 to 4 (a squad has at most 4)
BOSSES = {1: ((80, 20, 0, 0), (65, 25, 10, 0)), 2: ((65, 28, 7, 0), (45, 33, 17, 5)), 3: ((50, 38, 12, 0), (30, 37, 23, 10)),
          4: ((30, 50, 20, 0), (15, 37, 33, 15)), 5: ((0, 70, 30, 0), (0, 40, 40, 20))}
BOSS_HP = (0, 1, 2 * 0.72, 3 * 0.6)              # the health of all bosses together, 1 = one boss alone
BOSS_TODAY = {4: 0.35, 5: 1.0}                   # one boss with this chance: the model of the players has it already
ACCEPTED = PROPOSAL | NIGHT | {"longer": 5, "boss": [0.1, 1.5]}      # all accepted rules, with the assumptions for #185 and #192
CAMPAIGN = ACCEPTED | {"led": True, "final_open": True, "final_level": 5}      # with the commander and the final operation of the server (#162)
WEAK_AWAY_S, WEAK_AGAIN_S = 2 * HOUR, 8 * HOUR      # the section "proposal" of data/war.json instead of levels and clock

# The model of the players. No issue defines it. "mid" is fitted to the first table of #92, not measured in play.
PLAYERS = {
    "squad": 4,                       # more players make more squads
    "win": [[1, 0.81], [2, 0.86], [4, 0.91]],  # chance to free a level 2 sector (#92: "at most 81 %", "91 %")
    "win_level": 0.05,                # less for each level above 2
    "win_strength": 0.2,              # less for 100 points of strength above 50
    "free_min": [[1, 24], [2, 17], [4, 12]],  # minutes for a level 2 sector, with the way
    "free_min_level": 3,              # more minutes for each level above 2
    "free_random": [0.8, 1.2],
    "rest_min": 8,                    # shop, repair and way after each task
    "way_s": 150,                     # from the warning to the strongpoint
    "takes": [[1, 1.6], [2, 2.0], [4, 2.6]],   # points that a squad takes from A in 20 s. The wave grows with the squad (#114)
    "freed_defence": [70, 90],        # #106: "70 to 90 is usual (guess)"
    "held_defence": 80,               # after a defence with players
    "freed_turrets": 2,               # #92: "up to 2 of them with 2 spare boxes each"
    "arm_min": 5,                     # one squad arms one sector before it leaves
    "leave_min": 5,                   # an attempt with less time left goes on, also when a place falls
    "final_min": 25,                  # the final operation with its way
    "ref": {"hold": [16, 4], "base": 3},   # the data of the live fights that "win" and "takes" stand for
    "hold_power": 2,                  # assumption (#114): x times the zombies of stage 4 = x^2 times the odds to lose an attempt
    "last_stand": 0.6,                # chance to win the great siege
    "stock": 8,                       # boxes that the players pay for the stock at the sidings each evening (#157)
}
SKILLS = {
    "low": {"win": 0.8, "takes": 0.6, "time": 1.25},
    "mid": {"win": 1.0, "takes": 1.0, "time": 1.0},
    "high": {"win": 1.07, "takes": 1.5, "time": 0.8},
}

ASSUMPTIONS = [
    "The first assault on an empty server starts when the grace ends. Each gap counts from the order before it (#106).",
    "The grace of 60 min starts 10 min after the last player left. In these 10 min no order comes. In the tables of #92 hour 0 is the start of the grace.",
    "A gate without players sends 75 x 0.7 = 52.5 points. A held neighbour with more strength goes first.",
    "The strongest held neighbour is the source. A sector that players take back is no source.",
    "\"A neighbour has a fight\" means threatened or assault. An attempt to free a sector does not count.",
    "Held sectors start at their upper limit of strength.",
    "Each step of a fight: turrets, wear of the turrets, players, then A and D at the same time, with the values at half of the step (as the server).",
    "The loss of D goes to the wall down to 35 %, then to people, then to the rest of the wall (#131).",
    "The rounds of the squad do not limit it in the tables and the old variants.",
    "Proposal (#131): a squad has 1500 rounds and uses 20 for each zombie that it kills. Without rounds its sector loses 1.5 times as much. It gets 20 rounds back in each quiet step of 20 s.",
    "The 14 free sectors of #92 are the 14 with the shortest distance to Home. Then 7 front sectors are outside ring 1.",
    "Players at a fight take points from A and use the rule of #106 for the end. Lives are not in the model.",
    "One assault is live at one time. A second squad does not go to a second assault (#109).",
    "A squad finishes its attempt and its rest first. Then a warning or a fight has priority over an attempt.",
    "Proposal study: a squad leaves an attempt for a place that falls without help (A above D and the rounds), but not in its last 5 min. The time is lost.",
    "A squad selects the held sector with the best chance, then the one nearest to Home.",
    "After a failed attempt the holes are shut, so the strength is 60 % lower (#110).",
    "The players place at most 2 turrets for each player (#137), half Brooms and half machine guns.",
    "A lost turret comes back at the next work of its owner for 40 % of its price.",
    "Before they leave, the players arm one front sector for each 2 turrets: D 100, full boxes, 2 spare boxes.",
    "The armed sectors are the front sectors outside ring 1 that are nearest to Home.",
    "Levels (#156): a sector enters level 2 when a fight starts at D 50 or more with a wall. It leaves only by a defeat.",
    "Levels: route and people count at the start of the fight. A defeat above level 2 leaves the squad at D 20.",
    "Clock (#156): the hours count from the last active player. The rate changes only the gap between assaults.",
    "Routes (#157): an isolated sector gets no people, and its wall grows at half the rate.",
    "Routes: after a held fight a connected sector gets one box from the stock at the sidings, if that is connected.",
    "The line \"D 0\" of #92 comes out only when the squad never comes back. The rule of #106 brings people back.",
    "#92 does not give the defence of the front sectors without turrets beside the 4 armed ones. Here it is D 50.",
    "A victory needs 29 free sectors for 10 min (#113). The run of a campaign ends there.",
    "The last stand is a chance of 60 %.",
    "Proposal: a place is safe when it was free for 20 h without a fight and with a road over free places to Home, and the road is there now. Home and ring 1 are safe from the start.",
    "Proposal: safe land can fall while somebody plays. It is safe again 20 h after the players free it.",
    "Proposal: the first warning of an evening uses the rest of the gap of the last evening. In the first 5 min nothing starts. A pause below 10 min does not end a visit.",
    "Proposal: players count as a group after 10 min together.",
    "Proposal: the group is the largest number of players at one time in the last 3 days.",
    "Proposal: the final operation takes 25 min. The chance is that of a level 5 sector. After a defeat only the gate falls (#162).",
]


def table_at(table, n):
    """The value of the last row that starts at n or below."""
    value = table[0][1]
    for start, v in table:
        if n >= start:
            value = v
    return value


def boss_load(level, players):
    """The health of the bosses that an attempt has more than today, on average. 1 = one boss."""
    return sum(c * hp for c, hp in zip(BOSSES[level][players > 1], BOSS_HP)) / 100 - BOSS_TODAY.get(level, 0)


class Rules:
    def __init__(self, data, sectors):
        self.data = data
        # the distance of a strongpoint counts from the seed of Home, as in #105
        x, z = next(s["seed"] for s in sectors if s["id"] == "home")
        self.sectors = [{k: s[k] for k in ("id", "level", "ring", "gate", "near")}
                        | {"distance": math.hypot(s["sp"]["p"][0] - x, s["sp"]["p"][2] - z)} for s in sectors]
        self.n = len(self.sectors)
        self.index = {s["id"]: i for i, s in enumerate(self.sectors)}
        self.near = [[self.index[k] for k, _ in s["near"]] for s in self.sectors]
        hold, ref = data["capture"]["hold"], PLAYERS["ref"]["hold"]
        # the odds to lose an attempt, against those of the reference
        self.hold_odds = [((hold[0] + hold[1] * k) / (ref[0] + ref[1] * k)) ** PLAYERS["hold_power"] for k in range(6)]

        self.roads = [[self.index[k] for k, road in s["near"] if road] for s in self.sectors]
        self.home = self.index["home"]
        self.ring1 = [i for i, s in enumerate(self.sectors) if s["ring"] == 1]
        self.by_distance = sorted(range(self.n), key=lambda i: self.sectors[i]["distance"])
        # the values that each step needs
        f, h, d, g = data["fight"], data["held"], data["free"], data["front"]
        self.law = f["law"] * STEP / 60
        self.a_end, self.d_end = f["attackers_end"], f["defence_end"]
        self.fight_steps = f["limit_s"] // STEP
        self.held_cap = [h["limit"] + h["limit_level"] * s["level"] for s in self.sectors]
        self.people = d["person"] * d["people"]
        self.people_first = d["person"] * d["people_first"]
        self.wall_kept = d["wall"] * d["wall_kept"]
        self.warning_steps = math.ceil(g["warning_s"] / STEP)
        self.guns = {k: (v["takes"], v["rounds"], v["box"], v["takes"] / v["rounds"]) for k, v in data["turrets"].items()}
        self.wear = data["turret_rules"]["wear"]
        self.wear_alone = data["turret_rules"]["wear_alone"]

    def live_load(self, strength, players):
        """The zombies of a live assault from a sector of this strength, against those of the reference for the same players."""
        r, low = self.data["assault"], self.data["front"]["source_min"]
        size = min(1, max(0, (strength - low) / (100 - low)))
        waves = range(1, (r["waves_big"] if size >= r["big"] else r["waves"]) + 1)
        most = next(n for least, n in reversed(r["base"]) if players >= least)
        base, ref = (math.floor(n * size + 0.5) for n in (most, PLAYERS["ref"]["base"]))
        return sum(8 + 5 * (base + k) for k in waves) / sum(8 + 5 * (ref + k) for k in waves)

    def with_hold(self, win, level):
        """The chance to win an attempt with the zombies of stage 4 in the data."""
        win = min(0.97, max(0.0, win))
        return win / (win + (1 - win) * self.hold_odds[level])


def load_rules():
    return Rules(json.loads(DATA.read_text()), json.loads(SECTORS.read_text())["sectors"])


class Rng:
    """SplitMix64. Its whole state is one number, so war.json (#107) and the server in Rust can keep it."""

    def __init__(self, state):
        self.state = state & MASK

    def next(self):
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
        return z ^ (z >> 31)

    def between(self, low, high):
        return low + (high - low) * (self.next() >> 11) / (1 << 53)


# --- one sector -------------------------------------------------------------------------------------------------------

class Row:
    __slots__ = ("st", "S", "people", "wall", "turrets", "calm", "level", "wins",
                 "ammo", "A", "source", "steps", "counts", "armed", "kept", "fell", "safe", "power")

    def __init__(self):
        self.st = "held"       # free, threatened, assault, held, contested
        self.S = 0.0
        self.people = 0.0      # 15 points for each of 4 defenders
        self.wall = 0.0        # 0 to 40
        self.turrets = []      # [kind, rounds, spare boxes, health]
        self.ammo = None       # rounds of the squad (#131), None = nobody counts them
        self.calm = 0
        self.level = 0         # 0 to 4 (#156)
        self.wins = 0
        self.A = 0.0
        self.source = -1       # the sector that sent the attackers, -1 = outside of the fence
        self.steps = 0
        self.power = 0.0       # the strength of the source when its attack started (`Rules.live_load`)
        self.counts = False    # this fight can count for the next level
        self.armed = False     # the players armed it before they left
        self.kept = 0          # seconds that it was free, without a fight and with a road to Home
        self.fell = 0          # the horde took it at this second
        self.safe = False      # kept long enough, and the road is there: nothing attacks it on an empty server

    @property
    def D(self):
        return self.people + self.wall

    @property
    def free(self):
        return self.st != "held" and self.st != "contested"

    @property
    def fight(self):
        return self.st == "threatened" or self.st == "assault"


def works(turret):
    return turret[3] > 0 and (turret[1] > 0 or turret[2] > 0)


def living(rules, people):
    return math.ceil(people / rules.data["free"]["person"] - 1e-9)


def lose(rules, row, loss):
    """#131: the wall down to 35 %, then the people, then the rest of the wall."""
    part = min(loss, max(0.0, row.wall - rules.wall_kept))
    row.wall -= part
    loss -= part
    part = min(loss, row.people)
    row.people -= part
    row.wall = max(0.0, row.wall - (loss - part))


def turret_step(rules, row, a, used=None):
    """#144: what the turrets take from A in 20 s. It changes their rounds and their health."""
    taken = 0.0
    wear = rules.wear * a * (rules.wear_alone if row.D <= rules.d_end else 1)
    for gun in row.turrets:
        if gun[3] <= 0:
            continue
        takes, rounds, box, _ = rules.guns[gun[0]]
        if gun[1] > 0:
            shots = min(rounds, gun[1])
            gun[1] -= shots
            taken += takes * shots / rounds
            if used is not None:
                used[gun[0]] = used.get(gun[0], 0) + shots
        elif gun[2] > 0:
            gun[2] -= 1
            gun[1] = box
        gun[3] = max(0.0, gun[3] - wear)
    return taken


def fight_step(rules, row, help_points=0.0, used=None, empty=1.0):
    """One step of a fight. The result is None, "held" or "lost". empty = the loss of a squad without rounds (#131)."""
    if row.turrets:
        row.A = max(0.0, row.A - turret_step(rules, row, row.A, used))
    start = a = max(0.0, row.A - help_points)
    d = row.D
    # the values at half of the step: the result is within 1 point of the exact law of #106
    half = rules.law / 2
    a_mid, d_mid = max(0.0, a - half * math.sqrt(a) * d), max(0.0, d - half * math.sqrt(d) * a)
    people = row.people > 0
    lose(rules, row, rules.law * math.sqrt(d_mid) * a_mid * (empty if row.ammo == 0 and people else 1))
    row.A = a = max(0.0, a - rules.law * math.sqrt(a_mid) * d_mid)
    if row.ammo and people:
        live = rules.data["live"]
        row.ammo -= min(row.ammo, math.floor((start - a) * live["zombies_per_point"] + 0.5) * live["rounds_per_zombie"])
    row.steps += 1
    if a <= rules.a_end:
        return "held"
    if row.D <= rules.d_end and not any(works(g) for g in row.turrets):
        return "lost"
    return "held" if row.steps >= rules.fight_steps else None


# --- the war ----------------------------------------------------------------------------------------------------------

class War:
    """The front (the rules of the server) and the squads of the players (a model)."""

    def __init__(self, rules, seed=0, variant=None, skill="mid", arm="last", answer=False):
        self.rules = rules
        self.variant = dict(variant or {})
        self.squad = self.variant.get("squad")
        self.skill = skill
        self.arm = arm                 # "last": the players arm places in the last minutes, "no": they do not, "none": no turrets
        self.answer = answer           # True: a squad leaves an attempt to save a place. "never": nobody defends
        self.left = 0                  # attempts that ended in this way
        self.rng = Rng(seed * 2 + 1)
        self.luck = Rng(~seed * 2)     # the players have their own numbers, so all variants see the same luck
        self.t = 0
        self.rows = [Row() for _ in rules.sectors]
        self.wait = 0.0                # seconds of the normal rate to the next order
        self.day_wait = None           # proposal: the same for the hours with players. Each clock stands still while the other runs
        self.last = None               # the last second with an active player, None = never
        self.visit = None              # start of the present visit
        self.away = True               # the absence did not end yet
        self.empty_gap = False         # the gap for an empty server is running
        self.quiet = 0
        self.stand = None              # end of the countdown of the last stand
        self.all_free = None
        self.won = None
        self.stock = 0                 # boxes at the sidings (#157)
        self.p = 0                     # players in this evening
        self.end = 0                   # end of this evening
        self.squads = []               # [players, task, sector, until]
        self.plan = None               # sectors to arm before the players leave
        self.guns = []                 # turrets in the stock of the players
        self.wrecks = []               # kinds of lost turrets
        self.lost_last = -1
        self.gained = self.repelled = self.tries = self.assaults = self.met = self.met_held = 0
        self.dead = 0
        self.ls = 0.0
        self.stands = 0
        self.boxes = 0
        self.sent_boxes = 0
        self.rounds = {}
        self.losses = []               # [time, sector, cause, armed]
        self.groups = []               # [last second, players] of the groups of the last days
        self.stale = True              # the map changed: safe land needs a new look
        self.together = [0, 0]         # the players of this visit and their seconds with this number
        self.present = 0               # seconds of the present visit
        self.weak_at = None            # the last weak neighbour (`weak_first`)
        self.seen = 0                  # the last second with a player
        self.grace_s = 0               # the grace that this visit earned
        self.final = None              # [gate, end] of the final operation
        self.open_gate = None
        self.finals = 0
        self.met_there = 0             # orders while somebody plays
        self.top_levels = [0] * 5      # how often a sector reached each level
        self.hours = []                # free sectors at each full hour
        self._routes = None
        self._count = None

    # -- state

    _PLAIN = ("variant", "skill", "arm", "answer", "left", "t", "wait", "day_wait", "last", "visit", "away", "empty_gap", "quiet", "stand", "all_free", "won",
              "stock", "p", "end", "squads", "plan", "guns", "wrecks", "lost_last", "gained", "repelled", "tries", "assaults",
              "met", "met_held", "dead", "ls", "stands", "boxes", "sent_boxes", "rounds", "losses", "top_levels", "hours", "groups", "stale", "together", "present",
              "grace_s", "weak_at", "seen", "final", "open_gate", "finals", "met_there")

    def save(self):
        out = {k: getattr(self, k) for k in self._PLAIN}
        out["seed_state"] = [self.rng.state, self.luck.state]
        out["rows"] = {s["id"]: {k: getattr(r, k) for k in Row.__slots__} for s, r in zip(self.rules.sectors, self.rows)}
        return json.dumps(out, sort_keys=True)

    @classmethod
    def restore(cls, rules, text):
        data = json.loads(text)
        war = cls(rules)
        for k in cls._PLAIN:
            setattr(war, k, data[k])
        war.squad = war.variant.get("squad")
        war.rng, war.luck = (Rng(s) for s in data["seed_state"])
        for s, row in zip(rules.sectors, war.rows):
            for k, v in data["rows"][s["id"]].items():
                setattr(row, k, v)
        return war

    # -- questions

    def free_count(self):
        if self._count is None:
            self._count = sum(r.free for r in self.rows)
        return self._count

    def plan_of(self, key):
        """A value of the proposal in data/war.json, or None when this variant does not have it."""
        if key in self.variant:
            return self.variant[key]
        return self.rules.data["proposal"][key] if self.variant.get("proposal") else None

    def safe_land(self, i):
        """Home, ring 1 and the places that the players kept."""
        return self.rows[i].free and (self.rows[i].safe or self.rules.sectors[i]["ring"] <= 1)

    def group(self):
        """The largest group of the last days."""
        since = self.t - self.rules.data["proposal"]["group_days"] * DAY
        return max((p for t, p in self.groups if t >= since), default=self.groups[-1][1] if self.groups else 1)

    def changed(self):
        self._routes = self._count = None
        self.stale = True

    def routes(self):
        """The sectors with a way by road to Home through free sectors (#157)."""
        if self._routes is None:
            seen, todo = {self.rules.home}, [self.rules.home]
            while todo:
                for k in self.rules.roads[todo.pop()]:
                    if k not in seen and self.rows[k].free:
                        seen.add(k)
                        todo.append(k)
            self._routes = seen
        return self._routes

    def front(self, i):
        """A free sector outside ring 1 that the horde can attack."""
        s = self.rules.sectors[i]
        return s["ring"] > 1 and self.rows[i].free and (
            s["gate"] or any(not self.rows[k].free for k in self.rules.near[i]))

    def firepower(self, row):
        """T of #106: the points that the rounds can still take."""
        guns = self.rules.guns
        return sum((g[1] + g[2] * guns[g[0]][2]) * guns[g[0]][3] for g in row.turrets if g[3] > 0)

    # -- one step

    def step(self, p=0):
        """20 s. p = players on the server."""
        r = self.rules
        if self.t % HOUR == 0:
            self.hours.append(self.free_count())
        if self.plan_of("keep_h") and (self.stale or self.t % 600 == 0):
            self._keep()
            self.stale = False
        self._presence(p)
        if self.squads:
            self._squads(p)
        active = p > 0
        helpers = {}
        for squad in self.squads:
            if squad[1] == "defend" and self.t >= squad[3]:
                helpers[squad[2]] = squad[0]
        free = self.free_count()
        share = free / r.n
        held, land = r.data["held"], r.data["free"]
        s_step = (held["growth_h"] + (held["growth_active_h"] * share * share if active else 0)) * STEP / HOUR
        s_free = held["limit_free"] * share * share
        d_step = land["growth_h" if active else "growth_empty_h"] * STEP / HOUR
        d_max = land["limit" if active else "limit_empty"]
        isolated = self.variant.get("routes")
        for i, row in enumerate(self.rows):
            if row.st == "held":
                cap = min(100, r.held_cap[i] + s_free)
                if row.S < cap:
                    row.S = min(cap, row.S + s_step)
            elif row.st == "free":
                if self.squad and row.ammo != self.squad["rounds"]:
                    row.ammo = self.squad["rounds"] if row.ammo is None else min(self.squad["rounds"], row.ammo + self.squad["back"])
                if i in self.routes():
                    row.kept += STEP
                if row.people + row.wall < d_max:
                    cut_off = isolated and i not in self.routes()
                    if row.people < r.people_first:
                        if not cut_off:
                            row.people = min(r.people_first, row.people + d_step)
                    else:
                        rate = d_step * (r.data["routes"]["repair"] if cut_off else 1)
                        row.wall = min(land["wall"], d_max - row.people, row.wall + rate)
            elif row.st == "threatened":
                row.steps += 1
                if row.steps >= r.warning_steps:
                    self._begin(i, row)
            elif row.st == "assault":
                self._fight(i, row, helpers.get(i, 0))
        self._last_stand(p)
        self._orders(active and (not self.away or bool(self.plan_of("two_clocks"))))
        if self.free_count() == r.n and not self.plan_of("final_safe"):
            if self.all_free is None:
                self.all_free = self.t
            elif self.won is None and self.t - self.all_free >= r.data["peace"]["hold_s"]:
                self.won = self.t
        else:
            self.all_free = None
        self.t += STEP

    def _presence(self, p):
        rule = self.rules.data["empty"]
        minimum = rule["visit_s"] if self.plan_of("two_clocks") else OLD_VISIT_S
        if p:
            if self.together[0] != p:
                self.together = [p, 0]
            self.together[1] += STEP
            if self.together[1] >= GROUP_S:
                if self.groups and self.groups[-1][1] == p:
                    self.groups[-1][0] = self.t
                else:
                    self.groups.append([self.t, p])
            if self.present == 0 and self.variant.get("weak_first"):
                self._weak()
            self.present += STEP
            self.seen = self.t
            if self.visit is None:
                self.visit = self.t
                self.quiet = self.t + rule["quiet_s"]
            if self.away and self.t - self.visit >= minimum:
                self._return(p)
            if not self.away:
                self.last = self.t
        elif not (self.plan_of("two_clocks") and self.visit is not None and self.t - self.seen < self.rules.data["front"]["active_s"]):
            # with two clocks a short pause does not end the visit
            if self.visit is not None and not self.away:
                self.grace_s = min(rule["grace_min"] * 60, self.present) if self.plan_of("two_clocks") else rule["grace_min"] * 60
            self.visit, self.present, self.together = None, 0, [0, 0]
            if not self.away and self.t - self.last >= self.rules.data["front"]["active_s"]:
                self.away = True
                self.empty_gap = False

    def _return(self, p):
        """#113: a visit of 5 min ends the absence."""
        self.away = False
        self.last = self.t
        if not self.plan_of("two_clocks"):
            self.wait = self._gap(1)
        if self.variant.get("weak_first"):
            return
        weak = self._beside()
        if weak and self.losses:
            i = self.lost_last if self.lost_last in weak else weak[0]
            self.rows[i].S = min(self.rows[i].S, self.rules.data["empty"]["weak_spot"])

    def _beside(self):
        """The held sectors beside a free one."""
        return [i for i, r in enumerate(self.rows) if r.st == "held" and any(self.rows[k].free for k in self.rules.near[i])]

    def _weak(self):
        """The first step of a visit after 2 h without players, at most once in 8 h: the place that fell last is weak."""
        if not self.losses or self.t - self.seen < WEAK_AWAY_S or self.weak_at is not None and self.t - self.weak_at < WEAK_AGAIN_S:
            return
        weak = self._beside()
        if weak:
            i = max(weak, key=lambda k: self.rows[k].fell)
            self.rows[i].S = min(self.rows[i].S, self.rules.data["empty"]["weak_spot"])
            self.weak_at = self.t

    def _gap(self, p):
        """The seconds to the next order with p active players."""
        return self._gap_mean(p) * self._gap_random()

    def _gap_random(self):
        return self.rng.between(*self.rules.data["front"]["gap_random"])

    def _gap_mean(self, p):
        rule = self.rules.data["front"]
        f = rule["f"]
        free = self.free_count()
        if self.plan_of("calm_safe_land"):      # safe land does not count for the brake
            free -= sum(r.safe for r in self.rows)
        x = max(0, free - f["from"]) / f["span"]
        return table_at(rule["gap_min"], p) * 60 / ((self.plan_of("f_base") or f["base"]) + f["gain"] * x * x)

    def _rate(self):
        """#156: a slower clock on an empty server."""
        if self.last is None or not self.variant.get("clock"):
            return 1.0
        hours = (self.t - self.last) / HOUR
        for until, rate in self.rules.data["clock"]:
            if until is None or hours < until:
                return rate

    def _orders(self, active):
        r = self.rules
        front, empty = r.data["front"], r.data["empty"]
        clock = "wait"
        if active:
            if self.plan_of("two_clocks"):
                clock = "day_wait"
                if self.day_wait is None:
                    self.day_wait = self._gap(self.p or 1)
            setattr(self, clock, getattr(self, clock) - STEP)
            limit = table_at(front["assaults"], max(1, self.p))
        else:
            limit = empty["assaults"]
            if not self.away:      # the last player left less than 10 min ago
                if self.day_wait is not None:
                    self.day_wait -= STEP
                return
            if not self.empty_gap:
                if any(x.fight for x in self.rows):
                    return         # the grace starts after an assault that runs (#113)
                self.empty_gap = True
                self.wait = float(self.grace_s or empty["grace_min"] * 60)
            self.wait -= STEP * self._rate()
        if getattr(self, clock) > 0 or self.stand is not None or self.final is not None:
            return
        if self.visit is not None and self.t < self.quiet:
            return
        fights = sum(x.fight for x in self.rows)
        if fights >= limit:
            return
        order = self._target(active)
        if order is None:
            return
        i, source = order
        row = self.rows[i]
        send = self.plan_of("send") or front["send"]
        row.power = front["gate_strength"] if source is None else self.rows[source].S
        if source is None:
            row.A = front["gate_strength"] * (send if active or self.plan_of("send") else front["gate_send_empty"])
        else:
            row.A = send * self.rows[source].S
            self.rows[source].S -= row.A
        if active:
            self.met_there += 1
        row.st, row.source, row.steps = "threatened", -1 if source is None else source, 0
        self.assaults += 1
        if active:
            setattr(self, clock, self._gap(max(1, self.p)))
        else:
            gaps = self.plan_of("night_gap_min")
            self.wait = (table_at(gaps, self.group()) if gaps else empty["gap_min"]) * 60 * self.rng.between(*front["gap_random"])

    def _legal(self, active):
        """The free places that the horde can attack now: place, source (None = a gate), strength of the source."""
        r = self.rules
        front, safe = r.data["front"], 0 if active else r.data["empty"]["safe_ring"]
        out = []
        for i, row in enumerate(self.rows):
            sector = r.sectors[i]
            if row.st != "free" or sector["ring"] <= safe or row.calm > self.t:
                continue
            if row.safe and not active:
                continue
            near = [self.rows[k] for k in r.near[i]]
            if any(x.fight for x in near):
                continue
            strength, source = 0, None
            for k, x in zip(r.near[i], near):
                if x.st == "held" and x.S >= front["source_min"] and x.S > strength:
                    strength, source = x.S, k
            if sector["gate"] and strength < front["gate_strength"]:
                strength, source = front["gate_strength"], None
            if strength:
                out.append((i, source, strength))
        return out

    def _target(self, active):
        rule = self.rules.data["front"]["target"]
        best, found = -1e9, None
        for i, source, strength in self._legal(active):
            row = self.rows[i]
            score = (strength - row.D - rule["turrets"] * self.firepower(row)
                     + self.rules.sectors[i]["distance"] / rule["metres_for_a_point"] + self.rng.between(0, rule["random"]))
            if score > best:
                best, found = score, (i, source)
        return found

    # -- fights

    def _begin(self, i, row):
        """The warning is over."""
        row.st, row.steps = "assault", 0
        row.A *= self.rng.between(*self.rules.data["fight"]["attackers_random"])
        if self.variant.get("levels"):
            rule = self.rules.data["levels"]
            if row.level < 2 and row.wall > 0 and row.D >= rule["wall_defence"]:
                self._level(row, 2)
            row.counts = i in self.routes() and (
                row.level == 2 or row.level == 3 and living(self.rules, row.people) == rule["people"])

    def _level(self, row, level):
        if level > row.level:
            self.top_levels[level] += 1
        row.level, row.wins = level, 0

    def _fight(self, i, row, players):
        r = self.rules
        help_points = table_at(PLAYERS["takes"], players) * SKILLS[self.skill]["takes"] if players else 0.0
        before = living(r, row.people)
        load = r.live_load(row.power, players) if players else 1.0    # only a live fight has the zombies of `assault.base`
        row.A *= load
        end = fight_step(r, row, help_points, self.rounds, self.squad["empty"] if self.squad else 1.0)
        row.A /= load
        self.dead += before - living(r, row.people)
        if end is None:
            return
        squad = next((s for s in self.squads if s[1] == "defend" and s[2] == i), None)
        if end == "lost" and self.variant.get("levels") and row.level > 2:
            self._level(row, row.level - 1)
            self._calm(row)
        elif end == "lost":
            self._lose(i, row, squad)
        else:
            self.repelled += 1
            if row.counts:
                row.wins += 1
                if row.wins >= r.data["levels"]["wins"]:
                    self._level(row, row.level + 1)
            self._calm(row)
            self._deliver(i, row)
            if squad:
                self.met_held += 1
                self._restore(i, row, PLAYERS["held_defence"])
        if squad:
            self._rest(squad, self.variant.get("longer", 0))

    def _calm(self, row):
        """The sector stays free. A squad has at least D 20."""
        row.st, row.A = "free", 0.0
        row.calm = self.t + self.rules.data["front"]["calm_s"]
        row.people += max(0.0, self.rules.data["free"]["after_fight"] - row.D)

    def _lose(self, i, row, squad):
        low, high = self.rules.data["fight"]["left"]
        if squad:
            cause = "fought"
        elif not self.squads:
            cause = "away"
        elif any(s[1] == "defend" for s in self.squads):
            cause = "second"
        else:
            cause = "busy"
        self.losses.append([self.t, i, cause, row.armed])
        self.dead += living(self.rules, row.people)
        self.wrecks += [g[0] for g in row.turrets]
        row.st, row.S = "held", min(high, max(low, row.A))
        row.people = row.wall = row.A = 0.0
        row.turrets, row.level, row.wins, row.armed, row.kept, row.safe = [], 0, 0, False, 0, False
        row.fell = self.t
        self.lost_last = i
        self.changed()

    def _free(self, i, people, wall):
        row = self.rows[i]
        row.st, row.S, row.people, row.wall = "free", 0.0, people, wall
        row.calm = self.t + self.rules.data["front"]["calm_s"]
        row.level, row.wins, row.kept, row.fell, row.ammo = 1, 0, 0, 0, None
        self.changed()
        for other in self.rows:
            if other.st == "threatened" and other.source == i:
                other.st, other.A = "free", 0.0    # the attack has no base

    def _keep(self):
        """A place is safe while the players kept it long enough and it has a road over free places to Home."""
        need = self.plan_of("keep_h") * HOUR
        for i, row in enumerate(self.rows):
            row.safe = row.kept >= need and i in self.routes() and row.free and self.rules.sectors[i]["ring"] > 1

    def _final_gate(self):
        """The gate of the final operation: enough safe places and a road from Home to a gate. "final_open": it opens once, and after that only its gate has to be free."""
        need = self.plan_of("final_safe")
        if self.open_gate is not None and self.variant.get("final_open"):
            return self.open_gate if self.rows[self.open_gate].st == "free" else None
        self.open_gate = None
        if not need or sum(self.safe_land(i) for i in range(self.rules.n)) < need:
            return None
        gates = [i for i in self.rules.by_distance if self.rules.sectors[i]["gate"] and self.rows[i].st == "free" and i in self.routes()
                 and self.rules.sectors[i]["id"] != self.variant.get("last_gate")]
        rank = self.variant.get("gate_rank", 0)
        self.open_gate = gates[rank] if len(gates) > rank else None
        return self.open_gate

    def _final_plan(self):
        """The chance and the seconds of the final operation. "final_level": as an attempt at a sector of this level, with its bosses."""
        best, skill = max(s[0] for s in self.squads), SKILLS[self.skill]
        level = self.variant.get("final_level")
        win, minutes = table_at(PLAYERS["win"], best) - PLAYERS["win_level"] * 3, PLAYERS["final_min"]
        if level:
            minutes = table_at(PLAYERS["free_min"], best) + PLAYERS["free_min_level"] * (level - 2) + self.variant.get("longer", 0)
            if "boss" in self.variant:
                win -= self.variant["boss"][0] * boss_load(level, best)
                minutes += self.variant["boss"][1] * boss_load(level, best)
        return self.rules.with_hold(win * skill["win"], level or 5), minutes * 60 * skill["time"]

    def _final(self):
        gate, end = self.final
        if self.t < end:
            return
        self.final = None
        self.finals += 1
        if self.luck.between(0, 1) < self._final_plan()[0]:
            self.won = self.t
        else:                          # #162: the gate falls, all other places stay
            row = self.rows[gate]
            self.wrecks += [g[0] for g in row.turrets]
            armed = row.armed
            self.rows[gate] = Row()
            self.rows[gate].S, self.rows[gate].fell = 60.0, self.t
            self.losses.append([self.t, gate, "final", armed])
            self.lost_last = gate
            self.changed()
        for squad in self.squads:
            self._rest(squad)

    def _last_stand(self, p):
        r = self.rules
        if not p or any(self.rows[i].free for i in r.ring1):
            self.stand = None
        elif self.stand is None:
            self.stand = self.t + r.data["last_stand"]["countdown_s"]
        elif self.t >= self.stand:
            self.stand = None
            self.stands += 1
            d = r.data["last_stand"]["defence"]
            if self.luck.between(0, 1) < PLAYERS["last_stand"]:
                for i in r.ring1:
                    self._free(i, d / 2, d / 2)
            else:
                start_state(self)

    def _deliver(self, i, row):
        """#157: one box from the stock that the players paid for."""
        depot = self.rules.index[self.rules.data["routes"]["depot"]]
        if not self.variant.get("routes") or not self.stock or not {i, depot} <= self.routes():
            return
        for gun in row.turrets:
            if gun[3] > 0 and gun[2] < self.rules.data["turret_rules"]["spare"]:
                gun[2] += self.rules.data["routes"]["boxes"]
                self.stock -= 1
                self.sent_boxes += 1
                return

    # -- the players (a model)

    def evening(self, p, seconds):
        """p players come and stay for some seconds."""
        size = PLAYERS["squad"]
        self.p, self.end, self.plan = p, self.t + seconds, None
        count = math.ceil(p / size)
        self.squads = [[p // count + (k < p % count), "rest", -1, self.t] for k in range(count)]
        while self.arm != "none" and len(self.guns) + len(self.wrecks) + sum(len(r.turrets) for r in self.rows) < p * self.rules.data["turret_rules"]["placed_by_player"]:
            kind = "broom" if len(self.guns) % 2 == 0 else "mg"
            self.guns.append([kind, 0, 0, float(self.rules.data["turrets"][kind]["health"])])

    def leave(self):
        for squad in self.squads:
            if squad[1] == "free":
                self.rows[squad[2]].st = "held"
        self.squads = []
        self.changed()

    def _squads(self, p):
        time_factor = SKILLS[self.skill]["time"]
        arming = self.arm == "last"
        arm_from = self.end - (60 + math.ceil(p / len(self.squads)) * PLAYERS["arm_min"] * 60 if arming else 0)
        if self.final is not None:
            self._final()
            return
        needs = self._final_plan()[1]
        # (nobody has to arm a place in the evening of the victory)
        gate = self._final_gate() if self.plan is None and self.t + needs <= (self.end if self.variant.get("final_open") else arm_from) else None
        if gate is not None and not any(s[1] in ("free", "defend") for s in self.squads):
            self.final = [gate, self.t + needs]
            return
        if arming and self.plan is None and self.t >= arm_from:
            self._plan_arms(p)
        for squad in self.squads:
            if squad[1] == "defend":
                continue
            if squad[1] == "free":
                if self.t >= squad[3]:
                    self._attempt(squad)
                    continue
                target = self._alarm(squad)
                if target is None:
                    continue
                self.rows[squad[2]].st = "held"        # it leaves the attempt: the time is lost
                self.changed()
                squad[1:] = ["defend", target, self.t + PLAYERS["way_s"] * time_factor]
                self.met += 1
                self.left += 1
                continue
            if self.plan is not None:
                self._arm(squad)
                continue
            if self.t < squad[3] or gate is not None:
                continue               # it rests, or it waits for the others and the final operation
            live = [s[2] for s in self.squads if s[1] == "defend"]
            if len(live) < self.rules.data["front"]["live_assaults"] and self.answer != "never":
                target = next((i for i, r in enumerate(self.rows) if r.fight and i not in live), None)
                if target is not None:
                    squad[1:] = ["defend", target, self.t + PLAYERS["way_s"] * time_factor]
                    self.met += 1
                    continue
            self._look_for_land(squad, arm_from, time_factor)

    def _alarm(self, squad):
        """A warning for a place that falls without help. A squad leaves its attempt for it, but not in the last minutes."""
        if self.answer is not True or squad[3] - self.t < PLAYERS["leave_min"] * 60 or any(s[1] == "defend" for s in self.squads):
            return None
        return next((i for i, r in enumerate(self.rows) if r.st == "threatened" and r.A > r.D + self.firepower(r)), None)

    def chance(self, p, i):
        """The chance of p players to free a sector."""
        level, strength = self.rules.sectors[i]["level"], self.rows[i].S
        win = (table_at(PLAYERS["win"], p) - PLAYERS["win_level"] * max(0, level - 2)
               - PLAYERS["win_strength"] * max(0.0, strength - 50) / 100)
        if "boss" in self.variant:               # [less chance, more minutes] for one boss: an assumption
            win -= self.variant["boss"][0] * boss_load(level, p)
        return self.rules.with_hold(win * SKILLS[self.skill]["win"], level)

    def _look_for_land(self, squad, arm_from, time_factor):
        if sum(s[1] == "free" for s in self.squads) >= self.variant.get("attempts", len(self.squads)):
            return
        best = None
        for i in self.rules.by_distance:
            if self.rows[i].st == "held" and any(self.rows[k].free for k in self.rules.near[i]):
                value = round(self.chance(squad[0], i), 2)
                if i == self.open_gate and self.variant.get("final_open"):
                    value = 9              # the players take the gate of the operation back first
                if best is None or value > best[0]:
                    best = (value, i)
        if best is None:
            return
        i = best[1]
        level = self.rules.sectors[i]["level"]
        minutes = self.variant.get("longer", 0) + table_at(PLAYERS["free_min"], squad[0]) + PLAYERS["free_min_level"] * max(0, level - 2)
        if "boss" in self.variant:
            minutes += self.variant["boss"][1] * boss_load(level, squad[0])
        seconds = minutes * 60 * time_factor * self.luck.between(*PLAYERS["free_random"])
        if self.t + seconds > arm_from:
            return
        self.rows[i].st = "contested"
        squad[1:] = ["free", i, self.t + seconds]

    def _attempt(self, squad):
        i = squad[2]
        row = self.rows[i]
        self.tries += 1
        if self.luck.between(0, 1) < self.chance(squad[0], i):
            self.gained += 1
            self._free(i, 0.0, 0.0)
            self._restore(i, row, self.luck.between(*PLAYERS["freed_defence"]))
        else:
            row.st, row.S = "held", row.S * 0.4
        self._rest(squad)

    def _rest(self, squad, longer=0):
        """longer = minutes of a live fight above those of the numbers (#185: larger waves). The squad is busy in this time."""
        squad[1:] = ["rest", -1, self.t + (PLAYERS["rest_min"] + longer) * 60 * SKILLS[self.skill]["time"]]

    def _restore(self, i, row, defence, turrets=PLAYERS["freed_turrets"]):
        """The players repair a sector: people, wall, turrets, rounds. They pay for it."""
        r = self.rules
        row.people = max(row.people, float(min(defence, r.people)))
        wall = max(row.wall, defence - r.people)
        price = r.data["walls"]["piece"] * r.data["walls"]["pieces"] / r.data["free"]["wall"]
        if self.variant.get("routes") and {i, r.index[r.data["routes"]["wall_from"]]} <= self.routes():
            price *= r.data["routes"]["wall_price"]
        self.ls += (wall - row.wall) * price
        row.wall = wall
        row.turrets = [g for g in row.turrets if g[3] > 0]
        while len(row.turrets) < turrets:
            gun = self._gun(i)
            if gun is None:
                break
            row.turrets.append(gun)
        for gun in row.turrets:
            rule = r.data["turrets"][gun[0]]
            boxes = (rule["box"] - gun[1]) / rule["box"] + r.data["turret_rules"]["spare"] - gun[2]
            self.boxes += boxes
            self.ls += boxes * rule["box_price"]
            self.ls += (1 - gun[3] / rule["health"]) * rule["price"] * r.data["turret_rules"]["repair"]
            gun[1:] = [rule["box"], r.data["turret_rules"]["spare"], float(rule["health"])]

    def _gun(self, to):
        """A turret from the stock, a repaired wreck, or one from a sector behind the front."""
        if self.guns:
            return self.guns.pop(0)
        if self.wrecks:
            return [self.wrecks.pop(0), 0, 0, 0.0]
        for i in self.rules.by_distance:
            row = self.rows[i]
            if i != to and row.st == "free" and row.turrets and not self.front(i) and self.rules.sectors[i]["ring"] != 1:
                return row.turrets.pop()
        return None

    def _plan_arms(self, p):
        """The last minutes of the evening: all turrets go to few places."""
        front = [i for i in self.rules.by_distance if self.front(i) and self.rows[i].st == "free" and not self.rows[i].safe]
        self.plan = front[:p * self.rules.data["turret_rules"]["placed_by_player"] // 2]
        for i, row in enumerate(self.rows):
            if row.st == "free" and i not in self.plan:
                self.guns += row.turrets
                row.turrets = []
        if self.variant.get("routes"):
            missing = self.variant.get("stock", PLAYERS["stock"]) - self.stock
            self.stock += missing
            self.ls += missing * self.rules.data["turrets"]["broom"]["box_price"]

    def _arm(self, squad):
        if squad[1] == "arm":
            if self.t < squad[3]:
                return
            row = self.rows[squad[2]]
            if row.st == "free":
                self._restore(squad[2], row, self.rules.people + self.rules.data["free"]["wall"])
                row.armed = True
            squad[1:] = ["rest", -1, self.t]
        if self.plan:
            squad[1:] = ["arm", self.plan.pop(0), self.t + PLAYERS["arm_min"] * 60]


class Led(War):
    """The commander of the horde by rules (#145, #146, #147): he selects the place of an attack and gives small orders. The pace and
    the strength stay those of the front. The variant "led" selects this class, and "who" one of the four for the whole war.
    Not here: the turrets and the cars that he remembers, a road that he cuts (it only costs him force), sectors that he may not touch."""

    _PLAIN = War._PLAIN + ("mind",)

    def __init__(self, rules, *args, **more):
        super().__init__(rules, *args, **more)
        self.data = json.loads(COMMANDERS.read_text()) if not hasattr(rules, "commanders") else rules.commanders
        rules.commanders = self.data
        self.people = {p["id"]: p for p in self.data["commanders"]}
        self.dice = Rng(self.rng.state ^ 0x9E37)
        self.mind = {"dice": 0, "who": "", "rules_s": 0, "warnings": self.data["feint_after"], "pictures": [None] * self.rules.n, "nests": [], "over": None, "falls": 0,
                     "feints": [None] * self.rules.n, "bosses": [], "fooled": 0, "orders": {}, "probe_first": True, "here": False}
        self._plan()
        self._next_commander()
        self.mind["falls"] = 0

    def _plan(self):
        """What a new commander starts with."""
        self.mind |= {"force": self.data["force"]["start"], "helps": [0] * self.rules.n, "last": None, "small_at": None, "event_at": None, "boss_at": None,
                      "window": False, "lost": [], "freed": [], "regroup": 0}

    def _next_commander(self):
        m = self.mind
        others = [k for k in self.people if k != m["who"]]
        m["who"] = self.variant.get("who") or others[self.dice.next() % len(others)]
        m["falls"] += 1
        m["rules_s"] = 0
        self._plan()

    def save(self):
        self.mind["dice"] = self.dice.state
        return super().save()

    @classmethod
    def restore(cls, rules, text):
        war = super().restore(rules, text)
        war.dice = Rng(war.mind["dice"])
        return war

    @property
    def person(self):
        return self.people[self.mind["who"]]

    # -- what he knows

    def _look(self, i):
        d = self.rows[i].D + self.firepower(self.rows[i])
        none, weak, firm = self.data["seen_from"]
        return "none" if d <= none else "weak" if d < weak else "firm" if d < firm else "strong"

    def _sees(self, i):
        self.mind["pictures"][i] = [self._look(i), self.t]

    def _seen(self, i):
        p = self.mind["pictures"][i]
        return p[0] if p and self.t - p[1] < self.data["time"]["picture_s"] else "unknown"

    def _event(self):
        if self.mind["event_at"] is None:
            self.mind["event_at"] = self.t

    def _size(self, strength):
        low = self.rules.data["front"]["source_min"]
        return min(1, max(0, (strength - low) / (100 - low)))

    def _reserve(self):
        return self.data["cost"]["assault"] + self.data["cost"]["assault_size"]

    def _growth(self):
        """The force of a minute: at least what the attacks of the front need."""
        f, p = self.data["force"], max(1, self.p)
        return max(min(f["minute"] + f["player"] * (p - 1), f["minute_most"]), self._reserve() * 60 / self._gap_mean(p))

    def _behind(self, i):
        """The free sectors that lose their road to Home with sector i."""
        seen, todo = {self.rules.home}, [self.rules.home]
        while todo:
            for k in self.rules.roads[todo.pop()]:
                if k != i and k not in seen and self.rows[k].free:
                    seen.add(k)
                    todo.append(k)
        return len(self.routes() - seen - {i})

    # -- how he selects: an order is [act, place, source, strength, boss]

    def _weight(self, order, active):
        act, i, source, strength, boss = order
        d, m, p = self.data, self.mind, self.person
        likes = p["likes"]
        seen = self._seen(i) if active else self._look(i)      # by night his scouts stand before each wall
        if act == "probe":
            met = 0.8 if seen == "unknown" else 0.2
        elif act in ("assault", "feint"):
            met = d["seen"][seen] * (p.get("strong", 1) if seen == "strong" else 1)
        else:
            met = d["seen"]["unknown"]
        value = way = heard = again = left = special = 1.0
        if active:
            near = self.rules.near[i]
            value = 0.4 + 0.6 * sum(self.rows[k].free for k in near) / max(1, len(near))
            if act == "assault" and source is None:
                way = 0.6
            if self.rows[i].free:
                heard = d["heard"]["few"] if any(s[2] == i for s in self.squads) else d["heard"]["nobody"] * p.get("quiet", 1)
            cost = d["cost"][act] + (d["cost"]["assault_size"] * self._size(strength) + d["cost"]["boss"] * boss if act == "assault" else 0)
            if m["force"] - cost < d["force"]["least"]:
                left = 0.5
        else:
            met *= met
        if m["last"] and active:                # by night it would send him from one armed place to the next
            again = (d["same_sector"] if m["last"][1] == i else 1) * (d["same_kind"] if m["last"][0] == act and act != "assault" else 1)
        if act == "assault":
            special = (strength / 100) ** 3 * 2 ** (p.get("far", 1) * self.rules.sectors[i]["distance"] / 1500)
            special *= (p.get("nest", 1) if source in m["nests"] else 1) * (likes.get("boss", 1) if boss else 1)
            if p.get("roads", 1) > 1:
                special *= p["roads"] ** self._behind(i)
        elif act == "reinforce":
            special = 1 - self.rows[i].S / 100
        return met * value * way * heard * again * left * special * likes.get(act, 1)

    def _spare_the_prepared(self, orders):
        """By night: a strong place only when there is no other one. Then the places where the defence is weakest against his people."""
        attacks = [o for o in orders if o[0] == "assault"]
        if not attacks:
            return orders
        attacks = [o for o in attacks if self._look(o[1]) != "strong"] or attacks
        send = self.plan_of("send") or self.rules.data["front"]["send"]
        margins = [o[3] * send - self.rows[o[1]].D - self.firepower(self.rows[o[1]]) for o in attacks]
        least = max(margins) - self.data["night_margin"]
        return [o for o in orders if o[0] != "assault"] + [o for o, m in zip(attacks, margins) if m >= least]

    def _choose(self, orders, active):
        if not active:
            orders = self._spare_the_prepared(orders)
        if any(o[0] == "retreat" for o in orders):             # a chance that goes away soon comes first
            orders = [o for o in orders if o[0] == "retreat"]
        found = [(w, o) for w, o in ((self._weight(o, active), o) for o in orders) if w > 0]
        if not found:
            return None
        best = max(w for w, _ in found)
        found = [x for x in found if x[0] >= self.data["cut"] * best]
        kinds = {}
        for w, o in found:
            kinds[o[0]] = max(kinds.get(o[0], 0), w)
        act = self._pick([(w * w, k) for k, w in sorted(kinds.items())])
        return self._pick([x for x in found if x[1][0] == act])

    def _pick(self, pairs):
        x = self.dice.between(0, sum(w for w, _ in pairs))
        for w, o in pairs:
            x -= w
            if x < 0:
                return o
        return pairs[-1][1]

    def _pay(self, act, i, cost, active):
        if active:
            self.mind["force"] = max(0.0, self.mind["force"] - cost)
        self.mind["last"] = [act, i]
        self.mind["orders"][act] = self.mind["orders"].get(act, 0) + 1

    def _target(self, active):
        d, m, orders = self.data, self.mind, []
        for i, source, strength in self._legal(active):
            cost = d["cost"]["assault"] + d["cost"]["assault_size"] * self._size(strength)
            if not active or cost <= m["force"]:
                orders.append(["assault", i, source, strength, False])
            if active and self.p > 1 and cost + d["cost"]["boss"] <= m["force"] and (m["boss_at"] is None or self.t - m["boss_at"] >= d["time"]["boss_s"]):
                orders.append(["assault", i, source, strength, True])
        order = self._choose(orders, active)
        if order is None:
            return None
        _, i, source, strength, boss = order
        self._pay("assault", i, d["cost"]["assault"] + d["cost"]["assault_size"] * self._size(strength) + d["cost"]["boss"] * boss, active)
        m["warnings"] += 1
        if boss:
            m["boss_at"] = self.t
            m["bosses"].append(i)
        return i, source

    # -- his steps

    def _presence(self, p):
        super()._presence(p)
        if p and not self.mind["here"]:
            self.mind["probe_first"] = True
        self.mind["here"] = self.visit is not None

    def _orders(self, active):
        d, m = self.data, self.mind
        minutes = STEP / 60
        if active:
            m["force"] = min(d["force"]["most"], m["force"] + self._growth() * minutes)
            m["rules_s"] += STEP
            if m["rules_s"] >= d["time"]["rule_h"] * HOUR:
                self._falls()
        m["nests"] = [i for i in m["nests"] if not self.rows[i].free]
        for i, until in enumerate(m["helps"]):
            row = self.rows[i]
            if until and (self.t >= until or row.st != "held"):
                m["helps"][i] = 0
            elif until and active:                 # nothing grows faster in the night
                row.S = min(100.0, row.S + d["help"] * STEP / d["time"]["help_s"])
        for i in m["nests"] if active else ():
            row = self.rows[i]
            if row.st == "held":
                row.S = max(row.S, min(row.S + d["nest"] * minutes, d["nest_most"]))
        before = self.assaults
        super()._orders(active)
        if self.assaults > before:
            if not active:
                self._small(False)
            return
        if not active or self.stand is not None or self.final is not None:
            return
        window = self._may_feint()
        if window and not m["window"]:
            self._event()
        m["window"] = window
        t = d["time"]
        quiet = not any(r.fight for r in self.rows) and self.t >= m["regroup"] and (m["over"] is None or self.t - m["over"] >= t["calm_s"])
        due = m["event_at"] is not None and self.t - m["event_at"] >= t["events_s"] or m["force"] > d["force"]["think"] and quiet
        if due and (m["small_at"] is None or self.t - m["small_at"] >= t["small_s"] * self.person.get("small", 1)):
            m["event_at"], m["small_at"] = None, self.t
            self._small(True)

    def _may_feint(self):
        wait = self.day_wait or 0
        return (self.mind["warnings"] >= self.data["feint_after"] and STEP < wait <= self.data["time"]["feint_before_s"] and self.t >= self.quiet
                and sum(r.fight for r in self.rows) + 1 < table_at(self.rules.data["front"]["assaults"], max(1, self.p)))

    def _small(self, active):
        """One small order. Nothing to do = he waits."""
        r, d, m, orders = self.rules, self.data, self.mind, []
        for i, row in enumerate(self.rows):
            beside = [k for k in r.near[i] if self.rows[k].st == "held"]
            if row.st == "held":
                if active and row.S < d["help_below"] and not m["helps"][i]:
                    orders.append(["reinforce", i, None, 0, False])
                if r.sectors[i]["ring"] >= 2 and i not in m["nests"] and len(m["nests"]) < self.person.get("nests", 2):
                    orders.append(["nest", i, None, 0, False])
                if active and row.S < d["retreat_below"] and beside and any(self.rows[k].free for k in r.near[i]):
                    orders.append(["retreat", i, max(beside, key=lambda k: self.rows[k].S), 0, False])
            elif active and row.st == "free" and r.sectors[i]["ring"] > 0 and row.calm <= self.t and beside:
                orders.append(["probe", i, None, 0, False])
                if any(self.rows[k].st == "free" for k in r.roads[i]):
                    orders.append(["cut_road", i, None, 0, False])
        if active and self._may_feint():
            legal = self._legal(True)
            orders += [["feint", i, source, strength, False] for i, source, strength in legal if any(k != i and k not in r.near[i] for k, _, _ in legal)]
        if active:                     # the next attack keeps its price
            spare = min(m["force"], m["force"] + self._growth() * max(0.0, self.day_wait or 0) / 60 - self._reserve())
            orders = [o for o in orders if d["cost"][o[0]] == 0 or d["cost"][o[0]] <= spare]
            if m["probe_first"] and any(o[0] == "probe" for o in orders):
                orders = [o for o in orders if o[0] == "probe"]
        order = self._choose(orders, active)
        if order is None:
            return
        act, i, source, strength, _ = order
        row = self.rows[i]
        if act == "probe":
            self._sees(i)
            m["probe_first"] = False
            row.calm = max(row.calm, self.t + d["time"]["calm_s"])
        elif act == "reinforce":
            m["helps"][i] = self.t + d["time"]["help_s"]
        elif act == "nest":
            m["nests"].append(i)
        elif act == "retreat":
            self.rows[source].S = min(100.0, self.rows[source].S + row.S / 2)
            super()._free(i, float(r.data["free"]["after_fight"]), 0.0)
            self._no_base()
        elif act == "feint":
            a = strength * (self.plan_of("send") or r.data["front"]["send"])
            if source is not None:
                self.rows[source].S -= a
            row.st, row.source, row.steps, row.A = "threatened", -1 if source is None else source, 0, a
            m["feints"][i], m["warnings"] = [source, a], 0
        self._pay(act, i, d["cost"][act], active)

    # -- what happens to him

    def _begin(self, i, row):
        super()._begin(i, row)
        if i in self.mind["bosses"]:
            self.mind["bosses"].remove(i)
            row.A += 10 / self.rules.data["live"]["zombies_per_point"]       # a boss counts ten zombies

    def _fight(self, i, row, players):
        m = self.mind
        if m["feints"][i]:
            row.steps += 1
            if row.steps * STEP < self.data["time"]["feint_s"]:
                return
            source, a = m["feints"][i]
            m["feints"][i] = None
            if source is not None and not self.rows[source].free:
                self.rows[source].S = min(100.0, self.rows[source].S + a)
            row.st, row.A, row.calm = "free", 0.0, self.t + self.data["time"]["calm_s"]
            self._sees(i)
            m["over"] = self.t
            self._event()
            for squad in self.squads:
                if squad[1] == "defend" and squad[2] == i:
                    self.met -= 1                  # it went there for nothing: no defence
                    m["fooled"] += 1
                    self._rest(squad)
            return
        losses = len(self.losses)
        super()._fight(i, row, players)
        if row.st == "assault":
            return
        m["over"] = self.t
        self._event()
        if len(self.losses) == losses:
            self._sees(i)
            return
        m["pictures"][i], m["freed"] = None, []
        if self.present > 0:
            m["lost"] = [t for t in m["lost"] if self.t - t <= self.data["time"]["regroup_s"]] + [self.t]
            if len(m["lost"]) >= 2:
                more = max(0.0, self.day_wait or 0) * self.data["regroup"]
                m["lost"], m["regroup"] = [], self.t + more
                self.day_wait = (self.day_wait or 0) + more

    def _free(self, i, people, wall):
        m = self.mind
        super()._free(i, people, wall)
        self._no_base()
        m["pictures"][i] = None
        self._event()
        m["freed"] = [t for t in m["freed"] if self.t - t < self.data["time"]["falls_h"] * HOUR] + [self.t]
        if len(m["freed"]) >= self.data["falls"]:
            self._falls()

    def _no_base(self):
        """Players freed the base of a warning: the attack does not come."""
        self.mind["feints"] = [f if row.fight else None for f, row in zip(self.mind["feints"], self.rows)]
        self.mind["bosses"] = [i for i in self.mind["bosses"] if self.rows[i].fight]

    def _gap_random(self):
        x = super()._gap_random()
        return 1 + (x - 1) / 6 if self.person.get("steady") else x

    def _falls(self):
        """The next commander comes, and the players have some quiet minutes."""
        self._next_commander()
        self.quiet = max(self.quiet, self.t + self.data["time"]["change_s"])


def make_war(rules, seed=0, variant=None, *args, **more):
    return (Led if (variant or {}).get("led") else War)(rules, seed, variant, *args, **more)


# --- start states -----------------------------------------------------------------------------------------------------

def set_free(war, ids, people=30.0, wall=20.0):
    """These sectors are free, all others are held at their upper limit."""
    r = war.rules
    for i in ids:
        row = war.rows[i] = Row()
        row.st, row.people, row.wall, row.level = "free", people, wall, 1
    war.changed()
    share = war.free_count() / r.n
    for i, row in enumerate(war.rows):
        if row.st == "held":
            row.S = min(100.0, r.held_cap[i] + r.data["held"]["limit_free"] * share * share)


def start_state(war):
    front = war.rules.data["front"]
    for i in range(war.rules.n):
        war.rows[i] = Row()
    set_free(war, [war.rules.index[k] for k in front["start"]], front["start_defence"] / 2, front["start_defence"] / 2)


def full_guns(rules, kinds, spare):
    return [[k, rules.data["turrets"][k]["box"], spare, float(rules.data["turrets"][k]["health"])] for k in kinds]


GUNS = [[], ["mg"], ["mg", "broom"], None, ["mg", "broom", "mg", "broom"]]


def night_state(war, free=14, defence=50, guns=0, spare=0, few=None, others=(30.0, 20.0), gates=False, level=1):
    """The state of #92 when the last player leaves. few = only so many front sectors have the turrets and D 100."""
    r = war.rules
    set_free(war, r.by_distance[:free], *others)
    if gates:
        places = [i for i, s in enumerate(r.sectors) if s["gate"]]
    else:
        places = [i for i in r.by_distance if war.front(i)]
    chosen = places if few is None else places[:few]
    war.groups = [[0, 4]]              # the players who left
    people = {0: 0.0, 50: 30.0, 60: 30.0, 100: 60.0}[defence]
    for i in chosen:
        row = war.rows[i]
        row.people, row.wall = people, defence - people
        row.turrets = full_guns(r, GUNS[guns], spare)
        row.armed = few is not None
        row.level = level
    return chosen, [i for i in places if i not in chosen]


# --- runs -------------------------------------------------------------------------------------------------------------

def run_empty(rules, seed, variant, state, hours, from_grace=False, visit=None):
    """An empty server. The free sectors, and which of the marked sectors still stand, at each hour of the list.

    from_grace: hour 0 is the start of the grace, as in the tables of #92. Else it is the last second of the players.
    visit: [every so many minutes, minutes], one player who only stands there."""
    war = make_war(rules, seed, variant)
    groups = night_state(war, **state)
    war.last = -rules.data["front"]["active_s"] if from_grace else 0
    war.away = from_grace
    out = {"free": [], "stand": [], "rounds": [], "dead": [], "assaults": []}
    fallen = set()
    for hour in hours:
        while war.t < hour * HOUR:
            war.step(1 if visit and (war.t >= visit[0] * 60 or visit[0] == visit[1]) and war.t % (visit[0] * 60) < visit[1] * 60 else 0)
        fallen |= {x[1] for x in war.losses}
        out["free"].append(war.free_count())
        out["stand"].append([sum(i not in fallen for i in g) for g in groups])
        out["rounds"].append(dict(war.rounds))
        out["dead"].append(war.dead)
        out["assaults"].append(war.assaults)
    out["of"] = [len(g) for g in groups]
    out["floor"] = next((x[0] / HOUR for k, x in enumerate(war.losses) if state.get("free", 14) - k - 1 <= 6), None)
    out["levels"] = war.top_levels
    return out


def run_campaign(rules, seed, variant, players, times, days, skill="mid", arm="last", free=None, stop=True, guests=None, days_on=None, answer=False, relog=0):
    """The same evening each day. times = [[start, end], ...] in hours of the day. The run ends with the victory.
    guests: [day, players], strangers who play on this day too and then never come back.
    days_on: the days with an evening, None = each day.
    answer: a squad leaves an attempt when a place falls without help. False: it finishes the attempt first. "never": nobody defends.
    relog: the players go for 20 s each so many minutes, but not while they arm places."""
    war = make_war(rules, seed, variant, skill, arm, answer)
    start_state(war)
    if free:
        set_free(war, rules.by_distance[:free])
    out = {"evenings": []}
    left, played = None, 0
    for day in range(days):
        for begin, end in times if days_on is None or day in days_on else ():
            while war.t < (day * 24 + begin) * HOUR:
                war.step()
            one = {"day": day, "start": war.free_count(), "away_h": 0, "recovered_min": None}
            if left:
                fallen = {x[1] for x in war.losses[left["losses"]:]}
                one["away_h"] = (war.t - left["t"]) / HOUR
                one["fell"] = len(war.losses) - left["losses"]
                one["armed"] = [sum(i not in fallen for i in left["armed"]), len(left["armed"])]
                one["bare"] = [sum(i not in fallen for i in left["bare"]), len(left["bare"])]
                one["dead_away"] = war.dead - left["dead"]
                one["rounds_away"] = {k: v - left["rounds"].get(k, 0) for k, v in war.rounds.items()}
            for row in war.rows:
                row.armed = False
            before = {k: getattr(war, k) for k in ("ls", "dead", "boxes", "gained", "met_there", "met", "met_held")}
            losses = len(war.losses)
            came = war.t
            war.evening(players, round((end - begin) * HOUR))
            while war.t < came + (end - begin) * HOUR and not (stop and war.won is not None):
                gone = relog and war.plan is None and war.t > came and (war.t - came) % (relog * 60) == 0
                war.step(0 if gone else players)
                if left and one["recovered_min"] is None and war.free_count() >= left["free"]:
                    one["recovered_min"] = (war.t - came) / 60
            played += war.t - came
            war.leave()
            if guests and day == guests[0]:
                war.groups.append([war.t, guests[1]])
            one.update({k: getattr(war, k) - v for k, v in before.items()})
            one["lost"] = len(war.losses) - losses
            one["end"] = war.free_count()
            one["safe"] = sum(war.safe_land(i) for i in range(rules.n))
            out["evenings"].append(one)
            if stop and war.won is not None:
                break
            front = [i for i in range(rules.n) if war.front(i)]
            left = {"t": war.t, "free": one["end"], "losses": len(war.losses), "dead": war.dead, "rounds": dict(war.rounds),
                    "armed": [i for i, x in enumerate(war.rows) if x.armed and x.free],
                    "bare": [i for i in front if not war.rows[i].armed]}
        if stop and war.won is not None:
            break
    while war.t < days * DAY and not (stop and war.won is not None):
        war.step()
    out["won_h"] = None if war.won is None else war.won / HOUR
    out["hours"] = war.hours
    out["losses"] = {}
    for _, _, cause, armed in war.losses:
        key = cause + (" armed" if armed else "")
        out["losses"][key] = out["losses"].get(key, 0) + 1
    out["hours_played"] = played / HOUR
    for k in ("gained", "tries", "assaults", "met", "met_held", "dead", "ls", "boxes", "rounds", "stands", "top_levels", "sent_boxes", "finals", "met_there"):
        out[k] = getattr(war, k)
    return out


# --- the studies ------------------------------------------------------------------------------------------------------

HOURS = [8, 12, 22, 24, 48, 72, 240]
TABLE_NIGHTS = [   # the text, the state, free sectors at 8, 12, 24, 48 h, part of the front that stands at 8, 12, 24 h
    ("D 50, no turret", {}, (8, 6, 6, 6), (20, 2, 0)),
    ("D 50, 1 turret", {"guns": 1}, (9, 7, 6, 6), (29, 6, 0)),
    ("D 50, 2 turrets", {"guns": 2}, (10, 8, 6, 6), (45, 22, 0)),
    ("D 50, 4 turrets", {"guns": 4}, (11, 9, 6, 6), (60, 42, 0)),
    ("D 50, 2 turrets, 2 spare boxes", {"guns": 2, "spare": 2}, (11, 10, 6, 6), (65, 50, 2)),
    ("D 50, 4 turrets, 2 spare boxes", {"guns": 4, "spare": 2}, (12, 11, 8, 6), (79, 68, 32)),
    ("D 100, no turret", {"defence": 100}, (12, 10, 7, 6), (70, 58, 9)),
    ("D 100, 4 turrets, 2 spare boxes", {"defence": 100, "guns": 4, "spare": 2}, (13, 12, 9, 6), (86, 76, 46)),
    ("D 0, 4 turrets, 2 spare boxes", {"defence": 0, "guns": 4, "spare": 2}, (9, 6, 6, 6), (38, 7, 0)),
    ("4 sectors with D 100, 2 turrets, 2 spare boxes", {"defence": 100, "guns": 2, "spare": 2, "few": 4}, None, (100, 88, 22)),
]
TABLE_GATES = [    # all 29 free, the gates have turrets: free sectors at 8, 12, 24, 36, 48 h
    ("D 50, no turret", {}, (24, 21, 13, 7, 6)),
    ("D 50, 1 turret", {"guns": 1}, (25, 22, 14, 8, 6)),
    ("D 50, 2 turrets", {"guns": 2}, (26, 23, 15, 8, 6)),
    ("D 50, 4 turrets", {"guns": 4}, (27, 24, 16, 10, 6)),
    ("D 50, 4 turrets, 2 spare boxes", {"guns": 4, "spare": 2}, (28, 27, 19, 12, 8)),
    ("D 100, no turret", {"defence": 100}, (27, 26, 18, 11, 6)),
    ("D 100, 4 turrets, 2 spare boxes", {"defence": 100, "guns": 4, "spare": 2}, (28, 27, 20, 13, 9)),
]
TABLE_PLAYERS = [  # free sectors at 0, 2, 4, 8, 24, 48 h. The model of the players is fitted to these lines
    ("1, start state", 1, 48, None, (9, 11, 13, 15, 16, 15)),
    ("2, start state", 2, 48, None, (9, 12, 14, 16, 17, 17)),
    ("4, start state", 4, 48, None, (9, 13, 16, 18, 19, 19)),
    ("8, start state", 8, 48, None, (9, 16, 21, 25, 28, 28)),
    ("4, all free", 4, 48, 29, (29, 26, 24, 21, 20, 20)),
    ("4 for 3 h each evening", 4, 3, None, (9, 13, 14, 12, 8, 8)),
    ("2 for 2 h each evening", 2, 2, None, (9, 12, 11, 9, 6, 6)),
]
FORT = {"defence": 100, "guns": 2, "spare": 2, "others": (30.0, 0.0)}
EMPTY = {
    "four": ("14 free, 4 armed sectors (D 100, 2 turrets, 2 spare boxes), the others without a wall", dict(FORT, few=4)),
    "walls": ("14 free, the same 4 armed sectors, all others with D 100 and no turret", dict(FORT, few=4, others=(60.0, 40.0))),
    "two": ("14 free, 2 armed sectors: the limit of #137 for two players", dict(FORT, few=2)),
    "usual": ("14 free, D 50, no turret", {}),
    "all": ("29 free, D 60, no turret", {"free": 29, "gates": True, "defence": 60, "others": (30.0, 30.0)}),
}
CAMPAIGNS = {      # the text, players, hours of the day, days
    "1x1": ("1 player, 1 h a day", 1, [[0, 1]], 14),
    "2x2": ("2 players, 2 h a day", 2, [[0, 2]], 14),
    "2x2x2": ("2 players, 2 h twice a day (8 h and 12 h away)", 2, [[0, 2], [10, 12]], 14),
    "4x3": ("4 players, 3 h a day", 4, [[0, 3]], 14),
    "8x4": ("8 players, 4 h a day", 8, [[0, 4]], 14),
    "4x24": ("4 players without a break", 4, [[0, 24 * 7]], 1),
    "8x24": ("8 players without a break", 8, [[0, 24 * 7]], 1),
    "20x24": ("20 players without a break", 20, [[0, 24 * 7]], 1),
}


def _job(job):
    kind, args = job
    rules = _job.rules = getattr(_job, "rules", None) or load_rules()
    return run_empty(rules, *args) if kind == "empty" else run_campaign(rules, *args)


class Pool:
    """Runs jobs in several processes. The order of the results is the order of the jobs."""

    def __init__(self, jobs):
        self.pool = ProcessPoolExecutor(jobs) if jobs > 1 else None

    def run(self, jobs):
        return list(self.pool.map(_job, jobs, chunksize=4) if self.pool else map(_job, jobs))


def spread(values):
    v = sorted(values)
    n = len(v)
    return {"median": statistics.median(v), "p10": v[n // 10], "p90": v[min(n - 1, 9 * n // 10)], "mean": round(statistics.fmean(v), 3)}


def share(pairs):
    """[[stood, of], ...] in per cent, None without a case."""
    of = sum(p[1] for p in pairs)
    return round(100 * sum(p[0] for p in pairs) / of) if of else None


def study_tables(pool, seeds):
    out = {"nights": [], "gates": [], "players": []}
    for name, state, free, stand in TABLE_NIGHTS:
        runs = pool.run([("empty", (s, {}, state, [8, 12, 24, 48], True)) for s in range(seeds)])
        out["nights"].append({
            "name": name, "want": free, "got": [spread(r["free"][h] for r in runs)["median"] for h in range(4)],
            "want_stand": stand, "got_stand": [share([[r["stand"][h][0], r["of"][0]] for r in runs]) for h in range(3)]})
    for name, state, free in TABLE_GATES:
        runs = pool.run([("empty", (s, {}, dict(state, free=29, gates=True), [8, 12, 24, 36, 48], True)) for s in range(seeds)])
        out["gates"].append({"name": name, "want": free, "got": [spread(r["free"][h] for r in runs)["median"] for h in range(5)]})
    runs = pool.run([("empty", (s, {}, {"free": 29, "others": (30.0, 30.0)}, [72], True)) for s in range(seeds)])
    out["floor"] = {"want": [35, 39, 43], "got": spread(r["floor"] for r in runs), "in_24_to_48": sum(24 <= r["floor"] <= 48 for r in runs) / seeds}
    for name, players, hours, free, want in TABLE_PLAYERS:
        runs = pool.run([("campaign", (s, {}, players, [[0, hours]], 1 if hours > 24 else 3, "mid", "no", free, False)) for s in range(seeds)])
        for r in runs:
            r["hours"].append(r["evenings"][-1]["end"])
        out["players"].append({"name": name, "want": want, "got": [spread(r["hours"][h] for r in runs)["median"] for h in (0, 2, 4, 8, 24, 48)]})
    cells = [abs(a - b) for t in ("nights", "gates", "players") for row in out[t] if row["want"] for a, b in zip(row["want"], row["got"])]
    out["cells"], out["within_1"], out["largest"] = len(cells), sum(c <= 1 for c in cells), max(cells)
    return out


def study_empty(pool, seeds):
    out = []
    extra = [("four", v, dict(EMPTY["four"][1], level=n), f"at level {n}") for n in (3, 4) for v in ("levels", "both")]
    visits = {f"with a visit of {n} min every {every} min": [every, n] for every, n in ((70, 6), (60, 4))}
    extra += [("four", v, EMPTY["four"][1], note) for note in visits for v in ("current", "both")]
    cases = [(key, v, EMPTY[key][1], "") for key in EMPTY for v in VARIANTS] + extra
    for key, variant, state, note in cases:
        runs = pool.run([("empty", (s, VARIANTS[variant], state, HOURS, False, visits.get(note))) for s in range(seeds)])
        row = {"state": key, "variant": variant, "note": note, "hours": {}, "seeds": seeds}
        for k, hour in enumerate(HOURS):
            row["hours"][hour] = {
                "free": spread(r["free"][k] for r in runs),
                "armed": share([[r["stand"][k][0], r["of"][0]] for r in runs]) if "few" in state else None,
                "bare": share([[r["stand"][k][1], r["of"][1]] for r in runs]) if "few" in state else None,
                "all_armed": sum(r["stand"][k][0] == r["of"][0] for r in runs) if "few" in state else None,
                "dead": spread(r["dead"][k] for r in runs)["median"],
                "assaults": spread(r["assaults"][k] for r in runs)["median"],
                "rounds": {g: spread(r["rounds"][k].get(g, 0) for r in runs)["median"] for g in ("broom", "mg")}}
        row["floor"] = [r["floor"] for r in runs]
        row["floor_runs"] = sum(r["floor"] is not None for r in runs)
        # the horde takes no land any more: nothing falls between 24 and 72 h although it could
        day, later = HOURS.index(24), HOURS.index(72)
        late = [r["free"][day] - r["free"][later] for r in runs if r["free"][day] > 6]
        row["late_losses"] = round(statistics.fmean(late), 2) if late else None
        row["horde_stopped"] = bool(late) and statistics.median(late) == 0
        out.append(row)
    return out


def summary(runs):
    """What the campaigns of one case have in common."""
    n = len(runs)
    evenings = [e for r in runs for e in r["evenings"]]
    later = [e for e in evenings if e.get("away_h")]
    won = sorted(r["won_h"] for r in runs if r["won_h"] is not None)

    def at(k, key):
        # after a victory the campaign is over: all 29 sectors are free
        return spread(r["evenings"][k][key] if k < len(r["evenings"]) else 29 for r in runs)

    count = max(len(r["evenings"]) for r in runs)
    kept = [e2["start"] - e1["start"] for r in runs for e1, e2 in zip(r["evenings"], r["evenings"][1:])]
    out = {
        "runs": n, "won": len(won), "won_h": won, "won_evening": spread(len(r["evenings"]) for r in runs if r["won_h"] is not None) if won else None,
        "start": [at(k, "start") for k in range(count)], "end": [at(k, "end") for k in range(count)],
        "gained": round(sum(e["gained"] for e in evenings) / len(evenings), 2),
        "lost_there": round(sum(e["lost"] for e in evenings) / len(evenings), 2),
        "tries_won": round(sum(r["gained"] for r in runs) / max(1, sum(r["tries"] for r in runs)), 2),
        "fights_held": round(sum(r["met_held"] for r in runs) / max(1, sum(r["met"] for r in runs)), 2),
        "stands": round(sum(r["stands"] for r in runs) / n, 2),
        "losses": {k: round(sum(r["losses"].get(k, 0) for r in runs) / n, 2) for k in sorted({k for r in runs for k in r["losses"]})},
        "no_loss_runs": sum(not r["losses"] for r in runs),
        "dead": round(sum(r["dead"] for r in runs) / len(evenings), 1),
        "ls": round(sum(e["ls"] for e in evenings) / len(evenings)),
        "boxes": round(sum(e["boxes"] for e in evenings) / len(evenings), 1),
        "rounds": {g: round(sum(r["rounds"].get(g, 0) for r in runs) / len(evenings)) for g in ("broom", "mg")},
        "levels": [round(sum(r["top_levels"][k] for r in runs) / n, 2) for k in range(5)],
        "sent_boxes": round(sum(r["sent_boxes"] for r in runs) / n, 1),
    }
    total = sum(out["losses"].values())
    out["unavoidable"] = round(100 * sum(v for k, v in out["losses"].items() if k.startswith("second") or k == "away armed") / total) if total else 0
    if later:
        back = [e["recovered_min"] for e in later]
        out.update({
            "away_h": sorted({round(e["away_h"], 1) for e in later}),
            "fell": round(statistics.fmean(e["fell"] for e in later), 2),
            "armed": share([e["armed"] for e in later]), "bare": share([e["bare"] for e in later]),
            "armed_by_h": {h: share([e["armed"] for e in later if round(e["away_h"], 1) == h]) for h in sorted({round(e["away_h"], 1) for e in later})},
            "progress": round(statistics.fmean(kept), 2), "progress_first_5": round(statistics.fmean(
                e2["start"] - e1["start"] for r in runs for e1, e2 in list(zip(r["evenings"], r["evenings"][1:]))[:5]), 2),
            "recovered": round(100 * sum(b is not None for b in back) / len(back)),
            "recovered_min": round(statistics.median(b for b in back if b is not None)) if any(b is not None for b in back) else None,
            "dead_away": round(statistics.fmean(e["dead_away"] for e in later), 1),
            "rounds_away": {g: round(statistics.fmean(e["rounds_away"].get(g, 0) for e in later)) for g in ("broom", "mg")}})
    return out


def study_campaign(pool, seeds):
    cases = [(c, v, VARIANTS[v], "mid", "last", "main") for c in CAMPAIGNS for v in VARIANTS]
    cases += [(c, v, VARIANTS[v], "mid", arm, "arms") for c in ("2x2", "4x3") for v in VARIANTS for arm in ("no", "none")]
    cases += [(c, v, VARIANTS[v], skill, "last", "skill") for c in ("2x2", "4x3", "8x24") for v in VARIANTS for skill in ("low", "high")]
    cases += [(c, v, dict(VARIANTS[v], routes=True), "mid", "last", "routes") for c in ("2x2", "4x3") for v in VARIANTS]
    cases += [("20x24", v, dict(VARIANTS[v], attempts=2), "mid", "last", "attempts") for v in VARIANTS]
    out = []
    for case, variant, rule, skill, arm, study in cases:
        _, players, times, days = CAMPAIGNS[case]
        runs = pool.run([("campaign", (s, rule, players, times, days, skill, arm)) for s in range(seeds)])
        row = {"study": study, "case": case, "variant": variant, "skill": skill, "arm": arm, "routes": bool(rule.get("routes"))}
        row.update(summary(runs))
        row["seed_end"] = [r["evenings"][-1]["end"] for r in runs]
        out.append(row)
        print(f"{study:7}{case:7}{variant:9}{skill:5}", "won", row["won"], "start", [x["median"] for x in row["start"][:6]], file=sys.stderr)
    return out


GROUPS = {         # the text, players, hours of the day, days, the target for the evenings to the victory
    "1x1": ("1 player, 1 h", 1, [[0, 1]], 60, None),
    "1x2": ("1 player, 2 h", 1, [[0, 2]], 45, None),
    "2x2": ("2 players, 2 h", 2, [[0, 2]], 45, (1, 25)),
    "4x3": ("4 players, 3 h", 4, [[0, 3]], 40, (7, 14)),
    "8x4": ("8 players, 4 h", 8, [[0, 4]], 21, (4, 14)),
    "20x24": ("20 players without a break", 20, [[0, 24 * 7]], 1, None),
}
PARTS = {          # the proposal without one rule or one value, or with one rule more
    "without rule 1, the clocks and the visit": {"two_clocks": None},
    "without rule 2, safe land": {"keep_h": None, "final_safe": None},
    "rule 2, but safe land makes the attacks faster": {"calm_safe_land": None},
    "without rule 3, the night by group": {"night_gap_min": None},
    "without rule 4, the final operation": {"final_safe": None},
    "with the old size of an attack": {"send": None},
    "with the old evening": {"f_base": None},
    "with the slower clock": {"clock": True},
    "with the levels": {"levels": True},
    "without the rounds of the squads": {"squad": None},
    "with the weak neighbour and the routes of the server": NIGHT,
    "with the commander of the horde": {"led": True},
    "with 900 rounds for a squad": {"squad": SQUAD | {"rounds": 900}},
}


def progress(runs, group):
    """How a group goes on from evening to evening."""
    _, _, _, days, target = GROUPS[group]
    n = len(runs)
    won = [r for r in runs if r["won_h"] is not None]
    days_of = lambda r: len({e["day"] for e in r["evenings"]})     # two shifts of one day count once
    evenings = [days_of(r) for r in won]
    steps = [b["start"] - a["start"] for r in runs for a, b in zip(r["evenings"], r["evenings"][1:])]
    still = []                                  # the longest row of evenings without a new best start
    for r in runs:
        best = longest = row = 0
        for e in r["evenings"]:
            row = 0 if e["start"] > best else row + 1
            best, longest = max(best, e["start"]), max(longest, row)
        still.append(longest)

    def at(k, key):
        first = [[e for x, e in zip([None, *r["evenings"]], r["evenings"]) if x is None or x["day"] != e["day"]] for r in runs]
        return statistics.median(f[k][key] if k < len(f) else 29 for f in first)

    armed = [e["armed"] for r in runs for e in r["evenings"] if e.get("away_h")]
    hours = sum(r["hours_played"] for r in runs)
    every = [e for r in runs for e in r["evenings"]]
    return {"with_assault": round(100 * sum(e["met_there"] > 0 for e in every) / len(every)),
            "met": round(sum(e["met"] for e in every) / len(every), 2),
            "met_held": share([[sum(e["met_held"] for e in every), sum(e["met"] for e in every)]]),
            "gained": round(sum(e["gained"] for e in every) / len(every), 2),
            "fell": round(statistics.fmean(e["fell"] for e in every if "fell" in e), 2) if any("fell" in e for e in every) else None,
            "lost_evening": round(sum(e["lost"] for e in every) / len(every), 2),
            "free_at_victory": statistics.median(r["evenings"][-1]["end"] for r in won) if won else None,
            "runs": n, "won": len(won), "evenings": spread(evenings) if won else None, "min": min(evenings, default=None), "max": max(evenings, default=None),
            "won_h": spread(round(r["won_h"], 1) for r in won) if won else None,
            "in_target": sum(target[0] <= e <= target[1] for e in evenings) if target else None,
            "start": {k + 1: at(k, "start") for k in (1, 2, 3, 4, 6, 9, 13, 19, 24, 39) if k < days},
            "up": round(100 * sum(x > 0 for x in steps) / len(steps)) if steps else None,
            "down": round(100 * sum(x < 0 for x in steps) / len(steps)) if steps else None,
            "step": round(statistics.fmean(steps), 2) if steps else None, "still": spread(still),
            "armed": share(armed), "lost_there": round(sum(v for r in runs for k, v in r["losses"].items() if not k.startswith(("away", "final"))) / hours, 2),
            "finals": round(sum(r["finals"] for r in runs) / len(won), 2) if won else None,
            "tries_won": share([[sum(r["gained"] for r in runs), sum(r["tries"] for r in runs)]]),
            "assaults_h": round(sum(r["met_there"] for r in runs) / hours, 2), "finals_lost": round(sum(r["losses"].get("final", 0) for r in runs) / n, 2),
            "no_loss_runs": sum(not any(not k.startswith(("away", "final")) for k in r["losses"]) for r in runs)}


def study_proposal(pool, seeds):
    out = {"groups": [], "parts": [], "empty": [], "exploits": []}

    def campaign(group, rule, skill="mid", arm="last", **more):
        _, players, times, days, _ = GROUPS[group]
        days = more.pop("days", days)
        times = more.pop("times", times)
        players = more.pop("players", players)
        return pool.run([("campaign", (s, rule, players, times, days, skill, arm, None, True, more.get("guests"), more.get("days_on"), more.get("answer", True), more.get("relog", 0)))
                         for s in range(seeds)])

    for group in GROUPS:
        for name, rule in (("current", {}), ("both", VARIANTS["both"]), ("proposal", PROPOSAL)):
            for skill in SKILLS if name == "proposal" else ("mid",):
                out["groups"].append({"group": group, "variant": name, "skill": skill} | progress(campaign(group, rule, skill), group))
        for name, change in PARTS.items():
            out["parts"].append({"group": group, "part": name} | progress(campaign(group, PROPOSAL | change), group))
        print("proposal", group, file=sys.stderr)
    visits = [None, [70, 6], [100, 35], [75, 31], [10, 1], [6, 5], [HOURS[-1] * 60, HOURS[-1] * 60]]      # the last one stands there all the time
    for state in ("four", "usual", "all"):
        for name, rule in (("both", VARIANTS["both"]), ("proposal", PROPOSAL), ("proposal without the visit rule", PROPOSAL | {"two_clocks": None})):
            for visit in visits if state == "four" else visits[:1]:
                runs = pool.run([("empty", (s, rule, EMPTY[state][1], HOURS, False, visit)) for s in range(seeds)])
                out["empty"].append({"state": state, "variant": name, "visit": visit, "hours": {h: {
                    "free": spread(r["free"][k] for r in runs), "first": share([[r["stand"][k][0], r["of"][0]] for r in runs]),
                    "others": share([[r["stand"][k][1], r["of"][1]] for r in runs])} for k, h in enumerate(HOURS)}})
    base = PROPOSAL
    four = {"night_gap_min": [[1, dict(load_rules().data["proposal"]["night_gap_min"])[4]]]}
    for name, group, rule, more in (
            ("2 players who do not arm places", "2x2", base, {"arm": "no"}), ("2 players without turrets", "2x2", base, {"arm": "none"}),
            ("4 players who do not arm places", "4x3", base, {"arm": "no"}), ("4 players without turrets", "4x3", base, {"arm": "none"}),
            ("2 players, and 8 guests on evening 3", "2x2", base, {"guests": [2, 8]}),
            ("1 player, 2 h, with a new login each 29 min", "1x2", base, {"relog": 29}),
            ("2 players with a new login each 29 min", "2x2", base, {"relog": 29}),
            ("1 player, 2 h, who ignores the warnings", "1x2", base, {"answer": False}),
            ("2 players who ignore the warnings", "2x2", base, {"answer": False}),
            ("4 players who ignore the warnings", "4x3", base, {"answer": False}),
            ("2 players of low skill who ignore the warnings", "2x2", base, {"answer": False, "skill": "low"}),
            ("1 player, 2 h, who never defends", "1x2", base, {"answer": "never"}), ("2 players who never defend", "2x2", base, {"answer": "never"}),
            ("4 players who never defend", "4x3", base, {"answer": "never"}),
            ("2 players of low skill who never defend", "2x2", base, {"answer": "never", "skill": "low"}),
            ("2 players of low skill who do not arm places", "2x2", base, {"arm": "no", "skill": "low"}),
            ("4 players of low skill who never defend", "4x3", base, {"answer": "never", "skill": "low"}),
            ("4 players of low skill who do not arm places", "4x3", base, {"arm": "no", "skill": "low"}),
            ("8 people in 4 shifts of 2 players, 1 h each", "8x4", base, {"players": 2, "times": [[k, k + 1] for k in range(4)]}),
            ("4 people in 2 shifts of 3 h, the rule counts the largest number at one time", "4x3", base, {"players": 2, "times": [[0, 3], [3, 6]]}),
            ("4 people in 2 shifts of 3 h, the rule counts different people", "4x3", base | four, {"players": 2, "times": [[0, 3], [3, 6]]}),
            ("2 players each second evening", "2x2", base, {"days": 90, "days_on": list(range(0, 90, 2))}),
            ("4 players each second evening", "4x3", base, {"days": 80, "days_on": list(range(0, 80, 2))})):
        runs = campaign(group, rule, **more)
        out["exploits"].append({"name": name, "group": group} | progress(runs, group))
    for group in ("4x3", "8x4"):
        runs = campaign(group, base, days=11, days_on=[0])
        out["exploits"].append({"name": "one evening, then nobody", "group": group, "free": {h: spread(r["hours"][h] for r in runs) for h in (24, 48, 240)}})
    return out


# --- output -----------------------------------------------------------------------------------------------------------

def md(head, rows):
    text = lambda x: "-" if x is None else f"{x:g}" if isinstance(x, float) else str(x)
    return "\n".join(["| " + " | ".join(head) + " |", "|" + " --- |" * len(head)] + ["| " + " | ".join(map(text, r)) + " |" for r in rows]) + "\n"


def cell(s):
    return f"{s['median']:g} ({s['p10']:g} to {s['p90']:g})"


def pairs(want, got):
    return [f"{a} / {b:g}" for a, b in zip(want, got)]


def report(results):
    out = [f"# Results of tools/war_sim.py\n\nSeeds for each line: {results['seeds']}. Steps of {STEP} s. A simulation, no measurement in the game.\n"]
    if "tables" in results:
        t = results["tables"]
        out.append(f"## The tables of #92\n\nEach cell: #92 / this tool, medians. {t['within_1']} of {t['cells']} medians differ by at most 1 sector. "
                   f"The largest difference is {t['largest']:g}.\n")
        out.append(md(["Empty server, 14 free", "8 h", "12 h", "24 h", "48 h", "stand 8 h, %", "stand 12 h, %", "stand 24 h, %"],
                      [[r["name"], *(pairs(r["want"], r["got"]) if r["want"] else [f"{g:g}" for g in r["got"]]), *pairs(r["want_stand"], r["got_stand"])] for r in t["nights"]]))
        out.append(md(["Empty server, 29 free, in each gate", "8 h", "12 h", "24 h", "36 h", "48 h"], [[r["name"], *pairs(r["want"], r["got"])] for r in t["gates"]]))
        f = t["floor"]
        out.append(f"29 free, D 60, no turret: the floor comes after {f['got']['median']:.0f} h ({f['got']['p10']:.0f} to {f['got']['p90']:.0f}). "
                   f"#113 has 39 h (35 to 43). {f['in_24_to_48']:.0%} of the runs are between 24 and 48 h.\n")
        out.append(md(["Active players", "0 h", "2 h", "4 h", "8 h", "24 h", "48 h"], [[r["name"], *pairs(r["want"], r["got"])] for r in t["players"]]))
    if "empty" in results:
        out.append("## Empty server\n\nHour 0 is the second when the last player leaves.\n")
        for key, (text, _) in EMPTY.items():
            rows = [r for r in results["empty"] if r["state"] == key]
            out.append(f"### {text}\n")
            out.append(md(["Free sectors", *(f"{h} h" for h in HOURS), "Horde stopped"],
                          [[f"{r['variant']} {r['note']}", *(cell(r["hours"][h]["free"]) for h in HOURS), "yes" if r["horde_stopped"] else "no"] for r in rows]))
            if key in ("four", "walls", "two"):
                out.append(md(["Survival, armed / other front sectors, %", *(f"{h} h" for h in HOURS), "Runs where all armed stand at 8 h"],
                              [[f"{r['variant']} {r['note']}", *(f"{r['hours'][h]['armed']} / {r['hours'][h]['bare']}" for h in HOURS), r["hours"][8]["all_armed"]] for r in rows]))
            out.append(md(["At 24 h", "Assaults", "People lost", "Rounds Broom", "Rounds machine gun", "Runs at the floor in 240 h", "Hours to the floor"],
                          [[f"{r['variant']} {r['note']}", *(r["hours"][24][k] for k in ("assaults", "dead")), r["hours"][24]["rounds"]["broom"],
                            r["hours"][24]["rounds"]["mg"], r["floor_runs"],
                            cell(spread(round(h) for h in r["floor"] if h is not None)) if r["floor_runs"] else "-"] for r in rows]))
    if "campaign" in results:
        rows = results["campaign"]
        main = [r for r in rows if r["study"] == "main"]
        out.append("## Campaigns\n\nEach evening the players arm their places before they leave. A campaign ends with the victory or after the last day.\n")
        for case, (text, _, times, days) in CAMPAIGNS.items():
            part = [r for r in main if r["case"] == case]
            out.append(f"### {text}\n")
            if days == 1:
                out.append(md(["Variant", "Victories", "Hours to the victory", "Sectors gained", "Sectors lost", "Lost, no squad possible, %", "Runs without a loss", "People lost", "Ls"],
                              [[r["variant"], r["won"], cell(spread(round(h, 1) for h in r["won_h"])) if r["won_h"] else "-", r["gained"], sum(r["losses"].values()), r["unavoidable"], r["no_loss_runs"], r["dead"], r["ls"]] for r in part]))
                continue
            pick = [k for k in (1, 2, 4, 6, 13, 27) if k < max(len(r["start"]) for r in part)]
            out.append(md(["Free at the start of evening", *(str(k + 1) for k in pick), "Victories", "Evenings to the victory"],
                          [[r["variant"], *(cell(r["start"][k]) if k < len(r["start"]) else "29" for k in pick), r["won"], cell(r["won_evening"]) if r["won_evening"] else "-"] for r in part]))
            out.append(md(["For each evening", "Gained", "Lost, players there", "Lost while away", "Progress, first 5", "Armed that stand, %", "Bare front that stands, %", "Lead back, % of evenings", "Lead back, min"],
                          [[r["variant"], *(r.get(k) for k in ("gained", "lost_there", "fell", "progress_first_5", "armed", "bare", "recovered", "recovered_min"))] for r in part]))
            out.append(md(["Costs for each evening", "Ls", "Boxes", "People lost", "People lost away", "Rounds Broom away", "Rounds machine gun away", "Unavoidable losses, %", "Level 3 / 4 reached"],
                          [[r["variant"], r["ls"], r["boxes"], r["dead"], r.get("dead_away"), r["rounds_away"]["broom"], r["rounds_away"]["mg"], r["unavoidable"], f"{r['levels'][3]:g} / {r['levels'][4]:g}"] for r in part]))
        out.append("### Causes of the losses, for each campaign\n")
        causes = sorted({k for r in main for k in r["losses"]})
        out.append(md(["Case", "Variant", *causes], [[r["case"], r["variant"], *(r["losses"].get(c, 0) for c in causes)] for r in main]))
        names = [("arms", "Players who do not arm places in the last minutes (no), or have no turrets (none)"), ("skill", "Another skill of the players"), ("routes", "With the supply routes of #157"),
                 ("attempts", "At most two attempts to free a sector at one time")]
        for study, title in names:
            out.append(f"### {title}\n")
            table = []
            for r in rows:
                if r["study"] == study:
                    base = next(b for b in main if b["case"] == r["case"] and b["variant"] == r["variant"])
                    k = min(6, len(r["start"]) - 1, len(base["start"]) - 1)
                    table.append([r["case"], r["variant"], r["skill"], r["arm"], *(f"{base.get(x) if x in base else '-'} / {r.get(x) if x in r else '-'}" for x in ("won", "gained", "fell", "progress_first_5", "armed")),
                                  f"{base['start'][k]['median']:g} / {r['start'][k]['median']:g}", f"{base['tries_won']} / {r['tries_won']}", f"{base['fights_held']} / {r['fights_held']}", f"{base['ls']} / {r['ls']}"])
            out.append("Each cell: the main run / this run.\n")
            out.append(md(["Case", "Variant", "Skill", "Arms", "Victories", "Gained", "Lost while away", "Progress, first 5", "Armed that stand, %", "Free, evening 7", "Attempts won", "Fights held", "Ls"], table))
    if "proposal" in results:
        out.append(report_proposal(results["proposal"]))
    out.append("## Assumptions\n\n" + "\n".join(f"- {a}" for a in ASSUMPTIONS) + "\n\n" + "Model of the players: `" + json.dumps(PLAYERS) + "`\n\nSkill: `" + json.dumps(SKILLS) + "`\n")
    return "\n".join(out)


def report_proposal(p):
    out = ["## The proposal for a campaign that a small group can finish\n\nThe section `proposal` of `data/war.json` instead of the levels and the clock of #156.\n"]

    def victory(r):
        return "-" if not r["won"] else f"{r['evenings']['median']:g} ({r['min']} to {r['max']})"

    for group, (text, _, _, days, target) in GROUPS.items():
        head = [r for r in p["groups"] if r["group"] == group]
        parts = [r for r in p["parts"] if r["group"] == group]
        out.append(f"### {text}, at most {days if days > 1 else 7} days\n")
        label = [(f"{r['variant']}, {r['skill']} skill", r) for r in head] + [(f"proposal {r['part']}", r) for r in parts]
        if days == 1:
            out.append(md(["Rules", "Victories", "Hours to the victory", "Assaults in an hour", "Sectors lost in an hour", "Runs without a loss"],
                          [[n, r["won"], cell(r["won_h"]) if r["won_h"] else "-", r["assaults_h"], r["lost_there"], r["no_loss_runs"]] for n, r in label]))
            continue
        keys = list(head[0]["start"])
        out.append(md(["Rules", *(f"Free, evening {k}" for k in keys), "Better than the last evening, %", "Worse, %", "Longest standstill, evenings",
                       "Free at the victory", "Victories", "Evenings to the victory", *([f"In {target[0]} to {target[1]}"] if target else []), "Armed that stand, %", "Assaults in an hour"],
                      [[n, *(r["start"][k] for k in keys), r["up"], r["down"], cell(r["still"]), r["free_at_victory"], r["won"], victory(r), *([r["in_target"]] if target else []),
                        r["armed"], r["assaults_h"]] for n, r in label]))
    out.append("### What the evening and the night do\n\nThe values are for one evening. \"Defended\" = the squad went there.\n")
    out.append(md(["Group", "Rules", "Assaults in an hour", "Evenings with an assault, %", "Defended", "Held of these, %", "Sectors gained", "Lost, players there", "Lost at night", "Armed that stand, %", "Final operations lost"],
                  [[GROUPS[r["group"]][0], f"{r['variant']}, {r['skill']} skill" if "variant" in r else f"proposal {r['part']}", r["assaults_h"], r["with_assault"], r["met"], r["met_held"], r["gained"],
                    r["lost_evening"], r["fell"], r["armed"], r["finals_lost"]] for r in p["groups"] + p["parts"] if r["group"] != "20x24"]))
    out.append("### Empty server\n\nA visit is one player who only stands there: [each so many minutes, minutes].\n")
    out.append(md(["State", "Rules", "Visit", *(f"Free, {h} h" for h in HOURS), "Front or armed that stand, 8 / 24 h, %", "Other front sectors, 8 / 24 h, %"],
                  [[r["state"], r["variant"], r["visit"], *(r["hours"][h]["free"]["median"] for h in HOURS), f"{r['hours'][8]['first']} / {r['hours'][24]['first']}",
                    f"{r['hours'][8]['others']} / {r['hours'][24]['others']}"] for r in p["empty"]]))
    out.append("### Ways round the rules\n")
    out.append(md(["Case", "Free, evening 5", "Evening 10", "Victories", "Evenings to the victory"],
                  [[r["name"], r["start"].get(5), r["start"].get(10), r["won"], victory(r)] for r in p["exploits"] if "won" in r]))
    out.append(md(["Case", "Group", "Free, 24 h", "48 h", "240 h"], [[r["name"], r["group"], *(cell(r["free"][h]) for h in (24, 48, 240))] for r in p["exploits"] if "free" in r]))
    return "\n".join(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("study", choices=["tables", "empty", "campaign", "proposal", "all"])
    parser.add_argument("--seeds", type=int, default=100)
    parser.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    parser.add_argument("--out", type=Path, default=ROOT / "build" / "war")
    args = parser.parse_args()
    pool = Pool(args.jobs)
    results = {"seeds": args.seeds, "rules": json.loads(DATA.read_text()), "players": PLAYERS, "skills": SKILLS, "assumptions": ASSUMPTIONS}
    for name, study in (("tables", study_tables), ("empty", study_empty), ("campaign", study_campaign),
                        ("proposal", study_proposal)):
        if args.study in (name, "all"):
            results[name] = study(pool, args.seeds)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "results.json").write_text(json.dumps(results, indent=1, sort_keys=True) + "\n")
    (args.out / "results.md").write_text(report(results))
    print((args.out / "results.md").read_text())


if __name__ == "__main__":
    main()
