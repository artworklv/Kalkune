extends RefCounted
## The signs before an assault: their moments by the clock of the server, the silence, a page that comes late, the end.

const FRAME := 1.0 / 30.0

class Lamps:
	extends Node
	var dips: Array = []

	func dip(at: Vector3, radius: float, level: float, seconds: float) -> void:
		dips.append([at, radius, level, seconds])

class Quakes:
	extends Node
	var list: Array[float] = []

	func quake(_at: Vector3, power: float) -> void:
		list.append(power)

class Place:
	extends Node
	var hushed: Array[float] = []

	func hush(seconds: float) -> void:
		hushed.append(seconds)

class Sounds:
	extends Node
	var ambience := Place.new()
	var played: Array[String] = []

	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		played.append(title)

var t: Object
var _world: World
var _signs: AssaultSigns
var _burrows: ZombieBurrows
var _lamps := Lamps.new()
var _quakes := Quakes.new()
var _sounds := Sounds.new()
var _now := 1000.0


func _start() -> void:
	if _world:
		_signs.clear()
		_lamps.dips.clear()
		_quakes.list.clear()
		_sounds.played.clear()
		_sounds.ambience.hushed.clear()
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.player = player
	_world.add_child(player)
	player.set_physics_process(false)
	camera.make_current()
	for row: Array in [[&"lamps", _lamps], [&"destruction", _quakes], [&"audio", _sounds]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_sounds.add_child(_sounds.ambience)
	var ground := StaticBody3D.new()
	ground.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200, 1, 200)
	ground.add_child(shape)
	_world.add_child(ground)
	ground.position = Vector3(5000, -0.5, 0)      # away from the worlds of the other tests
	player.position = Vector3(5000, 0, 0)
	var effects := ZombieEffects.new(_world)
	_burrows = ZombieBurrows.new(_world, effects)
	_world.add_child(_burrows)
	_signs = AssaultSigns.new(_world, effects, _burrows)
	_world.add_child(_signs)
	await tree.physics_frame
	await tree.physics_frame


func _warn(left: float) -> void:
	_signs.take({"t": "siege", "sec": "home", "st": "prep", "next": left - 8.0, "from": [[5020.0, 0.0, 0.0]], "first": _now + left, "spots": [[5020.0, 0.0, 0.0, 0.0], [5023.0, 0.0, 0.0, 0.0], [5020.0, 0.0, 3.0, 0.0]]}, _now)


func _run(seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		_now += FRAME
		_signs.step(FRAME, _now)
		_burrows.step(FRAME, _now)


func test_the_whole_warning() -> bool:
	await _start()
	_warn(90.0)
	_run(1.0)
	t.check(_signs.stats().crows and "amb_crows" in _sounds.played, "the flock rises")
	_run(20.0)
	t.check(not _signs.stats().crows and _lamps.dips.is_empty(), "it is gone, the lamps are steady")
	_run(27.0)
	t.check("dog_far" in _sounds.played and _lamps.dips.size() >= 1, "dogs, and a dip of the lamps: %d" % _lamps.dips.size())
	t.equal([_signs.cracks, _quakes.list.size()], [0.0, 0], "42 s before the hand the cracks begin, no tremor yet") if _signs.stats().left > 45.0 else t.check(_signs.cracks < 0.1, "short cracks")
	_run(29.0)
	t.check(_signs.cracks > 0.6 and _burrows._near.visible_instance_count == 3, "three long cracks on the ground")
	t.check(_quakes.list.size() == 3 and _quakes.list[0] == 0.3, "a tremor each 6 s: %d" % _quakes.list.size())
	t.equal(_sounds.ambience.hushed, [], "the place still sounds")
	_run(3.0)
	t.equal(_sounds.ambience.hushed.size(), 1, "12 s before the hand: silence")
	var dips := _lamps.dips.size()
	t.check(dips >= 4 and dips <= 6 and _lamps.dips.all(func(d: Array) -> bool: return d[2] == 0.15 and d[3] <= 0.5), "%d dips" % dips)
	_run(12.0)
	t.equal(_sounds.ambience.hushed.back(), 0.0, "the hand: the sounds come back")
	_signs.take({"sec": "home", "st": "won"}, _now)
	_run(61.0)
	t.equal([_signs.stats(), _burrows.visible], [{"left": INF, "at": Vector3(5020, 0, 0), "cracks": 0.0, "crows": false, "hushed": false, "hum": false}, false], "a minute after the end nothing is left")
	return true


func test_a_page_that_comes_late() -> bool:
	await _start()
	_warn(20.0)
	_run(0.5)
	t.check(_signs.cracks > 0.5 and not _signs.stats().crows and not "amb_crows" in _sounds.played, "long cracks, no crows")
	# all pages have the same dips, from the time of the hand
	for n in 6:
		t.equal(AssaultSigns.dip(1234, n), AssaultSigns.dip(1234, n), "dip %d" % n)
		if n > 0:
			var gap := AssaultSigns.dip(1234, n - 1).x - AssaultSigns.dip(1234, n).x
			t.check(gap >= 8.0 and gap <= 15.0, "%.1f s between two dips" % gap)
	_signs.clear()
	t.equal(_burrows._crack_long, 0.0, "a lost link: no crack stays")
	_world.free()
	return true
