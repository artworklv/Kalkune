class_name FarBattle
extends RefCounted
## One step of a fight that the server calculates in numbers (#155), as a list of events. The numbers of `battle` and its seed make the
## list, so each page has the same one. `Walk` is the function `place` of the server (`src/game/battles.rs`); tests/data/battle.json compares them.

enum { SHOT, KILL, GRENADE, DEATH, ATTACK, SHOUT, HOWL, CRY, CROWS }

const FIGURES := 20                ## the most zombies that show
const WALL := 22.0                 ## m: a figure stops this far from the strongpoint
const ROUND := 0.1                 ## s between two rounds of a burst
const LEAD := 3.0                  ## s: the rounds for a zombie begin so long before it falls
const FOR_ONE := 20                ## rounds for a zombie, where no zombie falls
const TRACER := 5                  ## one round in so many is a tracer
const GUNS := 4                    ## places that shoot
const FOUGHT := 0.7                ## the part of the last step that has the fight; the rest is its end
const LAST := 5                    ## single rounds after it

class Event:
	extends RefCounted
	var at: float                  ## s after the start of the step
	var kind: int
	var k := 0                     ## the figure that it is about
	var n := 0                     ## SHOT: the number of the round; ATTACK, SHOUT, HOWL, CRY: its number
	var gun := 0                   ## SHOT: the place of the gun
	var first := false             ## SHOT: the first round of a burst

var sector: String
var step: int
var seed: int
var at: float                      ## its start on the clock of the server
var s: float
var from: int                      ## the breach place
var z: Array[int]
var d: Array[int]
var men: int
var rounds: int
var end: String                    ## held, lost, "" = the fight goes on
var events: Array[Event] = []
var kills := PackedFloat64Array()  ## when each zombie falls, s


func _init(ev: Dictionary) -> void:
	sector = ev.sec
	step = int(ev.step)
	seed = int(ev.seed)
	at = ev.at
	s = ev.s
	from = int(ev.from)
	z = [int(ev.z[0]), int(ev.z[1])]
	d = [int(ev.d[0]), int(ev.d[1])]
	men = int(ev.men)
	rounds = int(ev.rounds) if men > 0 else 0
	end = str(ev.end) if ev.get("end") else ""
	_make()


# ---------------------------------------------------------------- the twins of the server

## The random part `n` of figure `k`: 0 to 1.
static func part(seed_: int, k: int, n: int) -> float:
	var x := (seed_ + k * 0x9E3779B1 + n * 0x85EBCA6B) & 0xFFFFFFFF
	x = ((x ^ x >> 15) * 0x2C1B3C6D) & 0xFFFFFFFF
	x = ((x ^ x >> 12) * 0x297A2D39) & 0xFFFFFFFF
	return (x ^ x >> 15) / 4294967296.0


## The way of figure `k`, the same in the whole fight: `Walk.at(t)` is the `place` of the server. The numbers are no vectors: those
## have 32 bits, and over the thousand turns since the start of the server an error of 0.1 mm is 0.2 m.
class Walk:
	extends RefCounted
	var x: float
	var z: float
	var dx: float
	var dz: float
	var side: float
	var walk: float                ## s to the wall
	var turn: float                ## s until it starts again
	var ahead: float
	var ground := 0.0              ## the height under it, when the page looked last
	var looked := -INF

	func _init(k: int, seed_: int, from_x: float, from_z: float, sp_x: float, sp_z: float) -> void:
		x = from_x + 10.0 * FarBattle.part(seed_, k, 0) - 5.0
		z = from_z + 10.0 * FarBattle.part(seed_, k, 1) - 5.0
		var angle := atan2(from_z - sp_z, from_x - sp_x) + 1.2 * FarBattle.part(seed_, k, 2) - 0.6
		dx = sp_x + WALL * cos(angle) - x
		dz = sp_z + WALL * sin(angle) - z
		var way := sqrt(dx * dx + dz * dz)
		walk = way / (1.0 + 0.6 * FarBattle.part(seed_, k, 3))
		turn = walk + 10.0 + 20.0 * FarBattle.part(seed_, k, 4)
		ahead = turn * FarBattle.part(seed_, k, 5)
		side = 8.0 * (FarBattle.part(seed_, k, 6) - 0.5) / way

	## At the time `t` of the server: (x, z, s since it left the breach place, s until it starts there again).
	func at(t: float) -> Vector4:
		var since := fmod(t + ahead, turn)
		var u := minf(since / walk, 1.0)
		var off := side * sin(PI * u)
		return Vector4(x + u * dx - off * dz, z + u * dz + off * dx, since, turn - since)


## The zombies that are left `t` s after the start of the step.
func left(t: float) -> int:
	return z[0] - kills.bsearch(t, false) if kills else roundi(lerpf(z[0], z[1], clampf(t / s, 0.0, 1.0)))


# ---------------------------------------------------------------- the events

func _random(n: int) -> float:
	return part(seed, 1000 + step, n)


func _add(t: float, kind: int, k := 0, n := 0) -> Event:
	var e := Event.new()
	e.at = t
	e.kind = kind
	e.k = k
	e.n = n
	events.append(e)
	return e


func _make() -> void:
	var over := s * FOUGHT if end else s
	var fallen := maxi(0, z[0] - z[1])
	for i in fallen:
		kills.append(over * (i + 0.5 + 0.8 * (_random(i) - 0.5)) / fallen)
		# the last figure of those who are left falls
		var n := z[0] - i
		var k := n - 1 if n <= FIGURES else int(_random(2000 + i) * FIGURES)
		_add(kills[i], KILL, k, n)
		if n % 3 == 0:
			_add(kills[i], DEATH, k)
		if n % 10 == 0 and rounds > 0:      # one grenade for ten zombies: it is a part of the ten
			_add(kills[i], GRENADE, k)
	_shoot(over)
	var lost := maxi(0, d[0] - d[1])
	if z[0] > 0:
		for i in mini(4, ceili(lost / 4.0)):
			_add(over * _random(3000 + i), ATTACK, int(_random(3100 + i) * mini(FIGURES, z[0])), i)
	if men > 0:
		for i in mini(2, ceili(lost / 6.0)):
			_add(over * _random(3200 + i), SHOUT, 0, i)
	if step <= 1:
		_add(2.0, HOWL, 0, 0)
		_add(4.5, CRY, 0, 1)
	elif _random(3300) < 0.6 and z[1] > 0:
		_add(over * _random(3301), CRY, int(_random(3302) * mini(FIGURES, z[1])), 2)
	if end == "held":
		_add(over + 0.9 * (s - over), CROWS)
	elif end:
		_add(over + 0.7 * (s - over), HOWL)
	events.sort_custom(func(a: Event, b: Event) -> bool: return a.at < b.at if a.at != b.at else a.kind < b.kind if a.kind != b.kind else a.n < b.n)


## The rounds of the squad: bursts of 3 to 5 before each zombie that falls.
func _shoot(over: float) -> void:
	if rounds <= 0:
		return
	var last := mini(LAST, rounds / 10) if end == "held" else 0
	var number := 0
	var targets := kills.size() if kills else ceili((rounds - last) / float(FOR_ONE))
	var before := 0.0
	for i in targets:
		var t := kills[i] if kills else over * (i + 1.0) / targets
		var k := z[0] - i - 1 if z[0] - i <= FIGURES else int(_random(2000 + i) * FIGURES)
		var sizes: Array[int] = []
		var some := (rounds - last) * (i + 1) / targets - (rounds - last) * i / targets
		while some > 0:
			var n := some if some <= 5 else 3 + int(_random(4000 + number + some) * 3.0)
			if some - n in [1, 2]:
				n = some - 3
			sizes.append(n)
			some -= n
		var begin := maxf(before, t - LEAD)
		for j in sizes.size():
			var room := maxf(0.0, t - begin - ROUND * sizes[j])
			var at_ := begin + room * (j + _random(5000 + number)) / sizes.size()
			var gun := int(_random(6000 + number) * mini(GUNS, men))
			for r in sizes[j]:
				var e := _add(minf(at_ + r * ROUND, t), SHOT, maxi(0, k), number)
				e.gun = gun
				e.first = r == 0
				number += 1
		before = t
	for i in last:
		var e := _add(over + 0.5 + 0.9 * i + 0.6 * _random(7000 + i), SHOT, 0, number)
		e.gun = int(_random(7100 + i) * mini(GUNS, men))
		e.first = true
		number += 1
