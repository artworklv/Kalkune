extends SceneTree
## The probe of Kalkūnes iela with its potholes (issue 104): a simple driver holds a speed and a line beside the middle,
## 9 lines in 2 directions, on the collision of the real tiles. It is no test of the suite: the tiles are not in git.
##   tools/tiles.mjs tile/13_7 tile/13_8 tile/14_7
##   godot --headless --path game --script res://tests/pothole_road.gd -- [km/h …] [btr] [flat] [each]

const Ground := preload("res://tests/driving_ground.gd")
const TILES: Array[String] = ["13_7", "13_8", "14_7"]
## The middle of the road, x and z (`roads` of town_meta.json).
const MIDDLE: Array[Vector2] = [Vector2(-523.1, -396.3), Vector2(-589.5, -359.8), Vector2(-658.4, -326.2), Vector2(-730.6, -296.4), Vector2(-804.5, -266.3), Vector2(-876.8, -236.2), Vector2(-922.5, -220.1)]
const EAST := -560.0
const WEST := -877.0
const OFF := 4.5                       ## m from the middle: it left the road
const NEAR := 24.0                     ## m: the collision beside the road that counts
const SETTLE := 1.0                    ## s on its springs at the start before the numbers count

class Run:
	var car: Chassis
	var room: SubViewport
	var way: Curve2D
	var line: float
	var time := 0.0
	var off := false
	var over := false
	var farthest := 0.0
	var jump := 0.0                    ## rad/s in one step
	var jump_x := 0.0
	var turned := 0.0
	var fell := 0.0
	var shake := 0.0                   ## m/s² upright, the largest
	var shakes := 0.0
	var steps := 0

var _shapes: Array[ConcavePolygonShape3D] = []
var _classes: Array[String] = []
var _way := Curve2D.new()


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	Ground.fast(4)
	for p in MIDDLE:
		_way.add_point(p)
	for title in TILES:
		_open(title)
	var speeds: Array = Array(args).filter(func(a: String) -> bool: return a.is_valid_float())
	for kmh: String in speeds if speeds else ["80", "100"]:
		await _drive(kmh.to_float(), Ground.btr_kind() if "btr" in args else Ground.car_kind(), 1 if "flat" in args else 0, "each" in args)
	quit()


func _open(title: String) -> void:
	var pack := Pack.open(FileAccess.get_file_as_bytes("res://../build/tile/tile/" + title))
	for c: Dictionary in pack.doc.solids:
		if c.shore or _way.get_closest_point(Vector2(c.x, c.z)).distance_to(Vector2(c.x, c.z)) > NEAR + 24.0:
			continue
		var faces := pack.vec3(c.faces)
		var near := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			var at := Vector2(middle.x, middle.z)
			if _way.get_closest_point(at).distance_to(at) < NEAR:
				near.append_array(faces.slice(i, i + 3))
		if near.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(near)
		_shapes.append(shape)
		_classes.append(TownTile._classes()[int(c.surface)])


func _start(kind: VehicleKind, flat: int, line: float, west: bool, speed: float) -> Run:
	var run := Run.new()
	run.room = Ground.room(self)
	run.line = line
	run.way = _way
	if not west:
		run.way = Curve2D.new()
		for i in range(MIDDLE.size() - 1, -1, -1):
			run.way.add_point(MIDDLE[i])
	var ground := Ground.new()
	run.room.add_child(ground)
	for i in _shapes.size():
		var body := StaticBody3D.new()
		body.collision_layer = Site.LAYER_WORLD
		body.set_meta("surface", _classes[i])
		var node := CollisionShape3D.new()
		node.shape = _shapes[i]
		body.add_child(node)
		ground.add_child(body)
	for i in 3:
		await physics_frame
	var s := 12.0
	var from := _place(run, s)
	var to := _place(run, s + 1.0)
	var space := ground.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(from.x, 200, from.y), Vector3(from.x, -200, from.y)))
	var ahead := Vector3(to.x - from.x, 0, to.y - from.y).normalized()
	run.car = ground.add(kind, Vector3.ZERO)
	run.car.flat = flat
	run.car.driven = true
	run.car.put(Transform3D(Basis.looking_at(ahead), hit.position + Vector3(0, 0.05, 0)), ahead * speed)
	return run


## The point of the line at the way `s`, to the right of the middle by `line`.
func _place(run: Run, s: float) -> Vector2:
	var a := run.way.sample_baked(maxf(0.0, s - 4.0), true)
	var b := run.way.sample_baked(s + 4.0, true)
	var ahead := (b - a).normalized()
	return run.way.sample_baked(s, true) + Vector2(-ahead.y, ahead.x) * run.line


func _drive(kmh: float, kind: VehicleKind, flat: int, each: bool) -> void:
	var speed := kmh / 3.6
	var runs: Array[Run] = []
	for west: bool in [true, false]:
		for i in 9:
			runs.append(await _start(kind, flat, -2.0 + 0.5 * i, west, speed))
	while runs.any(func(r: Run) -> bool: return not r.over):
		await physics_frame
		for run in runs:
			if not run.over:
				_step(run, speed)
	var off := 0
	var jump := 0.0
	var shake := 0.0
	var shakes := 0.0
	var farthest := 0.0
	for i in runs.size():
		var r := runs[i]
		off += int(r.off)
		jump = maxf(jump, r.jump)
		shake = maxf(shake, r.shake)
		shakes += r.shakes / maxi(1, r.steps) / runs.size()
		farthest = maxf(farthest, r.farthest)
		if each:
			print("  %s %+.1f m: %s, %.2f m from its line, jump %.3f rad/s at x %.0f, hit %.1f, mean %.2f m/s2" % ["west" if i < 9 else "east", r.line, "OFF THE ROAD" if r.off else "on the road", r.farthest, r.jump, r.jump_x, r.shake, r.shakes / maxi(1, r.steps)])
		r.room.queue_free()
	print("%s%s %d km/h: %d of %d off the road, %.2f m from the line, largest jump of the turn rate %.3f rad/s, largest vertical hit %.1f m/s2, mean %.2f m/s2" % ["btr" if kind.id else "car", " flat" if flat else "", roundi(kmh), off, runs.size(), farthest, jump, shake, shakes])


func _step(run: Run, speed: float) -> void:
	var c := run.car
	var at := Vector2(c.global_position.x, c.global_position.z)
	var s := run.way.get_closest_offset(at)
	run.time += 1.0 / 60.0
	# it steers to a point of its line 0.6 s ahead
	var goal := _place(run, s + 0.6 * speed) - at
	var ahead := Vector2(c.forward().x, c.forward().z)
	var want := atan2(2.0 * c.kind.engine.wheelbase * sin(-ahead.angle_to(goal)), goal.length())
	var v := maxf(1.0, c.linear_velocity.length())
	var most := minf(c.kind.engine.lock, atan(c.kind.engine.wheelbase * c.kind.engine.turn_grip * c.kind.slip * 9.81 / (v * v)))
	c.steer_key = clampf(want / most, -1.0, 1.0)
	c.throttle = 1.0 if v < speed else 0.0
	var beside := at.distance_to(run.way.get_closest_point(at))
	var x := at.x
	if run.time > SETTLE and x < EAST and x > WEST:
		var turn := c.angular_velocity.y
		var jump := absf(turn - run.turned)
		var shake := absf(c.linear_velocity.y - run.fell) * 60.0
		if jump > run.jump:
			run.jump = jump
			run.jump_x = x
		run.shake = maxf(run.shake, shake)
		run.shakes += shake
		run.steps += 1
		run.farthest = maxf(run.farthest, at.distance_to(_place(run, s)))
	run.turned = c.angular_velocity.y
	run.fell = c.linear_velocity.y
	if beside > OFF or run.time > 1000.0 / speed:
		run.off = true
		run.over = true
	elif x < WEST if run.way == _way else x > EAST:
		run.over = true
