class_name HordeSound
extends RefCounted
## The horde by direction (#256): the nearest NEAREST zombies have calls and steps of their own, all others are in one loop for each of four sides.
## The sides stand still in the world, so a turn of the head moves nothing: the player hears them at the sides of his view. A zombie near the
## border of two sides belongs to both, and its loop lies in the middle of its zombies.

const NEAREST := 10
const SILENT := 5.0                ## zombies of a side: up to here nobody hears it, and
const FULL := 40.0                 ## … from here on it is as loud as it gets
const CROSS := deg_to_rad(20.0)    ## the width of a border
const SMOOTH := 0.6                ## s
const AT := 30.0                   ## m: the place of a loop; the mix has its full volume there
const CLEAR := 60.0                ## m: a zombie counts whole up to here,
const FAINT := 220.0               ## … and nothing from here on
const CUT := 2600.0                ## Hz
const RESTS := 2.0                 ## s: a silent loop stops

var nearest: Dictionary[int, bool] = {}      ## their numbers

var _effects: ZombieEffects
var _loops: Array[Object] = [null, null, null, null]
var _still: Array[float] = [0.0, 0.0, 0.0, 0.0]


func _init(effects: ZombieEffects) -> void:
	_effects = effects


## How much of a zombie in the direction `way` (rad, 0 = north, seen from the ears) belongs to each side: north, east, south, west. The sum is 1.
static func shares(way: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in 4:
		var off := absf(angle_difference(way, i * PI / 2.0))
		out[i] = clampf((PI / 4.0 + CROSS / 2.0 - off) / CROSS, 0.0, 1.0)
	return out


## The volume of a side with `count` zombies, 0..1.
static func loudness(count: float) -> float:
	return clampf((count - SILENT) / (FULL - SILENT), 0.0, 1.0)


## `delta` = s since the last call.
func step(delta: float, all: Dictionary[int, Zombie]) -> void:
	var ears := _effects.ears()
	var far: Dictionary[int, float] = {}
	var order := PackedFloat32Array()
	for id in all:
		if all[id].mode != ZombieKinds.Mode.DEAD:
			far[id] = all[id].draw.distance_squared_to(ears)
			order.append(far[id])
	order.sort()
	var edge := order[NEAREST - 1] if order.size() > NEAREST else INF
	nearest.clear()
	var count := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var middle: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for id in far:
		if far[id] <= edge and nearest.size() < NEAREST:
			nearest[id] = true
			continue
		var z := all[id]
		if z.mode == ZombieKinds.Mode.HIDDEN:
			continue
		var to := z.draw - ears
		var weight := 1.0 - smoothstep(CLEAR, FAINT, sqrt(far[id]))
		if weight <= 0.0:
			continue
		var by := shares(atan2(to.x, -to.z))
		for i in 4:
			count[i] += by[i] * weight
			middle[i] += Vector3(to.x, 0, to.z).normalized() * by[i] * weight
	var loud: Array[float] = []
	var sum := 0.0
	for i in 4:
		loud.append(loudness(count[i]))
		sum += loud[i]
	for i in 4:      # a horde on all sides is not four times as loud
		_mix(i, loud[i] / sqrt(maxf(1.0, sum)), ears + middle[i].normalized() * AT, delta)


func _mix(i: int, volume: float, at: Vector3, delta: float) -> void:
	_still[i] = 0.0 if volume > 0.0 else _still[i] + delta
	if _loops[i] == null:
		if volume <= 0.0:
			return
		_loops[i] = _effects.voice("z_horde_loop", at, {"loop": true, "volume": 0.0, "cut": CUT, "fade": 1.0})
		if _loops[i] == null:
			return
	elif volume > 0.0:
		_loops[i].move(at, SMOOTH)
	_loops[i].set_mix(volume, CUT, SMOOTH)
	if _still[i] >= RESTS:
		_loops[i].stop(0.5)
		_loops[i] = null


## All of them have only the part `to` of their volume now, in `s` s.
func quiet(to: float, s: float) -> void:
	for l in _loops:
		if l:
			l.quiet(to, s)


func clear() -> void:
	for i in 4:
		if _loops[i]:
			_loops[i].stop(0.5)
		_loops[i] = null
	nearest.clear()
