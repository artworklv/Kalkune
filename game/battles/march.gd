class_name FarMarch
extends RefCounted
## A group of the horde that walks from one held sector to another one (#160). The server tells who is within 600 m each 4 s: `march` = {p, yaw, n,
## v, way}, n = 0: it is gone, or this player is far away. Beyond 250 m its zombies are figures that walk on the way; nearer the server
## makes them real zombies out of the sight of all. The page shows the figures, their dust and their sound, and the sign on the maps.

const TRAIL := 40                  ## points of the way behind the head, 2 m apart
const LIVE := 252.0                ## m from the head: here the zombies are real …
const APART := 290.0               ## … and from here on all are figures
const HEARD := Vector2(90.0, 600.0)      ## m: nearer each zombie has its own voice
const LOUD := 0.03                 ## the volume at the ears at 250 m, as the horde of a far battle
const SILENT := 12.0               ## s without news: the link is gone, or nobody plays
const GAP := 2.5                   ## m between two pairs, as on the server
const WIDE := 1.2                  ## m beside the way
const DUST := 0.9                  ## s between two clouds
const HOWL := Vector2(14.0, 30.0)  ## s between two voices of the group

var n := 0                         ## 0 = there is none
var head := Vector3.ZERO
var way := PackedVector3Array()

var _goal := Vector3.ZERO          ## where the server has the head
var _dir := Vector3.FORWARD
var _speed := 0.65
var _trail: Array[Vector3] = []    ## where the head was, the newest first
var _age := 0.0
var _dust_in := 0.0
var _howl_in := 6.0
var _voice: Object
var _feet: Dictionary[int, float] = {}      ## the ground under each figure
var _feet_in := 0.0


## `march` of the server. True = a group that this page did not know.
func take(ev: Dictionary) -> bool:
	var count := int(ev.get("n", 0))
	if count <= 0:
		clear()
		return false
	var fresh := n == 0
	n = count
	_age = 0.0
	_speed = float(ev.get("v", 0.65))
	_goal = Vector3(ev.p[0], ev.p[1], ev.p[2])
	_dir = Vector3.FORWARD.rotated(Vector3.UP, float(ev.yaw))
	way.clear()
	for p: Array in ev.get("way", []):
		way.append(Vector3(p[0], p[1], p[2]))
	if way and _flat(way[0] - _goal).length() > 0.5:
		_dir = _flat(way[0] - _goal).normalized()
	if fresh or head.distance_to(_goal) > 40.0:
		head = _goal
		_trail.clear()
		for i in TRAIL:                # nobody saw how it came: a straight line, that stays where it is when the head turns
			_trail.append(head - _dir * 2.0 * (i + 1))
		_feet.clear()
	return fresh


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func clear() -> void:
	n = 0
	way.clear()
	_trail.clear()
	hush()


func hush() -> void:
	if _voice:
		_voice.stop(2.0)
		_voice = null


## `d` m behind the head on the way that it came.
func behind(d: float) -> Vector3:
	var at := head
	for p in _trail:
		var step := at.distance_to(p)
		if step >= d:
			return at.move_toward(p, d)
		d -= step
		at = p
	return at - _dir * d


## The place of figure `k`: pairs, each one a little out of the line.
func place(k: int) -> Vector3:
	var a := FarBattle.part(k, 0, 1)
	var at := behind(GAP * (k / 2) + 1.2 * a)
	var side := _dir.cross(Vector3.UP) * WIDE * (1.0 if k % 2 else -1.0) * (0.6 + 0.8 * FarBattle.part(k, 0, 2))
	return at + side


func walk(delta: float) -> void:
	if n == 0:
		return
	_age += delta
	if _age > SILENT:
		clear()
		return
	# between two messages it walks on, but not farther than one of them
	var ahead := _goal + _dir * _speed * minf(_age, 4.5)
	if way and _goal.distance_to(way[0]) < _speed * minf(_age, 4.5):
		ahead = way[0]
	var was := head
	head = head.lerp(ahead, 1.0 - exp(-1.5 * delta))
	if _trail.is_empty() or was.distance_to(_trail[0]) > 2.0:
		_trail.push_front(was)
		if _trail.size() > TRAIL:
			_trail.pop_back()


## The figures, the dust and the sound. `battles` has the eye, the cards and the ground.
func show(battles: Node, eye: Vector3, right: Vector3, time: float, delta: float) -> void:
	if n == 0:
		hush()
		return
	var middle := behind(GAP * n / 4.0)
	var d := middle.distance_to(eye)
	var alpha := smoothstep(LIVE, APART, head.distance_to(eye))
	if alpha > 0.0:
		_feet_in -= delta
		if _feet_in <= 0.0:
			_feet_in = 0.5
			for k in n:
				var p := place(k)
				_feet[k] = battles.ground(p.x, p.z, head.y)
		for k in n:
			var p := place(k)
			p.y = _feet.get(k, head.y)
			battles.figures.draw(p, k, time, alpha * battles._range(p), _dir.dot(right) >= 0.0)
	_dust(battles, eye, d, alpha, delta)
	_sound(battles, middle, d, delta)


## Dry ground: a low cloud hangs over them.
func _dust(battles: Node, eye: Vector3, d: float, alpha: float, delta: float) -> void:
	_dust_in -= delta
	if _dust_in > 0.0 or alpha <= 0.0 or d > 600.0:
		return
	_dust_in = DUST
	var world: World = battles._world
	var environment := world.module(&"environment")
	var fx := world.module(&"fx")
	if fx == null or environment and environment.wet > 0.3:
		return
	var at := behind(randf() * GAP * n / 2.0)
	at.y = battles.ground(at.x, at.z, head.y) + 0.6
	var wind: Vector3 = environment.wind if environment else Vector3.ZERO
	fx.smoke(at, Vector3(wind.x, 0, wind.z) * 0.6 + Vector3.UP * 0.35, 7.0, 1.6, 6.5, Color(0.30, 0.26, 0.20), 0.13 * alpha * (1.0 - smoothstep(450.0, 600.0, at.distance_to(eye))))


## `heard` at the ears: loud enough to look round before the first one is in sight.
static func loudness(d: float, count: int) -> float:
	return LOUD * minf(1.0, count / 18.0) * smoothstep(HEARD.x * 0.6, HEARD.x, d) * (1.0 - smoothstep(0.7 * HEARD.y, HEARD.y, d))


func _sound(battles: Node, at: Vector3, d: float, delta: float) -> void:
	var audio: Node = battles._world.module(&"audio")
	var loud := loudness(d, n)
	if audio == null or loud <= 0.0:
		hush()
		return
	if _voice == null:
		_voice = audio.voice("z_horde_loop", at, {"loop": true, "volume": 0.0, "cut": 900.0, "outdoor": true})
	if _voice:
		_voice.set_mix(loud * d / 36.0, 1500.0, 1.0)
		_voice.move(at, 1.0)
	_howl_in -= delta
	if _howl_in <= 0.0:
		_howl_in = randf_range(HOWL.x, HOWL.y)
		audio.far("siege_howl", at, 0.03 * loud / LOUD, false, 0.92)


func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if n:
		var points: Array[Vector2] = []
		for p in way:
			points.append(Vector2(p.x, p.z))
		out.append({"kind": "march", "x": head.x, "z": head.z, "way": points, "n": n, "name": I18n.text("map.marchOf", {"n": n})})
	return out
