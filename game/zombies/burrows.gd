class_name ZombieBurrows
extends MultiMeshInstance3D
## The holes of an assault and of a held sector, as the server tells them: `burrow {b: [{id, p, r, g, st, at}]}`. A `sign` swells, an `open`
## one is dark and its dust rises also while nobody climbs, a `closed` one is loose soil that sinks. All of them are one draw call.

signal refuses(id: int)            ## this page sees that nobody can climb out there

const MOST := 64
const SEEN := 220.0                ## m: farther away a hole is some pixels
const NEAR := 120.0                ## m: the player of this page can be the one who looks at the ground
const SIGN_S := 3.0                ## the longest sign
const LATE := 0.7                  ## s before the break: then the ground must be loaded
const ASK := 1.05                  ## s between two refusals (the server takes one in a second)
const LOOK := 0.5                  ## s between two looks at the ground
const HIGH := 3.0                  ## m of free sky over a hole
const STEP := 0.45                 ## m: a hit so far over or under the place is a thing on it, or no ground
const BLAST := 1.5                 ## m, as on the server
const ANSWER := 0.6                ## s after a blast: a hole that is still open now is the last one
const LIES := 20.0                 ## s that the loose soil of a closed hole lies, then it sinks for
const SINKS := 4.0
const FALLS := 0.7                 ## s: a hole falls in
const LOST := 5.0                  ## s after its time a sign that did not break is still: the link is silent
const TELL := 60.0                 ## m
const THINGS := Site.LAYER_WORLD | 16 | 128      ## the ground and the houses, vehicles, things of the streets

class Burrow:
	var id: int
	var at: Vector3
	var radius: float
	var kind: int
	var st: String
	var opens: float               ## the time of the server when the ground breaks
	var broke := false             ## it was open once
	var place: Transform3D         ## on the ground of this page
	var stands := false            ## that ground was found
	var refused := false
	var checked := false
	var look_in := 0.0
	var age := 0.0                 ## s since its last state
	var swell := 0.0
	var open := 0.0
	var dust_in := 0.0
	var hit := -1.0                ## s since a blast in it, −1 = none

var all: Dictionary[int, Burrow] = {}
var material := ShaderMaterial.new()

var _world: World
var _effects: ZombieEffects
var _ask_in := 0.0
var _told_in := 0.0
var _bare: Array[Vector3] = []     ## what the lawn knows


func _init(world: World, effects: ZombieEffects) -> void:
	name = "Burrows"
	_world = world
	_effects = effects
	material.shader = preload("res://zombies/burrow.gdshader")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _disc()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	material_override = material
	visible = false


## A flat disc of rings, 1 = the edge of the hole; the shader lifts it.
static func _disc() -> ArrayMesh:
	const RINGS: Array[float] = [0.0, 0.3, 0.55, 0.75, 0.9, 1.0, 1.1, 1.22, 1.38, 1.6, 1.9]
	const SIDES := 30
	var points := PackedVector3Array()
	var faces := PackedInt32Array()
	for r in RINGS:
		for i in SIDES:
			var a := TAU * i / SIDES
			points.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for k in RINGS.size() - 1:
		for i in SIDES:
			var a := k * SIDES + i
			var b := k * SIDES + (i + 1) % SIDES
			faces.append_array([a, a + SIDES, b, b, a + SIDES, b + SIDES])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_INDEX] = faces
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return out


# ---------------------------------------------------------------- the server

## `first` = the list of a join: what is over does not show again.
func take(list: Array, first := false) -> void:
	if list:
		_effects.load_sounds()
	for e: Dictionary in list:
		var b: Burrow = all.get(int(e.id))
		if b == null:
			if e.st == "closed" or all.size() >= MOST:
				continue
			b = Burrow.new()
			b.id = int(e.id)
			b.at = Vector3(e.p[0], e.p[1], e.p[2])
			b.radius = e.r
			b.kind = int(e.g)
			b.place = Transform3D(Basis.IDENTITY, b.at)
			all[b.id] = b
		b.opens = e.at
		if b.st == e.st:
			continue
		b.st = e.st
		b.age = 0.0
		if b.st == "open":
			b.broke = true
			b.checked = true
			if first:
				b.swell = 1.0
				b.open = 1.0
			else:
				_burst(b, 1.0)
		elif b.st == "closed" and b.broke:
			_burst(b, 0.7)


func clear() -> void:
	all.clear()
	_draw()


func stats() -> Array:
	return all.values().map(func(b: Burrow) -> Array: return [b.id, b.st, ZombieBrain.rounded(b.place.origin), snappedf(b.open, 0.01), b.checked, b.refused])


## The answer of the server comes in the same moment as the blast: a hole that stays open after it is the last one.
func blast(at: Vector3) -> void:
	for id in all:
		var b := all[id]
		if b.st == "open" and b.at.distance_to(at) <= BLAST:
			b.hit = 0.0


## How the zombie `z` starts: its hole broke for it, or was open.
func start_of(z: Zombie) -> ZombieClimb.Start:
	var b: Burrow = all.get(z.burrow)
	if b == null:
		return ZombieClimb.Start.LATER if z.burrow else ZombieClimb.Start.ALONE
	if z.up - b.opens > ZombieClimb.FIRST:
		return ZombieClimb.Start.LATER
	return ZombieClimb.Start.LEADER if z.leads else ZombieClimb.Start.FIRST


# ---------------------------------------------------------------- the ground of this page

## "" = the place is free, "wait" = its ground is not loaded, "thing" = something is on it. Puts the hole on the ground.
func check(b: Burrow) -> String:
	var territory := _world.module(&"territory")
	if territory and not territory.ready_at(b.at.x, b.at.z):
		return "wait"
	var ray := PhysicsRayQueryParameters3D.create(b.at + Vector3(0, HIGH, 0), b.at + Vector3(0, -1.0, 0), THINGS)
	if b.st != "sign":               # it is open: a car on it does not hide it
		ray.from = b.at + Vector3(0, STEP, 0)
		ray.collision_mask = Site.LAYER_WORLD
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return "wait"
	if hit.position.y - b.at.y > STEP or hit.collider.collision_layer & Site.LAYER_WORLD == 0:
		return "thing"
	if b.at.y - hit.position.y > STEP:
		return "wait"
	b.stands = true
	var up: Vector3 = hit.normal
	var side := up.cross(Vector3.FORWARD).normalized()
	b.place = Transform3D(Basis(side, up, side.cross(up)), hit.position)
	return ""


## The nearest living player tells the server of a bad spot.
func _is_nearest(at: Vector3) -> bool:
	var net := _world.module(&"net")
	if net == null or net.mode != "play" or not net.alive:
		return false
	var own := _world.player.position.distance_to(at)
	if own > NEAR:
		return false
	var players := _world.module(&"players")
	return players == null or players.living().all(func(p: Dictionary) -> bool: return (p.feet as Vector3).distance_to(at) >= own)


func _look(b: Burrow, left: float) -> void:
	var found := check(b)
	if b.st != "sign" or b.checked or b.refused or left <= 0.0 or not _is_nearest(b.at):
		return
	if found == "":
		b.checked = true
	elif (found == "thing" or left < LATE) and _ask_in <= 0.0:
		b.refused = true
		_ask_in = ASK
		refuses.emit(b.id)


# ---------------------------------------------------------------- the frame

## `now` = the time of the server, INF = not known yet.
func step(delta: float, now: float) -> void:
	_ask_in -= delta
	_told_in -= delta
	if all.is_empty():
		if visible:
			_draw()
		return
	var ears := _effects.ears()
	for id: int in all.keys():
		var b := all[id]
		b.age += delta
		var d := b.at.distance_to(ears)
		var left := maxf(0.0, b.opens - now) if is_finite(now) else 0.0
		b.look_in -= delta
		if d < SEEN and b.look_in <= 0.0 and (not b.stands or b.st == "sign" and not b.checked):
			b.look_in = LOOK if left > LOOK + LATE else 0.2
			_look(b, left)
		match b.st:
			"sign":
				b.swell = move_toward(b.swell, clampf(1.0 - left / SIGN_S, 0.15, 1.0), delta)
				b.dust_in -= delta
				if b.dust_in <= 0.0 and d < NEAR and not (is_finite(now) and now > b.opens + LOST):
					b.dust_in = 0.3
					_effects.quake(b.place.origin, 0.05)
					_crumbs(b, 3, 1.2)
			"open":
				b.swell = move_toward(b.swell, 1.0, delta * 3.0)
				b.open = move_toward(b.open, 1.0, delta * 3.0)
				b.dust_in -= delta
				if b.dust_in <= 0.0 and d < NEAR:
					b.dust_in = randf_range(0.5, 0.9)
					_effects.particles({"n": 1, "p": b.place.origin, "jitter": b.radius * 0.4, "dir": Vector3.UP, "cone": 0.3, "speed": [0.3, 0.7], "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a4a38, "alpha": 0.3, "size": [0.4, 1.3], "life": 2.6, "drag": 0.4})
				if b.hit >= 0.0:
					b.hit += delta
					if b.hit > ANSWER:
						b.hit = -1.0
						_stays(b, d)
			"closed":
				b.open = move_toward(b.open, 0.0, delta / FALLS)
				if not b.broke:             # the sign moved to another place
					b.swell = move_toward(b.swell, 0.0, delta * 2.0)
				elif b.age > LIES:
					b.swell = move_toward(b.swell, 0.0, delta / SINKS)
				if b.swell <= 0.0:
					all.erase(id)
	_draw()


## A blast did not close it: earth flies out, and the player reads why.
func _stays(b: Burrow, far: float) -> void:
	_burst(b, 1.2)
	if far > TELL or _told_in > 0.0:
		return
	_told_in = 4.0
	var hud := _world.module(&"hud")
	if hud:
		hud.note([&"hole", I18n.text("war.lastHole")])


func _crumbs(b: Burrow, n: int, speed: float) -> void:
	_effects.particles({"n": n, "p": b.place.origin, "jitter": b.radius * 0.7, "dir": Vector3.UP, "cone": 0.9, "speed": [0.4 * speed, speed], "tile": ZombieEffects.Tile.CHIP, "color": 0x3b2c1d, "size": 0.04, "life": 1.0, "gravity": 1.0, "drag": 0.4, "hold": true, "floor": b.place.origin.y})


func _burst(b: Burrow, k: float) -> void:
	if b.at.distance_to(_effects.ears()) > SEEN:
		return
	_effects.sound("z_dig", b.place.origin, k)
	_effects.quake(b.place.origin, 0.2 * k)
	_crumbs(b, roundi(22 * k), 4.0)
	_effects.particles({"n": 8, "p": b.place.origin, "jitter": b.radius * 0.6, "spread": 0.8, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a4a38, "alpha": 0.5, "size": [0.3, 1.5], "life": 1.6, "drag": 2.0})


func _draw() -> void:
	var n := 0
	var bare: Array[Vector3] = []
	for id in all:
		var b := all[id]
		if b.swell <= 0.0 or not b.stands:
			continue
		multimesh.set_instance_transform(n, Transform3D(b.place.basis.scaled_local(Vector3(b.radius, 1.0, b.radius)), b.place.origin))
		multimesh.set_instance_custom_data(n, Color(b.swell, b.open, fposmod(b.id * 0.618, 1.0), b.kind + (0.5 if b.broke else 0.0)))
		n += 1
		if b.broke:
			bare.append(Vector3(b.place.origin.x, b.place.origin.z, b.radius * 1.15))
	if bare != _bare:
		_bare = bare
		var plants := _world.module(&"plants")
		if plants:
			plants.set_bare(bare.duplicate())
	multimesh.visible_instance_count = n
	visible = n > 0
