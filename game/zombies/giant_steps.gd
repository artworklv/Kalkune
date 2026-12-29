class_name GiantSteps
extends Node
## A Brute is felt before he is seen (#256): each step shakes the view of who is near, and the light things of the yards hop. Only the picture: a
## thing that hops keeps its place and its body, and a vehicle that takes it ends the hop.

const SHAKES := 40.0               ## m
const SHAKE := deg_to_rad(0.3)     ## of the view at his feet
const MOST := deg_to_rad(0.6)      ## of all steps together
const HOPS := 15.0                 ## m
const HIGH := Vector2(0.03, 0.05)  ## m
const LIGHT := 130.0               ## kg: a heavier thing stays down
const THINGS := 6                  ## for one step
const G := 9.81

class Hop:
	extends RefCounted
	var layer: Object              ## TownThings.Layer
	var id := 0
	var pieces: Array[Array] = []  ## [entry, row, its place]
	var high := 0.0
	var t := 0.0

var _world: World
var _hops: Dictionary[int, Hop] = {}


func _init(world: World) -> void:
	_world = world
	name = "GiantSteps"
	set_process(false)


## A foot comes down at `at`, `d` m from the ears.
func step(at: Vector3, d: float) -> void:
	var player := _world.player
	if player and d < SHAKES:
		player.punch = (player.punch + Vector2(randf_range(-0.4, 0.4), 1.0) * jolt(d) * (Options.opts.shake / 100.0)).limit_length(MOST)
	if d < SHAKES:
		_shake_things(at)


## rad of the view for a step `d` m away.
static func jolt(d: float) -> float:
	return SHAKE * clampf(1.0 - d / SHAKES, 0.0, 1.0)


func _things() -> TownThings:
	var territory := _world.module(&"territory")
	return territory.get("things") if territory else null


func _shake_things(at: Vector3) -> void:
	var things := _things()
	if things == null:
		return
	var found: Array[Array] = []
	for row in things.near(at.x, at.z, HOPS):
		var l: TownThings.Layer = row[0]
		var n: int = row[1]
		if int(l.rows[n * 14 + 1]) != TownThings.LOOSE or things._down(l, n) or things.loose.props.has(int(l.ids[n])) or _hops.has(int(l.ids[n])) or things.class_of(l, n).kg > LIGHT:
			continue
		var far := things._at(l, n).distance_to(at)
		if far < HOPS:
			found.append([far, l, n])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row in found.slice(0, THINGS):
		var h := Hop.new()
		h.layer = row[1]
		h.id = int(row[1].ids[row[2]])
		h.pieces = things._pieces(row[1], row[2])
		h.high = lerpf(HIGH.y, HIGH.x, row[0] / HOPS)
		_hops[h.id] = h
	set_process(not _hops.is_empty())


## m over the ground after `t` s; negative = it is down again.
static func height(high: float, t: float) -> float:
	return sqrt(2.0 * G * high) * t - G * t * t / 2.0


func _process(delta: float) -> void:
	var things := _things()
	for id: int in _hops.keys():
		var h := _hops[id]
		if things == null or things.layers.get(h.layer.key) != h.layer or things.loose.props.has(id):      # its tile is gone, or something took it
			_hops.erase(id)
			continue
		h.t += delta
		var up := maxf(0.0, height(h.high, h.t))
		for p in h.pieces:
			things._put(h.layer, p[0], p[1], (p[2] as Transform3D).translated(Vector3.UP * up))
		if up <= 0.0:
			_hops.erase(id)
	set_process(not _hops.is_empty())
