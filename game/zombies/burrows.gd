class_name ZombieBurrows
extends Node3D
## The holes of an assault and of a held sector, as the server tells them: `burrow {b: [{id, p, r, g, st, at}]}`. A `sign` swells, an `open`
## one is a real hole in the ground (module `destruction`) with a loose rim, a `closed` one is loose soil that sinks. The soil of
## all of them is one material: a fine mesh near the eye, a coarse one farther away.

signal refuses(id: int)            ## this page sees that nobody can climb out there

const MOST := 64
const RIM_OF := 0.55 / 0.7          ## the rim of a hole against its radius on the server
const FINE := 25.0                 ## m
const PLATES := 14
const CLODS := 12.0                ## pieces that fly off a break
## The dust by the kind of the ground.
const DUST: Array[int] = [0x5a4a38, 0x6a6a6a, 0x77726a, 0x85807a, 0x85807a, 0x7a7468, 0xa58c62]
const READY := 2.0                 ## s before the break: the worker makes the hole
const CRUST := 1.1                 ## s after the break when the plates go (burrow.gdshader)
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
const CALM := 900.0                ## s: an old hole has no dust
const BOSS := 1.0                  ## m: a larger hole is that of a boss; in an assault it has a sign first
const TELL := 60.0                 ## m
const HURT := 0.62                 ## how wide a hole is after a grenade: its edge fell in
const LEFT := 0.5                  ## what is left of the loose soil where a blast closed a hole; it stays as long as the server keeps the hole
const DOWN := 1.2                  ## m under the ground: there lies what fell in …
const CHARGE := 0.9                ## … and there a charge
const REACH := 5.0                 ## m from the eye: so far a charge flies into a hole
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
	var since := 0.0               ## s since the break
	var crust := CRUST             ## s after the break when its crust goes: the first zombie pushes it
	var cut := false               ## `destruction` makes its hole …
	var opened := false            ## … and the ground is open
	var hit := -1.0                ## s since a blast in it, −1 = none
	var harm := 0                  ## grenades that hit it
	var blown := 0                 ## a blast closed it: 1 = grenades, 2 = C4
	var quiet := false             ## a boss of a counter attack made it: BossEntrance has the sounds and the earth

var all: Dictionary[int, Burrow] = {}
var material := ShaderMaterial.new()
var _near := MultiMesh.new()
var _far := MultiMesh.new()

var _world: World
var _effects: ZombieEffects
var _sounds: ClimbVoices
var _ask_in := 0.0
var _told_in := 0.0
var _cracks: Array[Transform3D] = []      ## the spots of an assault that comes, on the ground of this page
var _crack_spots: Array[Vector4] = []
var _crack_long := 0.0
var _bare: Array[Vector3] = []     ## what the lawn knows


func _init(world: World, effects: ZombieEffects) -> void:
	name = "Burrows"
	_world = world
	_effects = effects
	_sounds = ClimbVoices.new(effects)
	material.shader = preload("res://zombies/burrow.gdshader")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var shapes := _plates()
	for row: Array in [[_near, soil(shapes, [0.0, 0.36, 0.7, 0.88, 0.97, 1.02, 1.18, 1.4, 1.7, 2.05, 2.4], 28, true)], [_far, soil(shapes, [0.0, 0.7, 0.95, 1.0, 1.4, 1.8, 2.4], 14, false)]]:
		var m: MultiMesh = row[0]
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.mesh = row[1]
		m.instance_count = MOST
		m.visible_instance_count = 0
		m.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	visible = false


## The crust: a round piece in 14 plates, each the ground that is nearest to its middle. [{middle, ring: PackedVector2Array}]
static func _plates() -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 119
	var middles: Array[Vector2] = []
	for i in PLATES:
		var inner := i < 5
		var a := TAU * (i / 5.0 if inner else (i - 5 + 0.3) / 9.0) + rng.randf_range(-0.3, 0.3)
		middles.append(Vector2.from_angle(a) * ((0.52 if inner else 1.28) + rng.randf_range(-0.2, 0.2)))
	var out: Array[Dictionary] = []
	for i in PLATES:
		var ring := PackedVector2Array()
		for k in 18:
			ring.append(Vector2.from_angle(TAU * k / 18.0) * (1.72 + 0.1 * sin(k * 2.7)))
		for j in PLATES:
			if j == i:
				continue
			var way := (middles[j] - middles[i]).normalized()
			var edge := ((middles[i] + middles[j]) / 2.0).dot(way) - 0.018
			var cut := PackedVector2Array()
			for k in ring.size():
				var p := ring[k]
				var q := ring[(k + 1) % ring.size()]
				var dp := p.dot(way) - edge
				var dq := q.dot(way) - edge
				if dp <= 0.0:
					cut.append(p)
				if dp * dq < 0.0:
					cut.append(p.lerp(q, dp / (dp - dq)))
			ring = cut
		# torn edges: each long side has a corner more
		var torn := PackedVector2Array()
		for k in ring.size():
			var q := ring[(k + 1) % ring.size()]
			torn.append(ring[k])
			if ring[k].distance_to(q) > 0.3:
				torn.append(ring[k].lerp(q, rng.randf_range(0.35, 0.65)).move_toward(middles[i], rng.randf_range(0.02, 0.1)))
		ring = torn
		out.append({"middle": middles[i], "ring": ring})
	return out


## The soil as rings (1 = the rim) and the plates on it; UV = the middle of the plate, UV2 = (its number, 0 = the soil; 1 = its top, 2 = its side).
static func soil(plates: Array[Dictionary], rings: Array, sides: int, thick: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var faces := PackedInt32Array()
	var add := func(p: Vector3, n: Vector3, middle: Vector2, what: Vector2) -> void:
		points.append(p)
		normals.append(n)
		uv.append(middle)
		uv2.append(what)
	for r: float in rings:
		for i in sides:
			add.call(Vector3(cos(TAU * i / sides) * r, 0, sin(TAU * i / sides) * r), Vector3.UP, Vector2.ZERO, Vector2.ZERO)
	for k in rings.size() - 1:
		for i in sides:
			var a := k * sides + i
			var b := k * sides + (i + 1) % sides
			if k > 0:
				faces.append_array([a, a + sides, b])
			faces.append_array([b, a + sides, b + sides])
	for i in plates.size():
		var ring: PackedVector2Array = plates[i].ring
		var middle: Vector2 = plates[i].middle
		if not thick:             # far away 6 corners are enough
			var few := PackedVector2Array()
			for k in mini(6, ring.size()):
				few.append(ring[k * ring.size() / mini(6, ring.size())])
			ring = few
		var first := points.size()
		for p in ring:
			add.call(Vector3(p.x, 0.0, p.y), Vector3.UP, middle, Vector2(i + 1, 1))
		for k in range(1, ring.size() - 1):
			faces.append_array([first, first + k, first + k + 1])
		if not thick:
			continue
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			var side := (q - p).orthogonal().normalized()
			if side.dot(p - middle) < 0.0:
				side = -side
			first = points.size()
			for corner: Vector3 in [Vector3(p.x, 0, p.y), Vector3(q.x, 0, q.y), Vector3(p.x, -1, p.y), Vector3(q.x, -1, q.y)]:
				add.call(corner, Vector3(side.x, 0, side.y), middle, Vector2(i + 1, 2))
			faces.append_array([first, first + 2, first + 1, first + 1, first + 2, first + 3])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_TEX_UV2] = uv2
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
			if e.st == "closed" and not e.get("x", 0) or all.size() >= MOST:
				continue
			if e.st == "healed":
				continue
			_forget_at(Vector3(e.p[0], e.p[1], e.p[2]))
			b = Burrow.new()
			b.id = int(e.id)
			b.at = Vector3(e.p[0], e.p[1], e.p[2])
			b.radius = e.r
			b.kind = int(e.g)
			b.place = Transform3D(Basis.IDENTITY, b.at)
			b.quiet = e.st == "open" and b.radius > BOSS
			all[b.id] = b
			if e.st == "closed":           # it fell in before this page came
				b.st = "closed"
				b.broke = true
				b.swell = LEFT
		b.opens = e.at
		b.blown = maxi(b.blown, int(e.get("x", 0)))
		var harm := int(e.get("d", 0))
		if harm > b.harm and e.st == "open" and not first:
			_hurt(b)
		b.harm = harm
		if b.st == e.st:
			continue
		b.st = e.st
		b.age = 0.0
		if b.st == "open":
			b.broke = true
			b.checked = true
			b.swell = 1.0
			b.open = HURT if b.harm else 1.0
			if first:
				b.since = 60.0
			elif not b.quiet:
				_effects.sound("dig_push", b.place.origin)
				_crumbs(b, 8, 3.0)
		elif b.st == "closed" and b.broke and not b.quiet:
			_burst(b, 0.7)
		elif b.st == "healed":             # no effect: nobody is there
			b.st = "closed"
			b.blown = 0
			b.age = LIES


## The holes of the fights that are over: [[id, x, y, z, kind, radius], …]. They show at once, without an effect.
func take_scars(list: Array) -> void:
	take(list.map(func(s: Array) -> Dictionary: return {"id": s[0], "p": [s[1], s[2], s[3]], "g": s[4], "r": s[5], "st": "closed" if s.size() > 6 else "open", "x": s[6] if s.size() > 6 else 0, "at": 0.0}), true)


## A new hole in the place of an old one: the server says nothing more of the old one.
func _forget_at(at: Vector3) -> void:
	for id: int in all.keys():
		if all[id].at.distance_squared_to(at) < 1.0:
			_heal(all[id])
			all.erase(id)


func clear() -> void:
	for id in all:
		_heal(all[id])
	all.clear()
	_sounds.clear()
	_draw()


func stats() -> Array:
	return all.values().map(func(b: Burrow) -> Array: return [b.id, b.st, ZombieBrain.rounded(b.place.origin), snappedf(b.open, 0.01), b.checked, b.refused, b.harm, b.blown])


## The answer of the server comes in the same moment as the blast: a hole that stays open after it is the last one.
func blast(at: Vector3) -> void:
	for id in all:
		var b := all[id]
		if b.st == "open" and b.at.distance_to(at) <= BLAST:
			b.hit = 0.0


## The open hole whose mouth is over `at`, or null: what comes there rolls down.
func mouth(at: Vector3) -> Burrow:
	for id in all:
		var b := all[id]
		if b.st != "open" or not b.stands or b.since < b.crust:
			continue
		var to := at - b.place.origin
		# the ground falls to the middle of the hole, so what is under its edge comes there from farther away
		var wide := b.radius * RIM_OF * (b.open if to.y > -0.05 else 1.3)
		if to.y < 0.15 and to.y > -DOWN - 0.5 and Vector2(to.x, to.z).length() < wide:
			return b
	return null


## The hole that the eye `from` looks into along `way`, in reach and with nothing before it, or null.
func aimed(from: Vector3, way: Vector3) -> Burrow:
	if way.y > -0.05:
		return null
	for id in all:
		var b := all[id]
		if b.st != "open" or not b.stands:
			continue
		var t := (b.place.origin.y - from.y) / way.y
		var at := from + way * t
		if t > 0.0 and t < REACH and Vector2(at.x - b.place.origin.x, at.z - b.place.origin.z).length() < b.radius * RIM_OF and _world.ray(from, at - way * 0.1).is_empty():
			return b
	return null


## The place of a charge in the hole `b` as the server has it.
func charge_place(b: Burrow) -> Vector3:
	return b.at - Vector3(0, CHARGE, 0)


## C4 exploded in the hole `id`: it is gone at once, the crater of the blast comes. Returns {at, kind} for the picture, {} = this page does not know it.
func cave_in(id: int) -> Dictionary:
	var b: Burrow = all.get(id)
	if b == null:
		return {}
	b.st = "closed"
	b.blown = 2
	b.hit = -1.0
	b.age = 0.0
	b.open = 0.0
	b.swell = LEFT
	_heal(b)
	return {"at": b.place.origin, "kind": b.kind}


## A grenade in it: the edge falls in, it smokes, and the next one comes later.
func _hurt(b: Burrow) -> void:
	b.hit = -1.0
	var far := b.at.distance_to(_effects.ears())
	if far > SEEN:
		return
	_effects.sound("dig_soil_fall", b.place.origin, 1.0, 0.15)
	_crumbs(b, 16, 3.0)
	if far < TELL:
		var hud := _world.module(&"hud")
		if hud:
			hud.note([&"hole", I18n.text("war.holeHurt")])


## The driver makes the program at its first picture, for each form of a mesh: both stand far before the camera for 2 frames.
func warm_up() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for m: MultiMesh in [_near, _far]:
		m.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.01), camera.global_transform * Vector3(0, 0, -20)))
		m.set_instance_custom_data(0, Color(1, 3, 0, 0.5))
		m.visible_instance_count = 1
	visible = true
	for child: Node3D in get_children():
		child.visible = true
	for i in 2:
		await get_tree().process_frame
	_draw()


## How the zombie `z` starts: its hole broke for it, or was open.
func start_of(z: Zombie) -> ZombieClimb.Start:
	var b: Burrow = all.get(z.burrow)
	if b == null:
		return ZombieClimb.Start.LATER if z.burrow else ZombieClimb.Start.ALONE
	if z.up - b.opens > ZombieClimb.FIRST:
		return ZombieClimb.Start.LATER
	return ZombieClimb.Start.LEADER if z.leads else ZombieClimb.Start.FIRST


## Thin cracks at `spots`, `long` 0..1 (assault/signs.gd). A spot whose ground is not loaded waits.
func set_cracks(spots: Array[Vector4], long: float) -> void:
	_crack_long = long
	if spots != _crack_spots:
		_crack_spots = spots.duplicate()
		_cracks.clear()
	if long > 0.0 and _cracks.size() < _crack_spots.size():
		var b := Burrow.new()
		var spot := _crack_spots[_cracks.size()]
		b.at = Vector3(spot.x, spot.y, spot.z)
		b.st = "open"
		b.place = Transform3D(Basis.IDENTITY, b.at)
		if b.at.distance_to(_effects.ears()) < SEEN and check(b) != "wait":
			_cracks.append(b.place)


## What is heard of the zombies `list` that climb.
func hear_climbs(list: Array[Zombie]) -> void:
	_sounds.climbs(list)


## The first zombie of the hole `id` breaks the crust `s` after the ground opened.
func break_crust(id: int, s: float) -> void:
	if all.has(id):
		all[id].crust = s


# ---------------------------------------------------------------- the hole in the ground

## The real hole: asked for before the break, there at the break. A page that comes late gets it at once.
func _dig(b: Burrow, left: float) -> void:
	if not b.stands or b.st == "closed" or b.st == "sign" and left > READY:
		return
	var destruction := _world.module(&"destruction")
	if destruction == null or not destruction.has_method("prepare_burrow"):
		return
	if not b.cut:
		b.cut = destruction.prepare_burrow(b.id, b.place.origin, b.radius)
	if b.cut and b.st == "open" and b.since >= b.crust and not b.opened:      # the crust covers it until then
		b.opened = true
		destruction.open_burrow(b.id)


func _heal(b: Burrow) -> void:
	if b.cut:
		b.cut = false
		b.opened = false
		_world.module(&"destruction").close_burrow(b.id)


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
	_sounds.ground(all, delta)
	if all.is_empty() and (_cracks.is_empty() or _crack_long <= 0.0):
		if visible:
			_draw()
		return
	var ears := _effects.ears()
	for id: int in all.keys():
		var b := all[id]
		b.age += delta
		var d := b.at.distance_to(ears)
		var left := maxf(0.0, b.opens - now) if is_finite(now) else 0.0
		if b.broke:
			var was := b.since
			b.since = maxf(now - b.opens, 0.0) if is_finite(now) else b.since + delta
			if b.st == "open" and was < b.crust and b.since >= b.crust and b.since < b.crust + 1.0 and not b.quiet:
				_burst(b, 1.0)
		b.look_in -= delta
		if d < SEEN and b.look_in <= 0.0 and (not b.stands or b.st == "sign" and not b.checked):
			b.look_in = LOOK if left > LOOK + LATE else 0.2
			_look(b, left)
		_dig(b, left)
		match b.st:
			"sign":
				b.swell = move_toward(b.swell, clampf(1.0 - left / SIGN_S, 0.15, 1.0), delta)
				b.dust_in -= delta
				if b.dust_in <= 0.0 and d < NEAR and not (is_finite(now) and now > b.opens + LOST):
					b.dust_in = 0.3
					_effects.quake(b.place.origin, 0.05)
					_crumbs(b, 3, 1.2)
			"open":
				if b.harm:
					b.open = move_toward(b.open, HURT, delta)
					if d < NEAR and randf() < delta * 7.0:      # it smokes until it closes
						_effects.particles({"n": 1, "p": b.place.origin, "jitter": b.radius * 0.3, "dir": Vector3.UP, "cone": 0.25, "speed": [0.5, 1.1], "tile": ZombieEffects.Tile.SMOKE, "color": 0x2c2824, "alpha": 0.5, "size": [0.3, 1.7], "life": [2.4, 4.0], "drag": 0.3})
				b.dust_in -= delta
				if b.dust_in <= 0.0 and d < NEAR and b.since < CALM:
					b.dust_in = randf_range(0.5, 0.9)
					_effects.particles({"n": 1, "p": b.place.origin, "jitter": b.radius * 0.4, "dir": Vector3.UP, "cone": 0.3, "speed": [0.3, 0.7], "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a4a38, "alpha": 0.3, "size": [0.4, 1.3], "life": 2.6, "drag": 0.4})
				if b.hit >= 0.0:
					b.hit += delta
					if b.hit > ANSWER:
						b.hit = -1.0
						_stays(b, d)
			"closed":
				b.open = move_toward(b.open, 0.0, delta / FALLS)
				if b.open <= 0.0:
					_heal(b)
				if not b.broke:             # the sign moved to another place
					b.swell = move_toward(b.swell, 0.0, delta * 2.0)
				elif b.blown:
					b.swell = move_toward(b.swell, LEFT, delta / SINKS)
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
	var far := b.at.distance_to(_effects.ears())
	if far > SEEN:
		return
	if b.st == "open":
		_sounds.crust(b.place.origin, b.kind, b.radius > 1.0)
	else:
		_effects.sound("z_dig", b.place.origin, k)
		_effects.quake(b.place.origin, 0.2 * k)
	_crumbs(b, roundi(22 * k), 4.0)
	# at the height of a head the dust is thin and soon gone: who climbs is a fair target
	_effects.particles({"n": 8, "p": b.place.origin, "jitter": b.radius * 0.6, "spread": 0.8, "tile": ZombieEffects.Tile.SMOKE, "color": DUST[b.kind], "alpha": 0.45, "size": [0.3, 1.5], "life": 1.2, "drag": 2.0})
	var destruction := _world.module(&"destruction")
	if far < FINE and destruction and destruction.get("debris"):
		var thrown: Dictionary = destruction.debris.THROWN[b.kind]
		destruction.debris.eject({"up": 0.15, "pieces": [thrown.pieces[0]]}, b.place.origin, CLODS * k / thrown.pieces[0][1], b.radius, b.place.basis.y)


func _draw() -> void:
	var counts := [0, 0]
	var bare: Array[Vector3] = []
	var eye := _effects.ears()
	var ground := _world.module(&"destruction")
	if ground and not ground.has_method("dug"):
		ground = null
	for id in all:
		var b := all[id]
		if b.swell <= 0.0 or not b.stands:
			continue
		if b.blown == 2 and b.st == "closed" and ground and ground.dug(b.place.origin.x, b.place.origin.z):      # the crater is there
			continue
		var rim := b.radius * RIM_OF
		var coarse := int(b.at.distance_to(eye) > FINE)
		var to: MultiMesh = _far if coarse else _near
		var seed_of := fposmod(b.id * 0.618, 1.0) * 0.99
		to.set_instance_transform(counts[coarse], Transform3D(b.place.basis.scaled_local(Vector3(rim, 1.0, rim)), b.place.origin))
		to.set_instance_custom_data(counts[coarse], Color(b.open, maxf(0.0, b.since - b.crust + CRUST), seed_of + floorf((1.0 - b.swell) * 100.0), b.kind + 0.5) if b.broke else Color(b.swell, 0.0, seed_of, b.kind))
		counts[coarse] += 1
		if b.broke:
			bare.append(Vector3(b.place.origin.x, b.place.origin.z, b.radius * 1.5))
	if _crack_long > 0.0:
		for i in _cracks.size():
			var p := _cracks[i]
			if counts[0] + counts[1] >= MOST or all.values().any(func(b: Burrow) -> bool: return b.at.distance_squared_to(p.origin) < 1.0):
				continue
			var coarse := int(p.origin.distance_to(eye) > FINE)
			var to: MultiMesh = _far if coarse else _near
			to.set_instance_transform(counts[coarse], Transform3D(p.basis.scaled_local(Vector3(0.55, 1.0, 0.55)), p.origin))
			to.set_instance_custom_data(counts[coarse], Color(_crack_long - 1.0, 0.0, fposmod(i * 0.618 + 0.3, 1.0) * 0.99, _crack_spots[i].w))
			counts[coarse] += 1
	if bare != _bare:
		_bare = bare
		var plants := _world.module(&"plants")
		if plants:
			plants.set_bare(bare.duplicate())
	_near.visible_instance_count = counts[0]
	_far.visible_instance_count = counts[1]
	get_child(0).visible = counts[0] > 0
	get_child(1).visible = counts[1] > 0
	visible = counts[0] + counts[1] > 0
