extends RefCounted
## The chainsaw (#261) in the own hands: the cord, the throttle, what the bar meets, what the server hears and says, and the picture of it.

const Zombies := preload("res://tests/test_zombies.gd")
const FEET := Vector3(24, -0.96, -9)
const W := 16

class Fences:
	extends Node
	func thing_of(hit: Dictionary) -> int:
		return int(hit.collider.get_meta("number", -1))
	func thing_strength(id: int) -> float:
		return 120.0 if id == 77 else 0.0

class Falls:
	extends RefCounted
	var lies := {}
	func lying(_from: Vector3, _way: Vector3, _far: float) -> Dictionary:
		return lies
	func saw_part(_t: Object, _from: Vector3, since: float) -> float:
		return minf(1.0, since)

class Trees:
	extends RefCounted
	var trunk: Array = []
	func through(_from: Vector3, _to: Vector3) -> Array:
		return trunk

class Plants:
	extends Node
	var trees := Trees.new()
	var falls := Falls.new()

class Plant:
	extends RefCounted
	var id := 4242
	var r := 0.14
	var h := 9.0

class Crowd:
	extends Node
	var found := {}
	func hit(_from: Vector3, _to: Vector3, _skip := -1) -> Dictionary:
		return found
	func reloading(_empty: bool, _time: float) -> void:
		pass

var t: Object
var _base := Zombies.new()
var _guns: Combat
var _saw: Chainsaw
var _put: Array[Node] = []


func _start() -> void:
	_base.t = t
	await _base._start()
	_base._reset(FEET)
	var world := _base._world
	if _guns == null:
		_guns = Combat.new()
		_guns.always_active = true
		world.modules.erase(&"net")
		world.modules.erase(&"hud")
		world.modules[&"weapons"] = _guns
		world.add_child(_guns)
		await _guns.setup(world)
		world.modules[&"net"] = _base._net
		_base._net.event.connect(_guns._from_net)
		_guns.set_process(false)
		_saw = _guns.saw
		_saw.set_process(false)
	_guns.local = null
	_guns._welcomed = true
	_base._net.my_id = 1
	world.player.camera = world.player.get_node("Camera")
	world.player.camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -0.22), FEET + Vector3(0, 1.62, 0))
	_guns.view = world.player.camera.global_transform
	_guns._on_event({"t": "purse", "money": 100, "own": Arsenal.free_guns() | 1 << W, "gren": [1, 1, 1], "flares": 1})
	_guns.alive = true
	_guns.ammo.fill(1)
	_guns.ammo[W] = 100
	_guns._reload = {}
	_guns.current = W
	_guns._show_hands()
	_saw.cancel()
	_base._net.sent.clear()


func _wait(s: float) -> void:
	for i in roundi(s * 100.0):
		_saw._process(0.01)


func _told(act := -1) -> Array:
	return _base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "saw" and (act < 0 or int(e.act) == act))


func _say(ev: Dictionary) -> void:
	_base._net.event.emit(ev)


func _run() -> void:
	_saw.press(true)
	_say({"t": "sawst", "st": 1.0, "fuel": 100.0, "ok": true, "s": 0.9})
	_wait(1.0)
	t.check(_saw.runs(), "the engine runs")
	_base._net.sent.clear()


## The last report, after the bar was `s` seconds in what is before it.
func _cut(s := 0.35) -> Dictionary:
	_saw.press(true)
	_wait(s)
	var out: Dictionary = _told(3)[-1] if _told(3) else {}
	_saw.press(false)
	_wait(0.3)
	_base._net.sent.clear()
	return out


func _board(surface: String, metas := {}, layer := Site.LAYER_WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.set_meta("surface", surface)
	for key: String in metas:
		body.set_meta(key, metas[key])
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 3, 0.05)
	body.add_child(shape)
	body.position = FEET + Vector3(0, 1.4, -1.0)
	_base._world.add_child(body)
	_put.append(body)
	return body


func _settle() -> void:
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame


func _clean() -> void:
	for n in _put:
		n.free()
	_put.clear()
	for title: StringName in [&"plants", &"territory", &"players"]:
		_base._world.modules.erase(title)
	_base._reset(FEET)


func test_the_cord_and_the_throttle() -> bool:
	await _start()
	_saw.press(true)
	t.equal([_saw.st, _told().size(), int(_told()[0].act)], [Chainsaw.PULL, 1, 1], "the button pulls the cord")
	_say({"t": "sawst", "st": 1.0, "fuel": 100.0, "ok": false, "s": 0.9})
	_wait(0.8)
	t.equal(_saw.st, Chainsaw.PULL, "the pull has its time")
	_wait(0.2)
	t.equal([_saw.st, _saw._held], [Chainsaw.OFF, false], "it did not start: a new press is necessary")
	_saw.press(false)
	_run()
	_wait(0.05)
	t.equal(_saw.st, Chainsaw.REVS, "who holds on has full revs")
	_wait(1.0)
	t.check(absi(_told(3).size() - 10) <= 1, "ten reports a second: %d" % _told(3).size())
	var n: Array = _told().map(func(e: Dictionary) -> int: return e.n)
	t.check(range(1, n.size()).all(func(i: int) -> bool: return n[i] > n[i - 1]), "each has a higher number")
	_saw.press(false)
	t.equal([_saw.st, int(_told()[-1].act)], [Chainsaw.IDLE, 2], "the brake")
	_saw.aim(true)
	t.equal([_saw.st, int(_told()[-1].act)], [Chainsaw.OFF, 0], "the other button stops the engine")
	_run()
	_guns.select(_guns.kit.k[0])
	t.equal([_saw.st, int(_told()[-1].act)], [Chainsaw.OFF, 0], "so does another gun")
	return true


## Each kind of thing that can be before the bar: the message is right, and nothing goes on in the wrong way.
func test_each_thing_before_the_bar() -> bool:
	await _start()
	_clean()
	_run()
	var keys := func(e: Dictionary) -> Array: return e.keys().filter(func(k: String) -> bool: return not k in ["t", "n", "act", "o", "d", "a"])
	# air
	t.equal(keys.call(_cut()), [], "air: only full revs")
	# a body
	var z := _base._add(0, FEET + Vector3(0, 0, -1.0), {"yaw": PI})
	_base._zombies._body(z)
	z.body.loop("Idle1")
	_base._zombies.horde.move(z.body, 0.1, FEET + Vector3(0, 0, -1.0), PI)
	var e := _cut()
	t.check(e.z[0] == z.id and int(e.z[1]) in range(6) and e.has("tip"), "a body: %s" % [e])
	t.check(z.body.wound_count() >= 3, "and the groove grows: %d wounds" % z.body.wound_count())
	_clean()
	# a tree that stands, and one that lies
	var plants := Plants.new()
	_put.append(plants)
	_base._world.modules[&"plants"] = plants
	var tree := Plant.new()
	plants.trees.trunk = [{"t": tree, "s": 0.8, "y": 0.9, "r": 0.13}]
	t.equal(_cut().tr, [4242, 28, 9, 90], "a tree: its number, 28 cm, 9 dm up, 9 m high")
	plants.trees.trunk = []
	plants.falls.lies = {"t": tree, "s": 0.9}
	t.equal(_cut().tr[0], 4242, "a tree that lies")
	_clean()
	# a fence, a stronger thing, a wall, metal
	var fences := Fences.new()
	_base._world.modules[&"territory"] = fences
	_put.append(fences)
	var board := _board("wood", {"number": 77}, TownTile.LAYER_THINGS)
	await _settle()
	t.equal(_cut().th, [77, 120.0], "a fence")
	board.set_meta("number", 5)
	t.equal(keys.call(_cut()), [], "wood without a number: nothing to cut")
	board.set_meta("surface", "brick")
	t.equal(keys.call(_cut(0.6)), [], "a wall is no reason for a stuck chain")
	board.set_meta("surface", "metal")
	t.equal(_cut(0.6).get("hard"), true, "metal is")
	_clean()
	# a door of the site and one of the territory
	board = _board("wood", {"door": 3}, Site.LAYER_DOORS)
	await _settle()
	t.equal(_cut().door, [0, 3], "a door of the site")
	_clean()
	var leaf := TownHouses.Door.new()
	leaf.key = 5121
	leaf.style = "plain"
	board = _board("wood", {"town_door": leaf}, Site.LAYER_DOORS)
	await _settle()
	t.equal(_cut().door, [1, 5121], "a door of the territory")
	_clean()
	# a car
	board = _board("wood", {}, Chassis.LAYER)
	await _settle()
	t.equal(_cut(0.6).get("hard"), true, "a car is metal, whatever it says")
	_clean()
	# a friend
	var crowd := Crowd.new()
	_put.append(crowd)
	_base._world.modules[&"players"] = crowd
	crowd.found = {"id": 9, "position": FEET + Vector3(0, 1.3, -1), "dist": 1.0, "part": "chest"}
	t.equal(_cut().p, 9, "a player")
	_clean()
	return true


func test_the_answer_of_the_server_divides_him_where_the_bar_was() -> bool:
	await _start()
	_run()
	var z := _base._add(0, FEET + Vector3(0, 0, -1.0), {"yaw": PI})
	_base._zombies._body(z)
	z.body.loop("Idle1")
	_base._zombies.horde.move(z.body, 0.1, FEET + Vector3(0, 0, -1.0), PI)
	_saw.press(true)
	_saw._now = 100.0
	_guns._aim_held = true
	_wait(0.45)
	t.check(_saw.flat > 0.99, "the bar lies")
	var last: Dictionary = _told(3)[-1]
	t.check(absf(last.a) < 0.01, "and the line says so")
	var body := z.body
	_say({"t": "zdie", "z": float(z.id), "by": 1, "w": 16, "part": 0, "p": [0, 0, 0], "gib": false, "b": {"o": last.o, "d": last.d, "a": last.a}})
	t.check(body.cut != null, "he parts")
	t.check(_saw._free > 0.0 and _saw.meets.is_empty(), "the bar is free")
	_guns._aim_held = false
	_saw.press(false)
	_clean()
	return true


func test_a_stuck_chain_and_an_empty_tank() -> bool:
	await _start()
	_run()
	_saw.press(true)
	_wait(0.1)
	_say({"t": "sawst", "st": 5.0, "fuel": 60.0})
	t.equal(_saw.st, Chainsaw.STUCK, "it is stuck")
	_base._net.sent.clear()
	_wait(0.5)
	t.equal(_told(3).size(), 0, "no more reports of full revs")
	_saw.press(false)
	_guns.start_reload(W)
	_guns.start_reload(W)
	t.equal([_base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "reload").size(), _guns._reload], [1, {}], "the reload frees it, once, and fills nothing")
	_say({"t": "sawst", "st": 2.0, "fuel": 60.0})
	t.equal([_saw.st, _guns.ammo[W]], [Chainsaw.IDLE, 60], "and the engine still runs")
	_guns.start_reload(W)
	t.check(_saw.st == Chainsaw.OFF and _guns._reload.get("w") == W, "the filling stops the engine")
	_guns._reload = {}
	_run()
	_saw.press(true)
	_say({"t": "sawst", "st": 0.0, "fuel": 0.0})
	t.check(_saw.st == Chainsaw.OFF and _guns._reload.get("w") == W, "an empty tank: he fills it")
	_guns._reload = {}
	return true


func test_reduced_gore() -> bool:
	await _start()
	_run()
	Options.opts.lessGore = true
	var z := _base._add(0, FEET + Vector3(0, 0, -1.0), {"yaw": PI})
	_base._zombies._body(z)
	z.body.loop("Idle1")
	_base._zombies.horde.move(z.body, 0.1, FEET + Vector3(0, 0, -1.0), PI)
	t.check(_cut().has("z"), "the server hears the same")
	t.equal([z.body.wound_count(), _base._zombies.horde.gibs.size()], [0, 0], "no wound and no flesh")
	Options.opts.lessGore = false
	_clean()
	return true


## The player sees a saw and not its edge: both fists are in the view and low, the side of the bar shows, and its end is near the dot while it cuts.
func test_the_hold_of_the_saw() -> bool:
	await _start()
	var view := _saw.hands
	var down := tan(deg_to_rad(36.0))
	for row: Array in [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0]]:
		for i in 90:
			view.show_saw(1.0 / 60.0, row[0], row[1], -1.0, 0.0, row[0])
		var title := "cut %d, flat %d" % row
		for fist: Vector3 in [ChainsawView.FRONT, ChainsawView.REAR]:
			var p := view.saw * fist
			var at := Vector2(p.x, p.y) / -p.z
			t.check(at.y < -0.10 and at.y > -down and absf(at.x) < down * 16.0 / 9.0, "%s: the fist is low in the view: %s" % [title, at])
		var foot := view.saw * Vector3(0.05, -0.155, -0.30)
		var tip := view.saw * Vector3(0.05, -0.155, -0.86)
		var way := (tip - foot).normalized()
		var off := rad_to_deg(way.angle_to(foot.direction_to(foot * 2.0)))
		t.check(off > 25.0 and off < 65.0, "%s: the bar goes across the view: %d degrees" % [title, off])
		var side := (view.saw.basis.x).dot(tip.normalized())
		t.check(absf(side) > 0.2, "%s: its flat side shows: %.2f" % [title, side])
		if row[0] > 0.0:
			t.check(Vector2(tip.x, tip.y).length() / -tip.z < 0.17, "%s: the end of the bar is near the dot: %s" % [title, tip])
	return true


func test_alone_it_works_too() -> bool:
	await _start()
	var fit := _guns.models.fitted(W, Arsenal.default_mods(W), true)
	for role: String in ["body", "dark", "bar", "chain", "chain_b", "run", "cord", "rope", "blood"]:
		t.check(GunModels.part(fit.node, role) != null, "the model has the part %s" % role)
	fit.node.free()
	t.check(Arsenal.is_main(W) and Arsenal.options(W, Arsenal.SIGHT).size() == 1, "a main place, no modules")
	t.check("chainsaw" in Shops.goods("heavy"), "a dealer sells it")
	return true
