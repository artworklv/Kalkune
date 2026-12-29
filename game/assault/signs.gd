class_name AssaultSigns
extends Node3D
## What tells of an assault before the interface does: crows that rise at the breach place, dogs, lamps that dip, cracks with small
## jets of dust, a tremor, and then silence. All of it comes from the time of the first hand by the clock of the server and from
## the places, so all pages see the same. A page that comes late shows the state of the moment.

const WARNING := 90.0              ## s before the first hand
const CROWS := 80.0                ## who comes later sees no crows
const DOGS := 85.0
const DIPS := 60.0
const CRACKS := 45.0
const TREMOR := 30.0
const FASTER := 15.0               ## from here the tremor comes twice as often
const SILENCE := 12.0
const DIP_FAR := 60.0              ## m
const DIP_LEVEL := 0.15
const JETS_FAR := 60.0
const FLOCK := 12
const FLIES := 14.0                ## s
const SEEN := 250.0                ## m: the flock
const HEARD := 600.0               ## m to the breach place: farther away this page shows nothing
const FADES := 60.0                ## s: the cracks go after the end
const HAND := 8.0                  ## s from the start of the wave to the first hand, when the server does not tell `first`

var first := INF                   ## the time of the server when the first hand comes; INF = no assault
var at := Vector3.INF              ## the breach place
var spots: Array[Vector4] = []     ## where the ground can break, w = its kind; empty = the server did not tell
var cracks := 0.0                  ## how long they are, 0..1

var _world: World
var _effects: ZombieEffects
var _burrows: ZombieBurrows
var _id := ""
var _left := INF
var _over := false
var _flock := MultiMesh.new()
var _birds := MultiMeshInstance3D.new()
var _flown := INF
var _dogs := 0
var _dog_in := 0.0
var _tremor_in := 0.0
var _jet_in := 0.0
var _hushed := false
var _hum: Object


func _init(world: World, effects: ZombieEffects, burrows: ZombieBurrows) -> void:
	name = "Signs"
	_world = world
	_effects = effects
	_burrows = burrows
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_flock.transform_format = MultiMesh.TRANSFORM_3D
	_flock.use_custom_data = true
	_flock.mesh = _crow()
	_flock.instance_count = FLOCK
	_flock.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	_birds.multimesh = _flock
	_birds.material_override = burrows.material
	_birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_birds.visible = false
	add_child(_birds)


## A crow of 14 triangles in the form of the mesh of the burrows (burrow.gdshader draws it): UV2.y = how far out on a wing, the shader moves it.
static func _crow() -> ArrayMesh:
	var points := PackedVector3Array()
	var out := PackedVector2Array()
	var faces := PackedInt32Array()
	var ring: Array[Vector3] = [Vector3(0, 0.05, 0), Vector3(0.06, 0, 0), Vector3(0, -0.05, 0), Vector3(-0.06, 0, 0)]
	points.append(Vector3(0, 0.02, -0.26))
	points.append(Vector3(0, 0.0, 0.30))
	points.append_array(ring)
	for i in 6:
		out.append(Vector2.ZERO)
	for i in 4:
		faces.append_array([0, 2 + i, 2 + (i + 1) % 4, 1, 2 + (i + 1) % 4, 2 + i])
	for side: float in [-1.0, 1.0]:
		var o := points.size()
		for p: Vector3 in [Vector3(0.04, 0.02, -0.10), Vector3(0.04, 0.02, 0.10), Vector3(0.26, 0.02, -0.13), Vector3(0.26, 0.02, 0.10), Vector3(0.50, 0.02, 0.06)]:
			points.append(Vector3(p.x * side, p.y, p.z))
			out.append(Vector2(0, p.x))
		faces.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3, o + 2, o + 4, o + 3])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var middles := PackedVector2Array()
	middles.resize(points.size())
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = middles
	data[Mesh.ARRAY_TEX_UV2] = out
	data[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


# ---------------------------------------------------------------- the server

## The state of an assault (event `siege` with `sec`). `now` = the time of the server.
func take(ev: Dictionary, now: float) -> void:
	if ev.st == "prep" and is_finite(now) and ev.get("from"):
		var hand: float = ev.get("first", now + float(ev.next) + HAND)
		if _id != ev.sec or _over:
			clear()
			_id = ev.sec
		first = hand
		at = Vector3(ev.from[0][0], ev.from[0][1], ev.from[0][2])
		spots.clear()
		for p: Array in ev.get("spots", []):
			spots.append(Vector4(p[0], p[1], p[2], p[3]))
	elif ev.sec == _id and ev.st in ["idle", "won", "lost"]:
		_end()


## The first burrow knows the moment better.
func hand_at(time: float) -> void:
	if is_finite(first) and _left > 0.0:
		first = time


## s to the first hand, INF = no assault, or it is out.
func left() -> float:
	return _left if is_finite(first) and _left > 0.0 else INF


func _end() -> void:
	_over = true
	first = INF
	_still()


func _still() -> void:
	_birds.visible = false
	_flown = INF
	if _hum:
		_hum.stop(0.5)
		_hum = null
	if _hushed:
		_hush(0.0)


func clear() -> void:
	_still()
	_id = ""
	first = INF
	_left = INF
	_over = false
	cracks = 0.0
	_dogs = 0
	spots.clear()
	_burrows.set_cracks([], 0.0)


func stats() -> Dictionary:
	return {"left": _left, "at": at, "cracks": cracks, "crows": _birds.visible, "hushed": _hushed, "hum": _hum != null}


# ---------------------------------------------------------------- the moments

## The dips of the lamps: [begin, length] of the `n`th one, s before the first hand. The time of the hand is the seed, the same on all pages.
static func dip(seed_of: int, n: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of * 31 + n
	return Vector2(DIPS - 11.5 * n - rng.randf_range(0.0, 3.5), rng.randf_range(0.12, 0.5))


func step(delta: float, now: float) -> void:
	if _over:
		cracks = move_toward(cracks, 0.0, delta / FADES)
		_burrows.set_cracks(spots, cracks)
		if cracks <= 0.0:
			clear()
		return
	if not is_finite(first) or not is_finite(now):
		return
	var was := _left
	_left = first - now
	var far := at.distance_to(_effects.ears())
	if _left < -5.0:
		_burrows.set_cracks(spots, cracks)
		if _hum or _hushed or _birds.visible:
			_still()
		return
	if far > HEARD:
		return
	_fly(delta, far)
	if was == INF and _left > CROWS and far < SEEN:
		_flown = 0.0
		_effects.sound("amb_crows", at + Vector3(0, 6, 0))
	if _left < DOGS and _left > SILENCE:
		_bark(delta)
	_dip(was)
	cracks = clampf(1.0 - _left / CRACKS, 0.0, 1.0)
	_burrows.set_cracks(spots, cracks)
	if cracks > 0.0 and _left > 0.0:
		_jets(delta)
	if _left < TREMOR and _left > 0.0:
		_tremor_in -= delta
		if _tremor_in <= 0.0:
			_tremor_in = 6.0 if _left > FASTER else 3.0
			_effects.quake(at, 0.3)
	if _left < DIPS and _left > 0.0 and _hum == null:
		_hum = _effects.voice("dig_rumble_loop", at, {"loop": true, "fade": 6.0})
	if was > 0.0 and was < INF and _left <= 0.0:
		_effects.sound("siege_first")
	if _left < SILENCE and _left > -0.5 and not _hushed:
		_hush(_left + 0.5)
	elif _left < -0.5 and _hushed:
		_hush(0.0)


func _hush(seconds: float) -> void:
	_hushed = seconds > 0.0
	var audio := _world.module(&"audio")
	if audio and audio.get("ambience"):
		audio.ambience.hush(seconds)


func _bark(delta: float) -> void:
	_dog_in -= delta
	if _dog_in > 0.0 or _dogs >= 9:
		return
	_dog_in = randf_range(0.8, 2.5) if _dogs % 3 < 2 else randf_range(12.0, 20.0)
	_dogs += 1
	# from the side of the breach place: the dogs of the next houses
	var ears := _effects.ears()
	_effects.sound("dog_far", ears + (at - ears).limit_length(180.0).rotated(Vector3.UP, 0.5 * sin(_dogs)), 1.0)


func _dip(was: float) -> void:
	if _left > DIPS or _left <= 0.0 or was == INF:
		return
	for n in 6:
		var d := dip(int(first), n)
		if d.x > 0.0 and was > d.x and _left <= d.x:
			var lamps := _world.module(&"lamps")
			if lamps and lamps.has_method("dip"):
				lamps.dip(at, DIP_FAR, DIP_LEVEL, d.y - (d.x - _left))


func _jets(delta: float) -> void:
	_jet_in -= delta
	if _jet_in > 0.0:
		return
	_jet_in = 0.4 / maxf(1.0, spots.size() / 3.0)
	var spot: Vector4 = spots.pick_random() if spots else Vector4.ZERO
	var p := Vector3(spot.x, spot.y, spot.z) if spots else at + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
	if p.distance_to(_effects.ears()) < JETS_FAR:
		_effects.particles({"n": 3, "p": p, "jitter": 0.25, "dir": Vector3.UP, "cone": 0.25, "speed": [0.5, 1.6], "tile": ZombieEffects.Tile.DUST, "color": 0x6a5842, "alpha": 0.4, "size": [0.08, 0.5], "life": 1.1, "drag": 1.6})


## The flock goes up from the place and leaves: each bird on its own curve.
func _fly(delta: float, far: float) -> void:
	_flown += delta
	_birds.visible = _flown < FLIES and far < SEEN * 1.3
	if not _birds.visible:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(first)
	var away := rng.randf_range(0.0, TAU)
	for i in FLOCK:
		var from := Vector3(rng.randf_range(-7, 7), 0.3, rng.randf_range(-7, 7))
		var turns := rng.randf_range(-0.5, 0.5)
		var late := rng.randf_range(0.0, 1.6)
		var beat := rng.randf_range(3.4, 4.6)
		var place := func(t: float) -> Vector3:
			var way := Vector3.FORWARD.rotated(Vector3.UP, away + turns * exp(-0.3 * t))
			return at + from + way * (0.35 * t * t + 1.2 * t) + Vector3.UP * (3.4 * t - 0.09 * t * t) + Vector3(sin(t * 1.3 + i), 0, cos(t * 1.1 + 2 * i)) * minf(t, 2.0) * 0.6
		var t := maxf(0.0, _flown - late)
		var here: Vector3 = place.call(t)
		var ahead: Vector3 = place.call(t + 0.1)
		_flock.set_instance_transform(i, Transform3D(Basis.looking_at(ahead - here if ahead.distance_to(here) > 0.01 else Vector3.FORWARD), here))
		_flock.set_instance_custom_data(i, Color(1.0 if t > 0.0 else 0.0, _flown * beat, 0.0, 7.0))
