class_name GunWeight
extends RefCounted
## The 14.5 mm gun of a BTR has weight (#256): the hull gives way on its springs, the view of the crew jumps a little, dust goes up round the hull, and
## the sound comes back from the nearest house. Only the picture and the sound: the shots go where they went before.

const OMEGA := TAU * 4.0           ## rad/s: the springs of the hull, and
const DAMP := 0.5                  ## … the part of the critical damping
const PUSH := 0.321                ## rad/s of a shot: the hull tilts by 0.4°
const MOST_TILT := deg_to_rad(1.2)
const PIVOT := Vector3(0, 0.6, 0)  ## of the hull
const KICK := deg_to_rad(0.12)     ## of the view for each shot, and
const MOST_KICK := deg_to_rad(0.6) ## … of all together
const KICK_S := 0.09
const RING_GAP := 0.25             ## s between two rings of dust
const RING_FAR := 90.0             ## m from the eye
const WET := 0.35
const TAIL_GAP := 0.5              ## s between two tails of a burst; the last shot always has one
const BURST := 0.16                ## s without a shot: the burst is over
const TAIL_FAR := 500.0
const HOUSE := 62.0                ## m: a house farther than this gives no echo
const RAYS := 8
const ECHO := Vector2(0.18, 0.35)  ## s
const SPEED := 343.0

class Hull:
	extends RefCounted
	var v: Vehicle
	var tilt := Vector2.ZERO       ## rad to the right and to the front of the hull,
	var goes := Vector2.ZERO       ## … rad/s
	var rests: Dictionary[Node3D, Transform3D] = {}
	var ring_at := -INF
	var tail_at := -INF
	var shot_at := -INF
	var owes := false              ## the last shot has no tail yet
	var at := Vector3.ZERO         ## its muzzle

var kick := 0.0                    ## rad

var _world: World
var _hulls: Dictionary[int, Hull] = {}
var _clock := 0.0


func _init(world: World) -> void:
	_world = world


## A round of the heavy gun of `v` left at `at` along `way`; `own` = this player fired it.
func shot(v: Vehicle, at: Vector3, way: Vector3, own: bool) -> void:
	var h: Hull = _hulls.get(v.c)
	if h == null:
		h = Hull.new()
		h.v = v
		_hulls[v.c] = h
	var here := v.basis.orthonormalized().inverse() * way
	var flat := Vector2(here.x, here.z)
	if flat.length() > 0.1:
		h.goes += Vector2(-flat.y, flat.x).normalized() * PUSH      # the side that it fires to goes up
	h.at = at
	h.shot_at = _clock
	h.owes = true
	if own:
		var part: float = Options.opts.shake / 100.0
		kick = minf(MOST_KICK * part, kick + KICK * part)
	if _clock - h.ring_at >= RING_GAP:
		h.ring_at = _clock
		_ring(v)
	if _clock - h.tail_at >= TAIL_GAP:
		_tail(h)


## After the camera and the vehicles have their pose of this frame. `camera` = that of the crew that fires, null = nobody here does.
func step(delta: float, camera: Camera3D) -> void:
	_clock += delta
	kick *= exp(-delta / KICK_S)
	if camera and kick > 1e-5:
		camera.rotate_object_local(Vector3.RIGHT, kick)
	for c: int in _hulls.keys():
		var h := _hulls[c]
		if not is_instance_valid(h.v):
			_hulls.erase(c)
			continue
		if h.owes and _clock - h.shot_at > BURST:
			_tail(h)
		var calm := swing(h, delta)
		_show(h)
		if calm and not h.owes:
			_hulls.erase(c)


## The spring of a hull; true = it stands still.
static func swing(h: Hull, delta: float) -> bool:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 240.0)
		left -= dt
		h.goes += (-h.tilt * OMEGA * OMEGA - h.goes * 2.0 * DAMP * OMEGA) * dt
		h.tilt = (h.tilt + h.goes * dt).limit_length(MOST_TILT)
	if h.tilt.length() < 1e-4 and h.goes.length() < 3e-3:
		h.tilt = Vector2.ZERO
		h.goes = Vector2.ZERO
		return true
	return false


## Only the hull that is seen: the body, the turret and the sight stay where they are.
func _show(h: Hull) -> void:
	if h.rests.is_empty():
		for title: String in [VehicleModels.BTR_WHOLE, "btr_hull"]:
			var node := h.v.find_child(title, true, false) as Node3D
			if node:
				h.rests[node] = node.transform
	var turn := Transform3D(Basis(Vector3.RIGHT, h.tilt.x) * Basis(Vector3.BACK, h.tilt.y), PIVOT) * Transform3D(Basis.IDENTITY, -PIVOT)
	for node in h.rests:
		node.transform = turn * h.rests[node] if h.tilt else h.rests[node]


## Dust jumps up all round the hull.
func _ring(v: Vehicle) -> void:
	var fx := _world.module(&"fx")
	var environment := _world.module(&"environment")
	var camera := _world.get_viewport().get_camera_3d()
	if fx == null or not fx.has_method("particles") or environment and environment.wet > WET or v.deep or camera and camera.global_position.distance_to(v.position) > RING_FAR:
		return
	var k := v.kind
	for i in 8:
		var a := (i + randf()) * TAU / 8.0
		var out := Vector3(sin(a), 0, cos(a))
		var from := v.transform * Vector3(out.x * (k.half.x + 0.35), 0.12, k.box_z + out.z * (k.half.z + 0.35))
		fx.particles({"n": 1, "p": from, "v": v.basis.orthonormalized() * out * 1.5 + Vector3.UP * 0.35, "spread": 0.4, "tile": VehicleGuns.DUST_BOOK, "color": 0x8c7d64, "alpha": 0.22, "size": [0.3, 1.5], "life": 1.1, "drag": 2.6})


## The sound comes back: from the nearest house, or only from the land.
func _tail(h: Hull) -> void:
	h.owes = false
	h.tail_at = _clock
	var audio := _world.module(&"audio")
	var camera := _world.get_viewport().get_camera_3d()
	if audio == null or camera and camera.global_position.distance_to(h.at) > TAIL_FAR:
		return
	var best := {}
	var from := Vector3(h.at.x, h.v.position.y + 2.2, h.at.z)
	for i in RAYS:
		var a := i * TAU / RAYS
		var hit := _world.ray(from, from + Vector3(sin(a), 0, cos(a)) * HOUSE, Site.LAYER_WORLD)
		if hit and (best.is_empty() or from.distance_squared_to(hit.position) < from.distance_squared_to(best.position)):
			best = hit
	if best:
		audio.play("kpvt_far", best.position, 0.35, echo_of(from.distance_to(best.position)), null, 0.66)
	else:
		audio.play("kpvt_far", h.at, 0.22, 0.06, null, 0.6)


## s until the echo of a house `far` m away is here.
static func echo_of(far: float) -> float:
	return clampf(2.0 * far / SPEED, ECHO.x, ECHO.y)
