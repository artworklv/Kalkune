extends Node3D
## The glass of the windows and doors (glass.js and windows.js of the old game): a whole pane stops a player, a shot breaks it
## from the point of its impact, jagged shards stay in the frame, the others fall as bodies. The server keeps the broken panes
## and mends them after 300 s. The worker of module `destruction` makes the cracks.

const REACH := 1.2                ## m from the axis of the player to the glass
const FACING := 0.6               ## cos of the largest angle between the view and the way out
const MIN_W := 0.4                ## m: a smaller pane lets nobody through
const MIN_H := 0.8
const SIDE := 0.25                ## m: half a player
const SILL := Vector2(-0.1, 1.35) ## m above the feet: where a player gets over
const REST := Vector2(0.5, 1.25)  ## m above the feet: where a gun can lie
const LAND: Array[float] = [0.55, 0.7, 0.85, 1.0]             ## m behind the glass: the first place that is free
const LIFT := 0.04                ## m: the feet pass this high over the sill
const FRAME := 0.07               ## m from the glass: the bars of the window itself, they stop nobody
const ASIDE: Array[float] = [0.0, 0.15, -0.15, 0.3, -0.3]     ## m: the ways beside a bar
const CELL := 4.0
const CUT := 0.2                  ## m: the cells of a pane at a hole
const MAX_BODIES := 160
const MAX_BODIES_BREAK := 48
const MAX_GLITTER := 120
const SHARD_LIFE := 8.0
const LAYER_DEBRIS := 32

## A pane broke at `at`. `still` = it was broken before the player came.
signal broke(index: int, at: Vector3, still: bool)
signal mended(index: int)

class Pane:
	var index: int
	var width: float
	var height: float
	var frame: Transform3D        ## x along the pane, y up, z = its normal; in the frame of the leaf if it has one
	var door: Site.Door
	var house: int
	var material: String
	var uv: Array
	var broken := false
	var cut := false              ## a hole took a part of it
	var body: StaticBody3D
	var parts: Break

	## The frame of the pane in the game now.
	func place() -> Transform3D:
		return door.pose() * frame if door else frame

	func centre() -> Vector3:
		return place() * Vector3(width / 2.0, height / 2.0, 0)

class Shard:
	var body: RID
	var shape: RID
	var hull: Array
	var delay: float
	var age := 0.0
	var at: Vector3
	var speed: Vector3
	var spin: Vector3
	var mass: float
	var shown := true

class Break:
	var remains: MeshInstance3D
	var loose: MeshInstance3D
	var image: Image
	var texture: ImageTexture
	var shards: Array[Shard] = []
	var floor_y := -INF

var world: World
var panes: Array[Pane] = []
var _grid: Dictionary[Vector2i, Array] = {}       ## the windows by the ground that they touch
var _all: Dictionary[Vector2i, Array] = {}        ## each pane by the place of its middle
var _of_door: Dictionary[int, Array] = {}
var _materials: Dictionary[String, ShaderMaterial] = {}
var _falling: Array[Break] = []
var _bodies := 0
var _last := {"key": "", "until": 0, "win": {}}


func setup(given: World) -> void:
	world = given
	var by_name: Dictionary[String, Site.Door] = {}
	for door in world.site.doors:
		by_name[door.title] = door
	var start: Array[int] = [0]
	for h: Dictionary in world.meta.houses:
		start.append(start[-1] + int(h.panes))
	var list: Array = world.meta.panes + world.kv.panes + world.meta.extraPanes
	for i in list.size():
		var m: Dictionary = list[i]
		var pane := Pane.new()
		pane.index = i
		var u := Vector3(m.u[0], m.u[1], m.u[2])
		var v := Vector3(m.v[0], m.v[1], m.v[2])
		pane.width = u.length()
		pane.height = v.length()
		var n := u.cross(v).normalized()
		pane.frame = Transform3D(Basis(u.normalized(), n.cross(u.normalized()), n), Vector3(m.o[0], m.o[1], m.o[2]))
		pane.door = by_name.get(m.door) if m.door != null else null
		pane.material = "k16_%s" % m.m
		pane.uv = m.get("uv", [0, 1])
		pane.house = int(m.h) if m.has("h") else pane.door.house if pane.door else _house_of(i, start)
		panes.append(pane)
		_make_body(pane)
		if pane.door:
			if not _of_door.has(pane.door.index):
				_of_door[pane.door.index] = []
			_of_door[pane.door.index].append(pane)
		else:
			var c := pane.centre()
			_enter(_grid, pane, c, pane.width)
		_enter(_all, pane, pane.centre(), 0.0)
		if i % 512 == 511:
			await get_tree().process_frame
	var destruction := world.module(&"destruction")
	if destruction:
		destruction.hole_made.connect(_on_hole)
		destruction.restored.connect(_on_restored)
	var net := world.module(&"net")
	if net:
		net.event.connect(_on_event)
		if not net.welcome.is_empty():
			_on_event(net.welcome)


## The first broken pane does not stop the game: its programs are ready.
func warm_up() -> void:
	var destruction := world.module(&"destruction")
	if destruction == null:
		return
	var kinds: Dictionary[String, Material] = {}
	for pane in panes:
		kinds[pane.material] = _material(pane, true)
		kinds[pane.material + " stuck"] = _material(pane, false)
	await destruction.warm(kinds.values())


static func _house_of(index: int, start: Array[int]) -> int:
	for h in range(start.size() - 1, -1, -1):
		if index >= start[h]:
			return h      # the panes of the quarter come after the last house of the meta
	return 0


static func _enter(grid: Dictionary[Vector2i, Array], pane: Pane, c: Vector3, r: float) -> void:
	for x in range(floori((c.x - r) / CELL), floori((c.x + r) / CELL) + 1):
		for z in range(floori((c.z - r) / CELL), floori((c.z + r) / CELL) + 1):
			var key := Vector2i(x, z)
			if not grid.has(key):
				grid[key] = []
			grid[key].append(pane)


# the panes whose middle is in the cells round a point
func _panes_round(at: Vector3, r: float) -> Array[Pane]:
	var out: Array[Pane] = []
	for x in range(floori((at.x - r) / CELL), floori((at.x + r) / CELL) + 1):
		for z in range(floori((at.z - r) / CELL), floori((at.z + r) / CELL) + 1):
			out.append_array(_all.get(Vector2i(x, z), []))
	return out


func _make_body(pane: Pane) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(pane.width, pane.height, 0.012)
	var node := CollisionShape3D.new()
	node.shape = shape
	pane.body = StaticBody3D.new()
	pane.body.collision_layer = Site.LAYER_PANES
	pane.body.collision_mask = 0
	pane.body.set_meta("pane", pane.index)
	pane.body.set_meta("surface", "glass")
	pane.body.transform = pane.frame.translated_local(Vector3(pane.width / 2.0, pane.height / 2.0, 0))
	pane.body.add_child(node)
	if pane.door:
		pane.door.body.add_child(pane.body)
	else:
		add_child(pane.body)


# ---------------------------------------------------------------- rays

## The whole panes on the way, the nearest first: [{index, position, t (m from `from`), door (−1 = a window)}].
func shot(from: Vector3, to: Vector3) -> Array:
	var out := []
	var q := PhysicsRayQueryParameters3D.create(from, to, Site.LAYER_PANES)
	q.hit_from_inside = true
	for i in 32:
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		q.exclude = q.exclude + [hit.rid]
		var pane := panes[hit.collider.get_meta("pane")] if hit.collider.has_meta("pane") else null
		if pane and not pane.broken and not _in_hole(hit.position):
			out.append({"index": pane.index, "position": hit.position, "t": from.distance_to(hit.position), "door": pane.door.index if pane.door else -1})
	return out


func first_pane(from: Vector3, to: Vector3) -> Dictionary:
	var list := shot(from, to)
	return list[0] if list else {}


## The way goes through the glass opening of the leaf, whole or broken: the leaf does not stop a shot there.
func leaf_open(door: int, from: Vector3, to: Vector3) -> bool:
	for pane: Pane in _of_door.get(door, []):
		var f := pane.place().affine_inverse()
		var a := f * from
		var b := f * to
		if absf(a.z - b.z) < 1e-6:
			continue
		var t := a.z / (a.z - b.z)
		var p := a.lerp(b, t)
		if t >= 0.0 and t <= 1.0 and p.x > 0.0 and p.x < pane.width and p.y > 0.0 and p.y < pane.height:
			return true
	return false


## The whole panes of the leaf `door` break; `from` = who strikes it.
func break_leaf(door: int, from: Vector3) -> void:
	for pane: Pane in _of_door.get(door, []):
		if not pane.broken:
			break_pane(pane.index, null, null, 2.0, from)


func is_broken(index: int) -> bool:
	return index >= 0 and index < panes.size() and panes[index].broken


## The whole panes within `radius` of a blast that it sees.
func panes_near(at: Vector3, radius: float) -> Array[int]:
	var out: Array[int] = []
	for pane in _panes_round(at, radius + 3.0):
		if pane.broken or pane.centre().distance_to(at) > radius + 3.0:
			continue
		var q := _closest(pane, at)
		var d := q.distance_to(at)
		if d > radius or _in_hole(q):
			continue
		# the sight goes to a point 5 cm inside the edge: the frame beside the glass must not block it
		var s := q.move_toward(pane.centre(), 0.05)
		if s.distance_to(at) > 0.02:
			var hit := world.ray(at, s, Site.LAYER_WORLD)
			if hit and hit.position.distance_to(s) > 0.02:
				continue
		out.append(pane.index)
	return out


func _closest(pane: Pane, to: Vector3) -> Vector3:
	var f := pane.place()
	var p := f.affine_inverse() * to
	return f * Vector3(clampf(p.x, 0, pane.width), clampf(p.y, 0, pane.height), 0)


func _in_hole(at: Vector3) -> bool:
	var destruction := world.module(&"destruction")
	return destruction != null and destruction.in_hole(at)


# ---------------------------------------------------------------- the break

## Breaks a pane at the game point `at` (null: the point nearest to `from`, or its middle) along `way` (null: away from `from`).
## `power`: a bullet 1, a blast 3. `clear`: no shard stays in the frame.
func break_pane(index: int, at: Variant = null, way: Variant = null, power := 1.0, from: Variant = null, clear := false) -> void:
	_break(index, at, way, power, from, clear or power >= 3.0, false)


func _break(index: int, at: Variant, way: Variant, power: float, from: Variant, clear: bool, still: bool) -> void:
	if index < 0 or index >= panes.size() or panes[index].broken:
		return
	var pane := panes[index]
	pane.broken = true
	pane.body.collision_layer = 0
	var f := pane.place()
	var n := f.basis.z
	var point: Vector3 = at if at != null else _closest(pane, from) if from != null else pane.centre()
	var dir: Vector3 = way if way != null else (point - from) if from != null else n
	dir = dir.normalized() if dir.length_squared() > 1e-8 else n
	broke.emit(index, point, still)
	var destruction := world.module(&"destruction")
	if destruction == null:
		world.site.show_pane(index, false)
		return
	var p := f.affine_inverse() * point
	var d := f.basis.inverse() * dir
	var side := 1.0 if d.z >= 0.0 else -1.0
	var pack: Pack = await destruction.fracture({"i": index, "w": pane.width, "h": pane.height, "at": [p.x, p.y], "material": pane.material.trim_prefix("k16_"),
		"uv": pane.uv, "dir": [d.x, d.y, d.z], "side": side, "power": power, "still": still, "clear": clear})
	if not pane.broken:
		return      # mended while the worker worked
	world.site.show_pane(index, false)
	if pack == null:
		return
	var b := Break.new()
	pane.parts = b
	if pack.doc.stuck != null:
		b.remains = MeshInstance3D.new()
		b.remains.mesh = _mesh(pack, pack.doc.stuck)
		b.remains.material_override = _material(pane, false)
		b.remains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.remains.transform = pane.frame
		if pane.door:
			pane.door.body.add_child(b.remains)
		else:
			add_child(b.remains)
	if still:
		return
	f = pane.place()
	var under := world.ray(point + n * side * 0.3, point + n * side * 0.3 - Vector3(0, 40, 0), Site.LAYER_WORLD)
	b.floor_y = under.position.y if under else -INF
	var list: Array = pack.doc.shards
	b.image = Image.create_empty(maxi(1, list.size()), 2, false, Image.FORMAT_RGBAF)
	var turn := f.basis.get_rotation_quaternion()
	var glitter := 0
	var count := 0
	for i in list.size():
		var q: Dictionary = list[i]
		var s := Shard.new()
		s.at = f * Vector3(q.c[0], q.c[1], 0)
		s.speed = f.basis * Vector3(q.v[0], q.v[1], q.v[2])
		b.image.set_pixel(i, 0, Color(s.at.x, s.at.y, s.at.z, 1.0))
		b.image.set_pixel(i, 1, Color(turn.x, turn.y, turn.z, turn.w))
		b.shards.append(s)
		if q.hull == null or count >= MAX_BODIES_BREAK:
			s.shown = false
			b.image.set_pixel(i, 0, Color(0, 0, 0, 0))
			for k in clampi(roundi(q.area / 0.0001), 1, 3):
				if glitter < MAX_GLITTER:
					glitter += 1
					_glitter(1, s.at, s.speed, 0.5, 0.02, 0.008, 22.0, b.floor_y)
			continue
		count += 1
		s.hull = q.hull
		s.delay = q.delay
		s.spin = Vector3(q.w[0], q.w[1], q.w[2])
		s.mass = maxf(0.002, q.area * pack.doc.half * 2.0 * 2500.0)
	b.texture = ImageTexture.create_from_image(b.image)
	if pack.doc.loose != null:
		b.loose = MeshInstance3D.new()
		b.loose.mesh = _mesh(pack, pack.doc.loose)
		var m := _material(pane, true).duplicate() as ShaderMaterial
		m.set_shader_parameter("parts", b.texture)
		b.loose.material_override = m
		b.loose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.loose.custom_aabb = AABB(f.origin - Vector3(8, 30, 8), Vector3(16, 38, 16))
		add_child(b.loose)
	var fx := world.module(&"fx")
	if fx:                        # the dust of the glass
		fx.particles({"n": 6, "p": point, "v": n * side * 0.6, "spread": 0.5, "tile": 1, "color": 0xf2f2f0, "alpha": 0.45, "size": [0.06, 0.3], "life": 0.8, "drag": 3.0})
	_falling.append(b)
	for i in b.shards.size():
		if b.shards[i].shown and b.shards[i].delay <= 0.0:
			_launch(b, i)


func _mesh(pack: Pack, m: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(m.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(m.nor)
	a[Mesh.ARRAY_TEX_UV] = pack.vec2(m.uv)
	a[Mesh.ARRAY_COLOR] = pack.colors(m.col)
	a[Mesh.ARRAY_INDEX] = pack.ints(m.idx)
	a[Mesh.ARRAY_CUSTOM0] = pack.floats(m.id)
	var cell := PackedFloat32Array()
	cell.resize(a[Mesh.ARRAY_VERTEX].size())
	cell.fill(2000.0)      # holes cut each face of it
	a[Mesh.ARRAY_CUSTOM1] = cell
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return mesh


func _material(pane: Pane, loose: bool) -> ShaderMaterial:
	var house := -1 if loose else pane.house
	var key := "%s|%d|%s" % [pane.material, house, loose]
	if not _materials.has(key):
		var m := world.site.material(pane.material, house, Site.Role.SHARDS if loose else Site.Role.STATIC, true)
		if house >= 0:
			world.module(&"destruction").give_rules(m, house)
		_materials[key] = m
	return _materials[key]


func _launch(b: Break, i: int) -> void:
	var s := b.shards[i]
	s.delay = 0.0
	if _bodies >= MAX_BODIES:
		for old in _falling:
			for o in old.shards:
				_stop(o)
			if _bodies < MAX_BODIES:
				break
	var q := b.image.get_pixel(i, 1)
	var points := PackedVector3Array()
	for p: Array in s.hull:
		points.append(Vector3(p[0], p[1], p[2]))
	s.shape = PhysicsServer3D.convex_polygon_shape_create()
	PhysicsServer3D.shape_set_data(s.shape, points)
	s.body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(s.body, PhysicsServer3D.BODY_MODE_RIGID)
	PhysicsServer3D.body_add_shape(s.body, s.shape)
	PhysicsServer3D.body_set_collision_layer(s.body, LAYER_DEBRIS)
	PhysicsServer3D.body_set_collision_mask(s.body, Site.LAYER_WORLD | 16)
	PhysicsServer3D.body_set_param(s.body, PhysicsServer3D.BODY_PARAM_MASS, s.mass)
	PhysicsServer3D.body_set_param(s.body, PhysicsServer3D.BODY_PARAM_BOUNCE, 0.15)
	PhysicsServer3D.body_set_param(s.body, PhysicsServer3D.BODY_PARAM_FRICTION, 0.6)
	PhysicsServer3D.body_set_param(s.body, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, 0.1)
	PhysicsServer3D.body_set_param(s.body, PhysicsServer3D.BODY_PARAM_ANGULAR_DAMP, 0.3)
	PhysicsServer3D.body_set_enable_continuous_collision_detection(s.body, true)
	PhysicsServer3D.body_set_space(s.body, get_world_3d().space)
	PhysicsServer3D.body_set_state(s.body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(Quaternion(q.r, q.g, q.b, q.a).normalized()), s.at))
	PhysicsServer3D.body_set_state(s.body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, s.speed)
	PhysicsServer3D.body_set_state(s.body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, s.spin)
	_bodies += 1


func _stop(s: Shard) -> void:
	if not s.body.is_valid():
		return
	PhysicsServer3D.free_rid(s.body)
	PhysicsServer3D.free_rid(s.shape)
	s.body = RID()
	_bodies -= 1


func _physics_process(delta: float) -> void:
	for b: Break in _falling.duplicate():
		var busy := false
		for i in b.shards.size():
			var s := b.shards[i]
			if s.delay > 0.0:
				busy = true
				s.delay -= delta
				if s.delay <= 0.0:
					_launch(b, i)
				continue
			if not s.body.is_valid():
				continue
			busy = true
			s.age += delta
			var t: Transform3D = PhysicsServer3D.body_get_state(s.body, PhysicsServer3D.BODY_STATE_TRANSFORM)
			var q := t.basis.get_rotation_quaternion()
			var lost := t.origin.y < b.floor_y - 6.0
			b.image.set_pixel(i, 0, Color(t.origin.x, t.origin.y, t.origin.z, 0.0 if lost else 1.0))
			b.image.set_pixel(i, 1, Color(q.x, q.y, q.z, q.w))
			if lost or s.age > SHARD_LIFE or PhysicsServer3D.body_get_state(s.body, PhysicsServer3D.BODY_STATE_SLEEPING):
				_stop(s)
		b.texture.update(b.image)
		if not busy:
			_falling.erase(b)


## The shards that stay in the frame of a broken pane fall out: a body or a barrel goes through. True = there were some.
func knock_out(index: int) -> bool:
	var pane := panes[index]
	if pane.parts == null or pane.parts.remains == null:
		return false
	pane.parts.remains.queue_free()
	pane.parts.remains = null
	var c := pane.centre()
	var side := pane.place().basis.z * 0.2
	var under := world.ray(c + side, c + side + Vector3(0, -40, 0), Site.LAYER_WORLD)
	_glitter(24, c, Vector3(0, -0.5, 0), 0.8, pane.width / 2.0, 0.012, 6.0, under.position.y if under else -1e4)
	return true


## Pieces too small for a body: they lie for a while and are gone.
func _glitter(n: int, at: Vector3, speed: Vector3, spread: float, jitter: float, size: float, life: float, floor_y: float) -> void:
	var fx := world.module(&"fx")
	if fx:
		fx.particles({"n": n, "p": at, "v": speed, "spread": spread, "jitter": jitter, "tile": 5, "color": 0xe8f4f0, "size": [size, size], "size_jitter": 0.5, "life": life,
			"gravity": 1.0, "drag": 0.4, "spin": 20.0, "floor": maxf(floor_y, -1e4), "hold": true})


## The pane is whole again.
func mend(index: int) -> void:
	if not is_broken(index):
		return
	var pane := panes[index]
	pane.broken = false
	pane.body.collision_layer = Site.LAYER_PANES
	world.site.show_pane(index, true)
	_drop(pane)
	mended.emit(index)


func _drop(pane: Pane) -> void:
	var b := pane.parts
	pane.parts = null
	if b == null:
		return
	for s in b.shards:
		_stop(s)
	_falling.erase(b)
	for node: MeshInstance3D in [b.remains, b.loose]:
		if node:
			node.queue_free()


func _exit_tree() -> void:
	for pane in panes:
		if pane.parts:
			for s in pane.parts.shards:
				_stop(s)


## The broken panes of the server: only the shards in their frames.
func set_broken(list: Array) -> void:
	for pane in panes:
		mend(pane.index)
	for i: int in list:
		if i < panes.size():
			_break(i, null, null, 1.0, null, false, true)


# ---------------------------------------------------------------- the window in front of a player

## The window in front of a player on foot with the feet at `feet`, {} = none. Keys: index (the pane), centre, along (unit, along
## the sill), out (unit, the way through), width, height, dist (m to the glass), lat (his place along `along`), sill (game height),
## rest (a gun can lie there), jump (the way is free) and land (the feet behind the window), town (a pane of the territory).
func window_at(feet: Vector3, forward: Vector3) -> Dictionary:
	var best := {}
	for p in _windows_near(feet):
		var w := _approach(p, feet, forward)
		if not w.is_empty() and (best.is_empty() or w.off + w.dist < best.off + best.dist):
			best = w
	if best.is_empty():
		_last.key = ""
		return best
	# the rays only after a step or a turn to another window
	var key := "%s|%s|%s" % [best.town, best.index, feet.snapped(Vector3.ONE * 0.01)]
	if _last.key == key and Time.get_ticks_msec() < _last.until:
		return _last.win
	if not window_gone(best):
		best.lat = _beside_bars(best)
		best.rest = best.up >= REST.x and best.up <= REST.y and _clear(best, 0.6)
		for out in LAND:
			var at := window_point(best, out, best.lat, LIFT)
			if _fits(at) and _clear(best, out):
				best.jump = true
				best.land = at
				break
	var win := best if best.rest or best.jump else {}
	_last = {"key": key, "until": Time.get_ticks_msec() + 300, "win": win}
	return win


## A point of the opening: `out` m behind the glass, `lat` along the sill, `up` m over it.
func window_point(win: Dictionary, out: float, lat: float, up: float) -> Vector3:
	var p: Vector3 = win.centre + win.along * lat + win.out * out
	return Vector3(p.x, win.sill + up, p.z)


## A hole took the window.
func window_gone(win: Dictionary) -> bool:
	return _in_hole(win.centre)


## The own body or the barrel goes through a window: a whole pane breaks (the server tells the others), of a broken one the last
## shards fall.
func smash(win: Dictionary, at: Vector3, way: Vector3) -> void:
	if win.town:
		world.module(&"territory").smash(win.index, way)
		return
	var audio := world.module(&"audio")
	if is_broken(win.index):
		if knock_out(win.index) and audio:
			audio.play("glass_shards", at)
		return
	break_pane(win.index, at, way, 1.0, null, true)
	if audio:
		audio.glass(at)
	var net := world.module(&"net")
	if net:
		net.send({"t": "smash", "g": [win.index]})


func _windows_near(feet: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[int, bool] = {}
	var r := REACH + 1.0
	for x in range(floori((feet.x - r) / CELL), floori((feet.x + r) / CELL) + 1):
		for z in range(floori((feet.z - r) / CELL), floori((feet.z + r) / CELL) + 1):
			for pane: Pane in _grid.get(Vector2i(x, z), []):
				if seen.has(pane.index):
					continue
				seen[pane.index] = true
				var c := pane.centre()
				if Vector2(c.x - feet.x, c.z - feet.z).length() < r + Vector2(pane.width, pane.height).length() / 2.0:
					out.append({"town": false, "index": pane.index, "centre": c, "along": pane.frame.basis.x, "normal": pane.frame.basis.z, "width": pane.width, "height": pane.height})
	var town := world.module(&"territory")
	if town and town.has_method(&"panes_near"):
		out.append_array(town.panes_near(feet, r))
	return out


# how a player stands at the pane `p`, {} = not at this window
static func _approach(p: Dictionary, feet: Vector3, forward: Vector3) -> Dictionary:
	var n: Vector3 = p.normal
	if p.width < MIN_W or p.height < MIN_H or absf(n.y) > 0.1:
		return {}
	var up: float = p.centre.y - p.height / 2.0 - feet.y
	if up < SILL.x or up > SILL.y:
		return {}
	var d := feet - (p.centre as Vector3)
	var across := d.x * n.x + d.z * n.z
	var beside: float = d.x * p.along.x + d.z * p.along.z
	if absf(across) > REACH or absf(beside) > p.width / 2.0 + SIDE:
		return {}
	var way := -1.0 if across > 0.0 else 1.0
	var flat := Vector2(forward.x, forward.z).normalized()
	if (flat.x * n.x + flat.y * n.z) * way < FACING:
		return {}
	var room := maxf(0.0, p.width / 2.0 - SIDE)
	return {"town": p.town, "index": p.index, "centre": p.centre, "along": p.along, "out": Vector3(n.x * way, 0, n.z * way).normalized(), "width": p.width, "height": p.height,
		"dist": absf(across), "lat": clampf(beside, -room, room), "off": absf(beside), "up": up, "sill": feet.y + up, "rest": false, "jump": false, "land": Vector3.ZERO}


# the free way from `from` m before (−) or behind (+) the glass toward it, at most to the other side of the frame
func _free(win: Dictionary, from: float, lat: float, up: float) -> float:
	var a := window_point(win, from, lat, up)
	var far := absf(from) + FRAME
	var hit := world.ray(a, a + (win.out as Vector3) * far * (1.0 if from < 0.0 else -1.0), Site.LAYER_WORLD)
	return a.distance_to(hit.position) if hit else far


# nothing but the frame stands in the opening from the player to `behind` m behind the glass: 9 rays from each side
func _clear(win: Dictionary, behind: float) -> bool:
	for up: float in [0.15, 0.45, 0.75]:
		for side: float in [-0.15, 0.0, 0.15]:
			if _free(win, -win.dist, win.lat + side, up) < win.dist - FRAME or _free(win, behind, win.lat + side, up) < behind - FRAME:
				return false
	return true


# the way nearest to the player where no bar of the frame is before his eye
func _beside_bars(win: Dictionary) -> float:
	var most := maxf(0.0, win.width / 2.0 - SIDE)
	for d in ASIDE:
		var lat: float = win.lat + d
		if absf(lat) <= most + 1e-6 and _free(win, -win.dist, lat, 0.4) >= win.dist + FRAME - 0.01 and _free(win, -win.dist, lat, 0.75) >= win.dist + FRAME - 0.01:
			return lat
	return win.lat


# a crouched player fits with the feet at `at`
func _fits(at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = Player.RADIUS - 0.005
	shape.height = Player.CROUCH_H
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform.origin = at + Vector3(0, Player.CROUCH_H / 2.0, 0)
	q.collision_mask = Site.LAYER_WORLD
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------------------------------------------------------------- holes and the server

# a pane in a hole stops nobody
func _on_hole(_house: int, at: Vector3, radius: float) -> void:
	for pane in _panes_round(at, radius + 1.0):
		if not pane.broken and _closest(pane, at).distance_to(at) < radius + 0.3:
			_cut(pane)


## The body of a pane is what no hole took: rows of boxes of whole cells.
func _cut(pane: Pane) -> void:
	var nx := maxi(2, ceili(pane.width / CUT))
	var ny := maxi(2, ceili(pane.height / CUT))
	var cell := Vector2(pane.width / nx, pane.height / ny)
	var place := pane.place()
	var boxes: Array[Rect2] = []
	var lost := false
	for y in ny:
		var from := -1
		for x in nx + 1:
			var whole := x < nx and not _in_hole(place * Vector3((x + 0.5) * cell.x, (y + 0.5) * cell.y, 0))
			lost = lost or x < nx and not whole
			if whole and from < 0:
				from = x
			elif not whole and from >= 0:
				boxes.append(Rect2(from * cell.x, y * cell.y, (x - from) * cell.x, cell.y))
				from = -1
	if not lost and not pane.cut:
		return
	pane.cut = lost
	for n in pane.body.get_children():
		pane.body.remove_child(n)
		n.queue_free()
	if not lost:
		boxes = [Rect2(0, 0, pane.width, pane.height)]
	for r in boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(r.size.x, r.size.y, 0.012)
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = Vector3(r.get_center().x - pane.width / 2.0, r.get_center().y - pane.height / 2.0, 0)
		pane.body.add_child(node)


func _on_restored(house: int) -> void:
	for pane in panes:
		if house >= 0 and pane.house != house:
			continue
		if pane.broken:
			mend(pane.index)
		if pane.cut:
			_cut(pane)


func _on_event(event: Dictionary) -> void:
	match event.get("t", ""):
		"welcome":
			set_broken(event.get("glass", []))
		"mend":
			for i: int in event.i if event.i is Array else [event.i]:
				mend(i)
		"smash":
			for i: int in event.g:
				if not is_broken(i):
					break_pane(i, null, null, 1.0, null, true)
					var audio := world.module(&"audio")
					if audio and i < panes.size():
						audio.glass(panes[i].centre())
