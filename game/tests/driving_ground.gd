extends Node3D
## A flat ground (or a height function) for the tests of the vehicles, with water and walls: what the chassis asks of the
## module `vehicles`.

var water: Callable = func(_x: float, _z: float) -> float: return -INF
var height: Callable = func(_x: float, _z: float) -> float: return 0.0
var is_wet := 0.0
var all: Array[Chassis] = []


func ground_ready(_at: Vector3) -> bool:
	return true


func land_ready(_at: Vector3) -> bool:
	return true


func wet() -> float:
	return is_wet


func water_depth(at: Vector3) -> float:
	return maxf(0.0, water.call(at.x, at.z) - at.y)


func ground_at(x: float, z: float, _from: float) -> float:
	return height.call(x, z)


## A ground of `surface` in quads of 2 m along the way of the test, or one large box where it is flat.
func lay(surface: String, area := Rect2()) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("surface", surface)
	var node := CollisionShape3D.new()
	if area.has_area():
		var faces := PackedVector3Array()
		for i in int(area.size.x / 2.0):
			for j in int(area.size.y / 2.0):
				var x := area.position.x + 2.0 * i
				var z := area.position.y + 2.0 * j
				var a := Vector3(x, height.call(x, z), z)
				var b := Vector3(x, height.call(x, z + 2.0), z + 2.0)
				var c := Vector3(x + 2.0, height.call(x + 2.0, z + 2.0), z + 2.0)
				var d := Vector3(x + 2.0, height.call(x + 2.0, z), z)
				faces.append_array([a, c, b, a, d, c])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		node.shape = shape
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(8000, 2, 8000)
		node.shape = box
		node.position.y = -1.0
	body.add_child(node)
	add_child(body)


func wall(box: AABB) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_child(Chassis._box(box))
	add_child(body)


func add(kind: VehicleKind, at: Vector3, yaw := 0.0) -> Chassis:
	var c := Chassis.new(kind, all.size(), self)
	add_child(c)
	c.set_mine(true)
	c.put(Transform3D(Basis(Vector3.UP, yaw), at))
	all.append(c)
	return c


func _physics_process(dt: float) -> void:
	for c in all:
		c.look(dt, Vector3.ZERO)
	for c in all:
		c.step(dt)


## The physics runs `times` faster than the clock, with the same steps.
static func fast(times: int) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = 60 * times
	Engine.max_physics_steps_per_frame = 8 * times


## `s` seconds of the physics; `each` after each step can end it with false.
func run(s: float, each := Callable()) -> float:
	var n := roundi(s * 60.0)
	for i in n:
		await get_tree().physics_frame
		if each.is_valid() and each.call(i / 60.0) == false:
			return i / 60.0
	return s


## A place with its own physics: the tests of the other files leave their houses in the tree.
static func room(tree: SceneTree) -> SubViewport:
	var out := SubViewport.new()
	out.own_world_3d = true
	out.size = Vector2i(16, 16)
	tree.root.add_child(out)
	return out


static func kmh(c: Chassis) -> float:
	return absf(c.linear_velocity.dot(c.forward())) * 3.6


static func car_kind() -> VehicleKind:
	return models().car


static var _models: VehicleModels

static func models() -> VehicleModels:
	if _models == null:
		_models = VehicleModels.new()
		_models.open_car(FileAccess.get_file_as_bytes(ProjectSettings.globalize_path("res://../build/flat/car.glb")))
	return _models


static func btr_kind() -> VehicleKind:
	return VehicleKind.btr(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../build/raw/btr_meta.json"))))
