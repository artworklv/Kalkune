class_name TurretPlan
extends Node3D
## A turret that does not stand yet (#139): its pale picture before the player and the fan on the ground with its arc and its range. What a wall
## hides from it is dark. `WorksBuilder` has the key, the wheel and the click; it asks this for the place, the reason and the words.
##
## The page checks what needs its geometry (slope, room, water, roof, road, doors), and also the rules of the server that it can see. The server checks again.

const NEAR := 1.2                 ## m from the feet
const FAR := 3.0
const TURN := PI / 12.0
const FOOT := 0.56                ## m from the middle to a foot
const STEEP := 0.2126             ## tan 12 degrees between the feet
const HIGH := 1.6                 ## m of free room
const OVER := 0.36                ## m: what is lower is ground
const DOOR := 4.0
const ROAD := 0.6                 ## m beside a carriageway
const RAYS := 25
const EACH := 6                   ## rays in one step of the physics
const MOVED := 0.1                ## m and …
const TURNED := deg_to_rad(3.0)   ## … rad: from here on the fan is new
const RINGS: Array[float] = [0.75, 3.0, 7.0, 13.0, 22.0, 33.0, 45.0, 62.0, 90.0]
const ROADS: Array[String] = ["main", "street", "service"]
const LIFT := 0.07

var k := 0
var of := 0                       ## the turret that turns at its place, 0 = a new one
var pose := Transform3D.IDENTITY
var why := &""
var reach := PackedFloat32Array()     ## m that each ray is free
var rays := 0

var _world: World
var _turrets: Node3D
var _ground: WorksGround
var _ghost := MeshInstance3D.new()
var _fan := MeshInstance3D.new()
var _good: StandardMaterial3D = WorksOutline.new_paint()
var _next := 0                    ## the ray that comes next; RAYS = the fan is complete
var _fresh := Transform3D.IDENTITY
var _meshes: Dictionary[int, ArrayMesh] = {}
var _query := PhysicsRayQueryParameters3D.new()
var _bad := false


func _init(world: World, turrets: Node3D) -> void:
	_world = world
	_turrets = turrets
	name = "Plan"
	top_level = true
	visible = false
	reach.resize(RAYS)
	for node: MeshInstance3D in [_ghost, _fan]:
		node.material_override = _good
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(node)
	_query.collision_mask = TurretEyes.MASK
	set_physics_process(false)


func _kind() -> Dictionary:
	return _turrets.kinds[k]


func _rules() -> Dictionary:
	return _turrets.rules


## Begins with kind `kind`, or turns the turret `id`.
func begin(kind: int, id := 0) -> void:
	k = kind
	of = id
	why = &""
	_ground = _turrets.ground()
	_fresh = Transform3D.IDENTITY
	_next = RAYS
	set_physics_process(true)


func end() -> void:
	visible = false
	set_physics_process(false)


# ---------------------------------------------------------------- the place

## Where it stands for this look of the player, `turn` steps of the wheel.
func aim(eye: Vector3, way: Vector3, feet: Vector3, yaw: float, turn: int) -> Transform3D:
	if of and _turrets.all.has(of):
		var t: Turret = _turrets.all[of]
		return Transform3D(Basis(Vector3.UP, t.yaw + turn * TURN), t.at())
	var hit := _world.ray(eye, eye + way * 7.0, Site.LAYER_WORLD)
	var at: Vector3 = hit.position if hit else eye + way * 7.0
	var flat := Vector2(at.x - feet.x, at.z - feet.z)
	if flat.length() < 0.01:
		flat = Vector2(-sin(yaw), -cos(yaw)) * NEAR
	flat = flat.normalized() * clampf(flat.length(), NEAR, FAR)
	at = Vector3(feet.x + flat.x, feet.y, feet.z + flat.y)
	return Transform3D(Basis(Vector3.UP, yaw + turn * TURN), Vector3(at.x, WorksGround.land(_world, at)[0], at.z))


func move(eye: Vector3, way: Vector3, feet: Vector3, yaw: float, turn: int) -> void:
	pose = aim(eye, way, feet, yaw, turn)
	visible = not is_nan(pose.origin.y)
	if not visible:
		return
	_ghost.transform = pose
	_ghost.visible = of == 0
	if not _meshes.has(k) and _turrets.models:
		_meshes[k] = _pale(_turrets.models.corners(k))
	_ghost.mesh = _meshes.get(k)
	var off := absf(wrapf(pose.basis.get_euler().y - _fresh.basis.get_euler().y, -PI, PI))
	if _next >= RAYS and (_fresh.origin.distance_to(pose.origin) > MOVED or off > TURNED or _fresh == Transform3D.IDENTITY):
		_next = 0
		_fresh = pose


## Pale triangles in the vertex form of the outline of a wall.
static func _pale(corners: PackedVector3Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var colors := PackedColorArray()
	for i in range(0, corners.size(), 3):
		var normal := (corners[i + 2] - corners[i]).cross(corners[i + 1] - corners[i]).normalized()
		# a little light from above, so that the parts do not run into each other
		var shade := Color(1, 1, 1, 0.13 + 0.13 * absf(normal.y) + 0.05 * absf(normal.x))
		colors.append_array([shade, shade, shade])
	a[Mesh.ARRAY_VERTEX] = corners
	a[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


func paint(good: bool, alpha := 1.0) -> void:
	_good.albedo_color = Color(WorksOutline.GREEN if good else WorksOutline.RED, alpha)
	if good == _bad:
		_bad = not good
		if _next >= RAYS:
			_draw_fan()


# ---------------------------------------------------------------- the fan

func _physics_process(_delta: float) -> void:
	rays = 0
	if _next >= RAYS or not visible:
		return
	var half := deg_to_rad(float(_kind().arc)) / 2.0
	var far := float(_kind().range)
	_query.exclude = [_turrets.all[of].body.solid.get_rid()] if of and _turrets.all.has(of) and _turrets.all[of].body else []
	var from := _fresh.origin + Vector3.UP * float(_rules().height)
	while _next < RAYS and rays < EACH:
		var way := _fresh.basis * Basis(Vector3.UP, lerpf(half, -half, float(_next) / (RAYS - 1))) * Vector3.FORWARD
		# along the land: a zombie on a hill or in a hollow is seen too
		var end := _land(from + way * far) + Vector3.UP * 1.1
		_query.from = from
		_query.to = end
		var hit := _world.get_world_3d().direct_space_state.intersect_ray(_query)
		reach[_next] = Vector2(hit.position.x - from.x, hit.position.z - from.z).length() if hit else far
		_next += 1
		rays += 1
	if _next >= RAYS:
		_draw_fan()


## The place on the land, at the height of the pose where no land is known.
func _land(at: Vector3) -> Vector3:
	var territory := _world.module(&"territory")
	var y: float = territory.ground(at.x, at.z) if territory else NAN
	return Vector3(at.x, _fresh.origin.y if is_nan(y) or absf(y - _fresh.origin.y) > 12.0 else y, at.z)


## Light where it sees, dark behind a wall; a thin line at the rim, and a cross when the place is bad.
func _draw_fan() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(float(_kind().arc)) / 2.0
	var far := float(_kind().range)
	var least := maxf(RINGS[0], float(_kind().get("least", 0.0)))
	var rings: Array[float] = [least]
	for r in RINGS:
		if r > least and r < far - 0.5:
			rings.append(r)
	rings.append(far)
	var points: Array[PackedVector3Array] = []
	for i in RAYS:
		var way := _fresh.basis * Basis(Vector3.UP, lerpf(half, -half, float(i) / (RAYS - 1))) * Vector3.FORWARD
		var line := PackedVector3Array()
		for r in rings:
			line.append(_land(_fresh.origin + way * r) + Vector3.UP * LIFT)
		points.append(line)
	for i in RAYS - 1:
		var free := minf(reach[i], reach[i + 1])
		for j in rings.size() - 1:
			var seen := free >= rings[j + 1] - 0.3
			var alpha := (0.20 if seen else 0.05) * (1.0 - 0.45 * float(j) / rings.size())
			WorksOutline._quad(tool, points[i][j], points[i + 1][j], points[i + 1][j + 1], points[i][j + 1], alpha)
		var rim := points[i].size() - 1
		var wide := 0.05 + far * 0.004
		_line(tool, points[i][rim], points[i + 1][rim], wide)
	for i: int in [0, RAYS - 1]:
		for j in rings.size() - 1:
			_line(tool, points[i][j], points[i][j + 1], 0.05)
	if _bad:
		var side := 0.62
		for s: float in [-1.0, 1.0]:
			var a := _fresh.origin + _fresh.basis * Vector3(-side, LIFT + 0.02, -side * s)
			var b := _fresh.origin + _fresh.basis * Vector3(side, LIFT + 0.02, side * s)
			_line(tool, a, b, 0.09)
	_fan.mesh = tool.commit()


static func _line(tool: SurfaceTool, a: Vector3, b: Vector3, wide: float) -> void:
	var by := (b - a).cross(Vector3.UP).normalized() * wide / 2.0
	WorksOutline._quad(tool, a - by, b - by, b + by, a + by, 0.95)


# ---------------------------------------------------------------- the rules

## &"" = it can stand at `pose`, else the text `turret.why.<reason>`. In the order in which a player can do something about it.
func check(feet: Vector3) -> StringName:
	if of:
		return &"" if _turrets.all.has(of) else &"far"
	var at := pose.origin
	var r := _rules()
	if is_nan(at.y) or Vector2(at.x - feet.x, at.z - feet.z).length() > float(r.put_r) - 0.3 or absf(at.y - feet.y) > WorksGround.FLOOR:
		return &"far"
	if _turrets.stocked(k) == 0:
		return &"stock"
	if not r.has("hole_r") and not _ground._ours(at):      # an older server
		return &"held"
	var reason := _count(at)
	if reason:
		return reason
	reason = _soil(at)
	if reason:
		return reason
	reason = _distances(at)
	if reason:
		return reason
	return &"ground" if _blocked(at) else &""


func _count(at: Vector3) -> StringName:
	var r := _rules()
	var sectors := _world.module(&"sectors")
	var here: String = sectors.sector_at(at) if sectors else ""
	var mine := 0
	var there := 0
	for t: Turret in _turrets.all.values():
		mine += int(t.me)
		there += int(here != "" and sectors.sector_at(t.place) == here)
	return &"limit" if mine >= int(r.world) else &"sector" if there >= int(r.sector) else &""


func _feet() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 3:
		out.append(pose * (Basis(Vector3.UP, i * TAU / 3.0) * Vector3(0, 0, -FOOT)))
	return out


## Slope, water, a roof, a road, a thing under the feet.
func _soil(at: Vector3) -> StringName:
	_ground._look_round(at)
	var high := -INF
	var low := INF
	var map := _world.module(&"map")
	for p in _feet():
		var here := WorksGround.land(_world, p)
		var y: float = here[0]
		if is_nan(y):
			return &"steep"
		if here[1]:
			return &"ground"
		p.y = y
		if _ground._water(p) > WorksGround.DEEP:
			return &"water"
		high = maxf(high, y)
		low = minf(low, y)
	if high - low > STEEP * FOOT * sqrt(3.0):
		return &"steep"
	var over := _world.ray(at + Vector3.UP * 0.5, at + Vector3.UP * WorksGround.ROOF, Site.LAYER_WORLD)
	if over or _ground._in_garage(at) or map and map.places and map.indoors(at + Vector3.UP):
		return &"roof"
	return &"road" if on_road(_world, at) else &""


## `at` is on a carriageway of the map of the territory.
static func on_road(world: World, at: Vector3) -> bool:
	var territory := world.module(&"territory")
	var meta: Dictionary = territory.meta if territory and territory.get("meta") else {}
	var p := Vector2(at.x, at.z)
	for road: Dictionary in meta.get("roads", []):
		if road.cls not in ROADS:
			continue
		var half := float(road.w) / 2.0 + ROAD
		var pts: Array = road.pts
		for i in range(0, pts.size() - 2, 2):
			var a := Vector2(pts[i], pts[i + 1]) / 10.0
			var b := Vector2(pts[i + 2], pts[i + 3]) / 10.0
			if absf(a.x - p.x) > 300.0 or absf(a.y - p.y) > 300.0:
				continue
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < half:
				return true
	return false


func _distances(at: Vector3) -> StringName:
	var r := _rules()
	var p := Vector2(at.x, at.z)
	for d in _ground._doors:
		if absf(d[2] - at.y) <= WorksGround.ROOF and Geometry2D.get_closest_point_to_segment(p, d[0], d[1]).distance_to(p) < DOOR:
			return &"door"
	var people := _world.module(&"people")
	if people and people.get("shops"):
		for s: Variant in people.shops.list:
			if p.distance_to(Vector2(s.at.origin.x, s.at.origin.z)) < float(r.safe_r):
				return &"safe"
	var sectors := _world.module(&"sectors")
	var home: Variant = sectors.row("home") if sectors else null
	# place by place: the server leaves out those at the strongpoint, and not the whole row
	for spawn in WorksGround.spawns():
		if spawn.distance_to(p) < float(r.safe_r) and (home == null or spawn.distance_to(home.at()) >= WorksGround.HOME_FREE):
			return &"safe"
	for t: Turret in _turrets.all.values():
		if Vector2(t.place.x, t.place.z).distance_to(p) < float(r.apart):
			return &"near"
	var zombies := _world.module(&"zombies")
	if zombies:
		for z: Zombie in zombies.all.values():
			if z.draw.distance_to(at) < float(r.zombie_r) and z.mode != ZombieKinds.Mode.DEAD:
				return &"zombie"
	var s: Variant = sectors.row(sectors.sector_at(at)) if sectors else null
	if r.has("hole_r"):
		var mouths: Array = s.breach.map(func(b: Array) -> Vector2: return Vector2(b[0], b[2])) if s else []
		var burrows: Object = zombies.get("burrows") if zombies else null
		if burrows:
			for b: Object in burrows.all.values():
				mouths.append(Vector2(b.at.x, b.at.z))
		return &"hole" if mouths.any(func(m: Vector2) -> bool: return m.distance_to(p) < float(r.hole_r)) else &""
	if s and s.breach.any(func(b: Array) -> bool: return Vector2(b[0], b[2]).distance_to(p) < WorksGround.BREACH):
		return &"soft"
	return &""


## Something solid in a cylinder of the free radius.
func _blocked(at: Vector3) -> bool:
	var plants := _world.module(&"plants")
	var free := float(_rules().free_r)
	if plants and plants.get("trees"):
		for t: Variant in plants.trees.near(at.x, at.z, 2.5):
			if Vector2(t.at.x - at.x, t.at.z - at.z).length() < t.r + free:
				return true
	var room := CylinderShape3D.new()
	room.radius = free
	room.height = HIGH - OVER
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (OVER + (HIGH - OVER) / 2.0))
	query.collision_mask = WorksGround.SOLID
	return not _world.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## A place without fire at players (#143): the turret can stand there and fires at zombies.
func note() -> String:
	if _rules().has("alone_r") and _turrets.held(pose.origin):
		return I18n.text("turret.held", {"m": int(_rules().alone_r)})
	return _turrets.warns.words(pose.origin)


## The event for the server.
func event() -> Dictionary:
	var yaw := snappedf(wrapf(pose.basis.get_euler().y, -PI, PI), 0.001)
	if of:
		return {"t": "turturn", "g": of, "yaw": yaw}
	var p := pose.origin
	return {"t": "turput", "k": k, "p": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)], "yaw": yaw}
