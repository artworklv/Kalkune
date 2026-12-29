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
const PART := 40                   ## rounds that `prepare` makes in one frame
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
var ready := false                 ## the list is complete and in its order

var _over: float                   ## the end of the fight in this step, s
var _last: int                     ## single rounds after it
var _targets := 0
var _target := 0                   ## the next one that gets its rounds
var _number := 0
var _before := 0.0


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
	_over = s * FOUGHT if end else s
	var fallen := maxi(0, z[0] - z[1])
	for i in fallen:
		kills.append(_over * (i + 0.5 + 0.8 * (_random(i) - 0.5)) / fallen)
	_last = mini(LAST, rounds / 10) if end == "held" else 0
	_targets = kills.size() if kills else ceili((rounds - _last) / float(FOR_ONE))


## The complete list at once.
static func whole(ev: Dictionary) -> FarBattle:
	var out := FarBattle.new(ev)
	while not out.ready:
		out.prepare()
	return out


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


## A part of the work, for one frame: hundreds of events in one are 2 ms.
func prepare() -> void:
	if ready:
		return
	var enough := _number + PART
	while _target < _targets and _number < enough:
		_aim_at(_target)
		_target += 1
	if _target < _targets:
		return
	_add_rest()
	# by time, kind and the order in which they were made
	var keys := PackedInt64Array()
	for i in events.size():
		keys.append(int(events[i].at * 1e5) << 24 | events[i].kind << 16 | i)
	keys.sort()
	var sorted: Array[Event] = []
	for key in keys:
		sorted.append(events[key & 0xFFFF])
	events = sorted
	ready = true


## The rounds of the squad for one zombie: bursts of 3 to 5 before it falls.
func _aim_at(i: int) -> void:
	var all := rounds - _last
	var t := kills[i] if kills else _over * (i + 1.0) / _targets
	var k := maxi(0, z[0] - i - 1) if z[0] - i <= FIGURES else int(_random(2000 + i) * FIGURES)
	var sizes: Array[int] = []
	var some := all * (i + 1) / _targets - all * i / _targets
	while some > 0:
		var n := some if some <= 5 else 3 + int(_random(4000 + _number + some) * 3.0)
		if some - n in [1, 2]:
			n = some - 3
		sizes.append(n)
		some -= n
	var begin := maxf(_before, t - LEAD)
	for j in sizes.size():
		var room := maxf(0.0, t - begin - ROUND * sizes[j])
		var at_ := begin + room * (j + _random(5000 + _number)) / sizes.size()
		var gun := int(_random(6000 + _number) * mini(GUNS, men))
		for r in sizes[j]:
			_shot(minf(at_ + r * ROUND, t), k, gun, r == 0)
	_before = t


func _shot(t: float, k: int, gun: int, first: bool) -> void:
	var e := _add(t, SHOT, k, _number)
	e.gun = gun
	e.first = first
	_number += 1


func _add_rest() -> void:
	for i in _last:
		_shot(_over + 0.5 + 0.9 * i + 0.6 * _random(7000 + i), 0, int(_random(7100 + i) * mini(GUNS, men)), true)
	for i in kills.size():
		# the last figure of those who are left falls
		var n := z[0] - i
		var k := n - 1 if n <= FIGURES else int(_random(2000 + i) * FIGURES)
		_add(kills[i], KILL, k, n)
		if n % 3 == 0:
			_add(kills[i], DEATH, k)
		if n % 10 == 0 and rounds > 0:      # one grenade for ten zombies: it is a part of the ten
			_add(kills[i], GRENADE, k)
	var lost := maxi(0, d[0] - d[1])
	if z[0] > 0:
		for i in mini(4, ceili(lost / 4.0)):
			_add(_over * _random(3000 + i), ATTACK, int(_random(3100 + i) * mini(FIGURES, z[0])), i)
	if men > 0:
		for i in mini(2, ceili(lost / 6.0)):
			_add(_over * _random(3200 + i), SHOUT, 0, i)
	if step <= 1:
		_add(2.0, HOWL, 0, 0)
		_add(4.5, CRY, 0, 1)
	elif _random(3300) < 0.6 and z[1] > 0:
		_add(_over * _random(3301), CRY, int(_random(3302) * mini(FIGURES, z[1])), 2)
	if end == "held":
		_add(_over + 0.9 * (s - _over), CROWS)
	elif end:
		_add(_over + 0.7 * (s - _over), HOWL)
