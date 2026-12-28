extends Node3D
## The balconies that broke off (web/src/destruction/balconies.js finds them and makes their parts): a balcony waits until the one
## above it lands on it, tips about the wall, falls as one body and breaks into its pieces at the first hard impact.

const TIP := 7.0                  ## rad/s²: the turn about the hinge
const IMPACT := 3.5               ## m/s: a change of the speed in one step that breaks it
const PIECE_LIFE := 9.0           ## s: a piece leaves the physics at rest or after this time
const MAX_BODIES := 160
const WALL_GAP := 0.1
const LAYER_DEBRIS := 32
const LAYER_VEHICLES := Chassis.LAYER_SHELL
const LAYER_WORLD := Site.LAYER_WORLD

class Fall:
	var data: Dictionary
	var pack: Pack
	var body: RigidBody3D
	var rest: Transform3D
	var time: float
	var angle := 0.0
	var turning := 0.0
	var flown := 0.0
	var before := Vector3.ZERO
	var flying := false

class Piece:
	var body: RigidBody3D
	var house: int
	var age := 0.0

var _home: Node3D
var _falls: Array[Fall] = []
var _pieces: Array[Piece] = []


func setup(home: Node3D) -> void:
	_home = home


## The bodies that still move.
func moving() -> int:
	return _falls.size() + _pieces.filter(func(p: Piece) -> bool: return p.age < INF).size()


func break_off(pack: Pack, data: Dictionary) -> void:
	var h: Object = _home.houses[int(data.house)]
	var hinge := Transform3D(h.turn, h.at) * Transform3D(Basis(Vector3.UP, PI if data.front else 0.0), Vector3(data.at[0], data.at[1], data.at[2]))
	if data.still:
		for p: Dictionary in data.pieces:
			var q: Array = p.rest.q
			var node := Node3D.new()
			node.transform = Transform3D(h.turn, h.at) * Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), Vector3(p.rest.at[0], p.rest.at[1], p.rest.at[2]))
			_dress(node, pack, p.meshes, data)
			_keep(node, int(data.house), INF)
		return
	var f := Fall.new()
	f.data = data
	f.pack = pack
	f.rest = hinge
	f.time = -float(data.delay)
	f.body = RigidBody3D.new()
	f.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	f.body.freeze = true
	f.body.continuous_cd = true
	f.body.can_sleep = false
	# until the one above lands on it, it carries a player as before
	f.body.collision_layer = LAYER_WORLD | LAYER_DEBRIS
	f.body.collision_mask = LAYER_WORLD
	f.body.set_meta("surface", "plaster")
	var mass := 0.0
	var middle := Vector3.ZERO
	for b: Array in data.bodies:
		# clear of the facade: else the falling body rubs along the wall
		var box: Array = b[0].duplicate()
		box[4] = maxf(box[4], WALL_GAP)
		var m := _add_box(f.body, box, Vector3.ZERO) * float(b[1])
		mass += m
		middle += Vector3(b[0][0] + b[0][1], b[0][2] + b[0][3], b[0][4] + b[0][5]) / 2.0 * m
	f.body.mass = mass
	f.body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	f.body.center_of_mass = middle / mass
	f.body.physics_material_override = _stone(0.7, 0.05)
	f.body.transform = hinge
	_dress(f.body, pack, data.meshes, data)
	add_child(f.body)
	_falls.append(f)


## The balconies of a house hang again: what fell goes.
func clear(house: int) -> void:
	for f in _falls:
		if int(f.data.house) == house:
			f.body.queue_free()
	_falls = _falls.filter(func(f: Fall) -> bool: return int(f.data.house) != house)
	for p in _pieces:
		if p.house == house:
			p.body.queue_free()
	_pieces = _pieces.filter(func(p: Piece) -> bool: return p.house != house)


func _physics_process(delta: float) -> void:
	for f in _falls.duplicate():
		_step(f, delta)
	for p in _pieces:
		if p.age == INF:
			continue
		p.age += delta
		if p.body.sleeping or p.age > PIECE_LIFE or p.body.position.y < -60.0:
			_freeze(p)


func _step(f: Fall, delta: float) -> void:
	f.time += delta
	if f.time < 0.0:
		return
	if not f.flying:
		if f.body.collision_layer & LAYER_WORLD:
			f.body.collision_layer = LAYER_DEBRIS
			f.body.collision_mask = LAYER_WORLD | LAYER_DEBRIS | LAYER_VEHICLES
		# the broken support turns about the hinge first: the free edge drops
		f.turning += TIP * delta
		f.angle += f.turning * delta
		f.body.transform = f.rest * Transform3D(Basis(Vector3.RIGHT, f.angle), Vector3.ZERO)
		if f.angle < float(f.data.tip):
			return
		var spin := f.body.basis.x * f.turning
		var middle := f.body.basis * Vector3(0, 0.2, float(f.data.depth) / 2.0)
		f.body.freeze = false
		f.body.linear_velocity = spin.cross(middle)
		var s: Array = f.data.spin
		f.body.angular_velocity = Vector3(spin.x * 0.6 + (s[0] - 0.5) * 0.8, (s[1] - 0.5) * 0.8, spin.z * 0.6 + (s[2] - 0.5) * 0.8)
		f.before = f.body.linear_velocity
		f.flying = true
		return
	f.flown += delta
	var v := f.body.linear_velocity
	var jolt := (v - f.before + Vector3(0, 9.81 * delta, 0)).length()
	f.before = v
	if (jolt > IMPACT and f.flown > 0.08) or f.flown > 6.0 or f.body.position.y < -60.0:
		_shatter(f)
		_falls.erase(f)


# the pieces fly on from the pose and the speed of the balcony
func _shatter(f: Fall) -> void:
	var middle := f.body.to_global(f.body.center_of_mass)
	for p: Dictionary in f.data.pieces:
		var c := Vector3(p.c[0], p.c[1], p.c[2])
		var body := RigidBody3D.new()
		body.collision_layer = LAYER_DEBRIS
		body.collision_mask = LAYER_WORLD | LAYER_DEBRIS | LAYER_VEHICLES
		body.continuous_cd = true
		body.linear_damp = 0.05
		body.angular_damp = 0.4
		body.physics_material_override = _stone(0.8, 0.08)
		var volume := 0.0
		if p.hull != null:
			var points := PackedVector3Array()
			var box := AABB(Vector3(p.hull[0][0], p.hull[0][1], p.hull[0][2]), Vector3.ZERO)
			for q: Array in p.hull:
				points.append(Vector3(q[0], q[1], q[2]))
				box = box.expand(points[-1])
			volume = box.size.x * box.size.y * box.size.z
			var shape := ConvexPolygonShape3D.new()
			shape.points = points
			var node := CollisionShape3D.new()
			node.shape = shape
			body.add_child(node)
		elif p.boxes != null:
			for b: Array in p.boxes:
				volume += _add_box(body, b, Vector3.ZERO)
		body.mass = maxf(0.5, volume * float(p.density))
		body.transform = f.body.transform * Transform3D(Basis.IDENTITY, c)
		_dress(body, f.pack, p.meshes, f.data)
		var off := body.position - middle
		body.linear_velocity = f.before * 0.55 + f.body.angular_velocity.cross(off) + Vector3((randf() - 0.5) * 2.4, 0.5 + randf() * 1.8, (randf() - 0.5) * 2.4)
		body.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 5.0
		_keep(body, int(f.data.house), 0.0)
	f.body.queue_free()
	# too many bodies: the oldest pieces stop where they are
	var live := _pieces.filter(func(p: Piece) -> bool: return p.age < INF)
	for i in live.size() - MAX_BODIES:
		_freeze(live[i])
	for i in 20:
		_home.debris.throw(&"concrete", middle + Vector3((randf() - 0.5) * 2, 0.3, randf() - 0.5), Vector3((randf() - 0.5) * 4, 2 + randf() * 3, (randf() - 0.5) * 4), 0.04 + pow(randf(), 2) * 0.16, int(f.data.house))
	_home.quake(middle, 1.2)
	var fx: Node = _home.world.module(&"fx")
	if fx:
		fx.blast(middle, &"collapse", "plaster")
	var audio: Node = _home.world.module(&"audio")
	if audio:
		audio.play("collapse", middle, 0.45)


func _keep(node: Node3D, house: int, age: float) -> void:
	add_child(node)
	var p := Piece.new()
	p.house = house
	p.age = age
	if node is RigidBody3D:
		p.body = node
	else:
		# a piece that lies since before the player came: no physics
		p.body = RigidBody3D.new()
		p.body.freeze = true
		p.body.collision_layer = 0
		p.body.collision_mask = 0
		add_child(p.body)
		node.reparent(p.body)
	_pieces.append(p)


func _freeze(p: Piece) -> void:
	p.age = INF
	p.body.freeze = true
	p.body.collision_layer = 0
	p.body.collision_mask = 0


func _dress(node: Node3D, pack: Pack, meshes: Array, data: Dictionary) -> void:
	for m: Dictionary in meshes:
		var part := MeshInstance3D.new()
		part.mesh = _home.mesh_of(pack, m)
		part.material_override = _home.fallen_material(int(data.house), m.material, data.holes)
		node.add_child(part)


# a box [x0, x1, y0, y1, z0, z1] as a shape of `body`; returns its volume
static func _add_box(body: Node3D, b: Array, c: Vector3) -> float:
	var shape := BoxShape3D.new()
	shape.size = Vector3(b[1] - b[0], b[3] - b[2], b[5] - b[4]).max(Vector3.ONE * 0.02)
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = Vector3(b[0] + b[1], b[2] + b[3], b[4] + b[5]) / 2.0 - c
	body.add_child(node)
	return (b[1] - b[0]) * (b[3] - b[2]) * (b[5] - b[4])


static func _stone(friction: float, bounce: float) -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = friction
	m.bounce = bounce
	return m
