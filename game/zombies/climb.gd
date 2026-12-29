class_name ZombieClimb
extends RefCounted
## One zombie comes out of the ground: which pieces of the climb it shows one after the other, and where its root is meanwhile. All
## pages and the server work it out from the same numbers: the time of the server `up`, the id, the random number `v`, and climb.json
## (made with the clips by blender/build_climb.py of kalkune-16).
##
## The rim: a circle round the middle of the hole at the height of the ground. The palms lie on it, and the soil (soil_cap.gd) has its edge there.

enum Phase { HAND, BREAK, HAUL, STANDS }
## LEADER = the first hand of a wave, always the same; FIRST = it comes with the break of its hole; LATER = the hole is open; ALONE = a place without a hole.
enum Start { LEADER, FIRST, LATER, ALONE }

const FIRST := 1.0                ## s: who starts so soon after the break of a hole comes through its crust
const HELD := 0.25                ## s that a hard hit stops the climb …
const HOLDS := 3                  ## … at most so often
const AGAIN := 0.6                ## s: an arm is lost, it slides back and tries with the other hand
const STEEP := 0.349              ## 20°: the most that a body leans with the ground
const FPS := 30.0
const HAUL := "CrawlOut"

class Step:
	var clip: String
	var from: float               ## s of the chain where its first frame lies
	var length: float
	var phase: Phase
	var root := PackedFloat32Array()

static var data: Dictionary = (load("res://zombies/climb.json") as JSON).data

var steps: Array[Step] = []
var begins := 0.0                 ## s after `up` until it moves
var rate := 1.0
var skip := 0.0                   ## s of the first piece that nobody sees: the hole is open
var clip := ""                    ## of the last `at` …
var time := 0.0                   ## … its second …
var out := 0.0                    ## … m from the hole to the root …
var phase := Phase.HAND

var _kind := ""
var _holds: PackedFloat32Array = []
var _back := INF                  ## the time `since` when it lost an arm
var _back_from := 0.0             ## s of the chain then


func _init(kind: String, id: int, v: int, start := Start.ALONE) -> void:
	_kind = kind
	var leader := start == Start.LEADER
	var number := 8 if leader else id * 5 & 15      # neighbours in the list never have the same chain
	var places: Array = data.chains[kind]
	for i in places.size():
		var list: Array = places[i]
		_add(list[number >> i & 1 if list.size() > 1 else 0])
	rate = 0.9 if leader else lerpf(data.rate[0], data.rate[1], (v & 15) / 15.0)
	begins = 0.0 if start <= Start.FIRST else (v >> 4 & 15) / 15.0 * float(data.wait)
	if start == Start.LATER and steps[0].phase == Phase.HAND:
		skip = steps[0].length - float(data.late)


## The whole climb in `s` seconds, without a delay: the server gives a boss of a counter attack its own time (BossEntrance). Its chest is
## free, and it can be hurt, when BigHaul begins.
func fit(s: float) -> void:
	begins = 0.0
	skip = 0.0
	rate = (steps[-1].from + steps[-1].length) / s


func _add(title: String) -> void:
	if title.is_empty():
		return
	var s := Step.new()
	s.clip = title
	s.from = steps[-1].from + steps[-1].length if steps else 0.0
	s.length = data.pieces[title].s
	s.phase = int(data.pieces[title].phase) as Phase
	s.root = PackedFloat32Array(data.pieces[title].get("out", []))
	steps.append(s)


## s from `up` until it stands.
func length() -> float:
	var all := steps[-1].from + steps[-1].length
	return HELD * _holds.size() + (begins + (all - skip) / rate if _back == INF else _back + AGAIN + all / rate)


## s of the chain at `since` s after `up`.
func _place(since: float) -> float:
	var t := since
	for h in _holds:
		t -= clampf(since - h, 0.0, HELD)
	if _back < INF:
		return _back_from * maxf(0.0, 1.0 - (t - _back) / AGAIN) if t < _back + AGAIN else (t - _back - AGAIN) * rate
	return skip + maxf(0.0, t - begins) * rate


## Sets clip, time, out and phase for `since` s after `up`. False = it stands.
func at(since: float) -> bool:
	_show(_place(since))
	return since < length()


## It sinks back, as a feint does: `gone` s after it turned round at `since`. False = nothing of it is left.
func sink(since: float, gone: float) -> bool:
	var t := _place(since) - gone * 0.8
	_show(maxf(0.0, t))
	return t > 0.0


func _show(t: float) -> void:
	var s := steps[0]
	var before := 0.0             # the root goes on from where the last piece left it
	for next in steps:
		if next.from > t:
			break
		if next != s and s.root:
			before = s.root[-1]
		s = next
	clip = s.clip
	time = clampf(t - s.from, 0.0, s.length)
	phase = s.phase
	out = before
	if s.root:
		var f := time * FPS
		var i := mini(int(f), s.root.size() - 1)
		out = lerpf(s.root[i], s.root[mini(i + 1, s.root.size() - 1)], f - i)


## s from `up` until it pushes the crust away: after the hand, or in the jump.
func crust() -> float:
	return begins + (steps[1].from - 0.1 - skip if steps[0].phase == Phase.HAND else 0.12 if steps[0].phase == Phase.HAUL else 0.5) / rate


## Its last place, m from the hole.
func reach() -> float:
	for s in steps:
		if s.root:
			return s.root[-1]
	return 0.0


## The hip is over the ground: who dies now falls as each other one.
func is_out() -> bool:
	return phase >= Phase.HAUL


# ---------------------------------------------------------------- hits

## A hard hit at `since`: it stops for a moment.
func hold(since: float) -> void:
	if _holds.size() < HOLDS and (_holds.is_empty() or since > _holds[-1] + HELD):
		_holds.append(since)


## It lost the parts `cut` at `since` and has lost `lost` now. True = the climb goes on with another chain.
## `back_only`: the server says that an arm is lost and it starts again.
func lose(cut: int, lost: int, since: float, back_only := false) -> bool:
	at(since)
	if back_only:
		_turn_back(since)
		return true
	var crawls := lost & ZombieKinds.LEGS or lost & ZombieKinds.ARMS == ZombieKinds.ARMS
	if crawls and phase < Phase.STANDS:
		for i in steps.size():
			if steps[i].phase == Phase.HAUL and steps[i].clip != HAUL and _kind in ["walker", "maimed", "screamer"]:
				steps.resize(i)
				_add(HAUL)
				return true
		return steps.any(func(s: Step) -> bool: return s.clip == HAUL)
	if cut & ZombieKinds.ARMS and phase == Phase.HAND and _back == INF:
		_turn_back(since)
		return true
	return false


func _turn_back(since: float) -> void:
	if _back < INF:
		return
	_back_from = _place(since)
	_back = since - _holds.size() * HELD
	if data.chains[_kind][0].size() > 1:
		steps[0].clip = "ReachB"               # both reach, the arm that is left holds
		_shift(0, data.pieces.ReachB.s)


func _shift(i: int, now: float) -> void:
	steps[i].length = now
	for k in range(i + 1, steps.size()):
		steps[k].from = steps[k - 1].from + steps[k - 1].length
