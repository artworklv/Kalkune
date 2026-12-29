extends RefCounted
## Nobody fires through an object (the owner saw a survivor behind a shed): the page finds no line through a wall, a corner beside him with the
## right side for the lean, and the body leans there.

const Folk := preload("res://tests/test_folk.gd")
const FRAME := 1.0 / 60.0

var t: Object
var _base: Object
var _folk: Node
var _world: SubViewport
var _walls: Array[StaticBody3D] = []


func _start() -> void:
	if _base:
		return
	_base = Folk.new()
	_base.t = t
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	(t as SceneTree).root.add_child(_world)
	_base.room = _world
	await _base._start()
	_folk = _base._folk


func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at + Vector3(0, size.y / 2.0, 0)
	_base._world.add_child(body)
	_walls.append(body)


## A survivor at the place 0, a zombie 14 m before him (−z).
func _scene(more := {}) -> Survivor:
	await _start()
	for b in _walls:
		b.free()
	_walls.clear()
	_folk.clear()
	_base._zombies.all.clear()
	_base._world.player.position = Vector3(6, 0, 5)
	_base._net.sent.clear()
	_base._net.event.emit({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [
		{"id": 60000, "name": "Jānis", "look": 0, "w": 1, "p": [0, 0, 0], "yaw": 0.0, "hp": 160, "max": 160, "st": "stand", "quest": 7}.merged(more, true)]})
	var z := Zombie.new({"id": 5, "k": 0, "v": 0, "p": [0, 0, -14], "yaw": 0.0, "hp": 100, "max": 100, "own": 1, "how": 0})
	_base._zombies.all[5] = z
	return _folk.all[60000]


## The last word of the page about him after `s` seconds: [the zombies, the corner or null].
func _says(s: float) -> Array:
	_base._net.sent.clear()
	for i in int(s / FRAME):
		_folk._process(FRAME)
		await (t as SceneTree).physics_frame
	var said: Array = _base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "fsee" and e.s == "" and not e.l.is_empty())
	if said.is_empty():
		return []
	return [said[-1].l[0][1], said[-1].c[0] if said[-1].c else null]


func test_a_free_way_and_a_wall_between() -> bool:
	for side: int in [-1, 1]:
		await _round_the_shed(side)
	return true


## `side` = where the nearer corner of the shed is.
func _round_the_shed(side: int) -> void:
	var n: Survivor = await _scene()
	t.check(_base._net.sent.any(func(e: Dictionary) -> bool: return e.t == "fsee" and e.s == ""), "the server hears that this page looks")
	t.equal((await _says(1.2))[0], [5], "nothing is between them")
	# a shed 3 m wide before him: its corners are 1.5 m to each side
	_wall(Vector3(-0.6 * side, 0, -1.6), Vector3(3.0, 2.4, 1.5))
	var said := await _says(4.0)
	t.equal(said[0], [], "he has no line through the shed")
	t.check(said[1] != null, "he gets a corner")
	if said[1] == null:
		return
	var at := Vector3(said[1][1], said[1][2], said[1][3])
	t.check(at.length() < 3.0 and at.x * side > 0.2 and said[1][4] == side, "the nearer corner is on side %d, he leans to it: %s" % [side, said[1]])
	var z: Zombie = _base._zombies.all[5]
	t.check(not FolkLines.line(_base._world, at, z, 0, []) and FolkLines.line(_base._world, at, z, side, []), "beside the corner he is hidden, out of it he sees it")
	# the server sends him there, and out of the corner
	n.goal = at
	n.position = at
	_base._net.event.emit({"t": "fpose", "l": [[60000, 6, int(side > 0)]]})
	said = await _says(1.5)
	t.equal(said[0], [5], "the page speaks of the gun that he will have")
	t.check(n._st.peek == 0.0 and n.actor.muzzle_way().y < -0.3, "beside the corner the barrel is down")
	_base._net.event.emit({"t": "fpose", "l": [[60000, 7, int(side > 0)]]})
	await _says(1.5)
	var out := n.actor.muzzle_world()
	t.check(n._st.peek == side and absf((out.x - at.x) * side - Survivor.LEAN) < 0.12, "he leans to side %d: %s, his feet were at %s" % [side, out, at])
	t.check(FolkLines.is_free(_base._world, out, z.draw + Survivor.chest(z)), "nothing is before the muzzle: %s" % out)


func test_a_wall_without_a_corner_and_a_low_one() -> bool:
	await _scene()
	_wall(Vector3(0, 0, -1.6), Vector3(40.0, 3.0, 0.4))
	var said := await _says(4.0)
	t.equal(said, [[], null], "a long wall: he holds his fire")
	# who kneels behind a low wall stands up for the shot
	var n: Survivor = await _low()
	t.check(not n._st.crouched, "he does not kneel before a low wall")
	return true


func _low() -> Survivor:
	await _scene()
	_folk.clear()
	_base._net.event.emit({"t": "folk", "list": [{"id": 60001, "name": "Marta", "look": 6, "w": 1, "p": [0, 0, 0], "yaw": 0.0, "hp": 160, "max": 160, "st": "shoot", "quest": 7}]})
	await _says(1.0)
	t.check(_folk.all[60001]._st.crouched, "on free ground she kneels")
	_wall(Vector3(0, 0, -1.6), Vector3(4.0, 1.15, 0.3))
	await _says(1.0)
	return _folk.all[60001]


## A round that meets a wall ends there.
func test_a_late_round_stops_at_the_wall() -> bool:
	await _scene()
	await _says(0.5)
	_wall(Vector3(0, 0, -5.0), Vector3(6.0, 3.0, 0.4))
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	_folk._tracers.clear()
	_base._net.event.emit({"t": "fshot", "f": 60000.0, "z": 5.0, "hit": 1.0})
	t.check(_folk._tracers.size() == 1 and _folk._tracers[0][1].z > -5.0, "its light does not go through: %s" % [_folk._tracers])
	return true
