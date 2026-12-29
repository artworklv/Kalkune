extends RefCounted
## The flamethrower and what burns (#260): the gun, the tank, the stream before a wall, the news of the server.

const W := FireModule.W

var t: Object
var _world: World
var _guns: Combat
var _fire: FireModule
var _dead: Dead

class Dead extends Node:
	var all: Dictionary[int, Zombie] = {}
	var doors: ZombieDoors
	var dodges: ZombieDodges

	func hit(_from: Vector3, _to: Vector3, _seen: Array[Dictionary] = []) -> Dictionary:
		return {}


func _start() -> void:
	if _guns:
		return
	var tree: SceneTree = t
	_world = World.new()
	_world.meta = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	_world.kv = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	_world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	_world.player.add_child(camera)
	tree.root.add_child(_world)
	tree.root.add_child(_world.player)
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_world.player.site = _world.site
	for title: StringName in [&"fx", &"weapons", &"fire"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
		await node.setup(_world)
	_guns = _world.module(&"weapons")
	_fire = _world.module(&"fire")
	_dead = Dead.new()
	_world.modules[&"zombies"] = _dead
	_world.add_child(_dead)
	_guns.always_active = true
	_guns.local.event.connect(_fire.take)
	_guns.own = -1
	var kit := Arsenal.default_kit()
	kit.k = [W, 1, 0]
	_guns.set_kit(kit, false)


func _stand(yaw: float, pitch: float) -> void:
	(_world.player.get_node("Camera") as Camera3D).make_current()
	_world.player.place(Vector3(24, -0.9, -9), yaw)
	_world.player.pitch = pitch
	await _wait(0.4)


func _wait(seconds: float) -> void:
	var until := _guns._now + seconds
	while _guns._now < until:
		await (t as SceneTree).process_frame


func _full() -> void:
	_guns.ammo[W] = 80
	_guns.local.ammo[W] = 80
	_guns.select(W)
	_guns._reload = {}


func _zombie(id: int, at: Vector3) -> Zombie:
	var z := Zombie.new({"id": id, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100, "max": 100, "own": 1, "how": 0})
	_dead.all[id] = z
	return z


func test_the_gun_is_built_of_the_materials_that_the_page_has() -> bool:
	await _start()
	for own: bool in [true, false]:
		var fit := _guns.models.fitted(W, Arsenal.default_mods(W), own)
		var like := _guns.models.fitted(Arsenal.number("pkp"), Arsenal.default_mods(Arsenal.number("pkp")), own)
		var mine: MeshInstance3D = GunModels.part(fit.node, "mag")
		var its: MeshInstance3D = GunModels.part(like.node, "mag")
		t.check(mine.get_surface_override_material(0) == its.get_surface_override_material(0), "the same material: no new texture")
		t.equal(mine.mesh.surface_get_format(0), its.mesh.surface_get_format(0), "the same form of the vertices: no new pipeline")
		t.check(absf(fit.S.muzzle.position.z + 0.775) < 0.001, "the muzzle")
		fit.node.free()
		like.node.free()
	var wide := Arsenal.default_mods(W)
	t.equal(Arsenal.options(W, Arsenal.MUZZLE).size(), 2, "one other nozzle")
	wide[Arsenal.MUZZLE] = Arsenal.options(W, Arsenal.MUZZLE)[1]
	var fan := _guns.models.fitted(W, wide, false)
	t.check(fan.S.muzzle.position.z < -0.82, "the fuel leaves the wide nozzle")
	fan.node.free()
	t.equal([Arsenal.poses(W), Guns.poses(W), Guns.id(W)], ["pkp", "pkp", "flamer"], "it has the poses of the PKP")
	t.equal(Arsenal.sanitize({"k": [W, 1, 0]}, -1).k, [W, 1, 0], "a main weapon")
	t.equal(Arsenal.sanitize({"k": [W, 1, 0]}, Arsenal.free_guns()).k, [1, 2, 0], "only for who owns it")
	t.check(Shops.goods("heavy").has("flamer") and Shops.item("flamer").price == 2400, "at the dealer")
	return true


func test_a_tank_is_eight_seconds() -> bool:
	await _start()
	await _stand(PI, -0.35)
	_full()
	await _wait(0.6)
	_guns.trigger(true)
	await _wait(2.15)
	t.check(absi(_guns.ammo[W] - 60) <= 2, "2 s of fuel: %d" % _guns.ammo[W])
	t.check(not _fire.patches.is_empty(), "it burns on the ground")
	t.check(not _fire.streams.is_empty(), "the stream")
	_guns.trigger(false)
	await _wait(0.1)
	t.check(_fire.streams.is_empty() and _guns._jet.is_empty(), "the valve is shut")
	var left := _guns.ammo[W]
	await _wait(0.4)
	t.equal(_guns.ammo[W], left, "no fuel is lost")
	_guns.ammo[W] = 1
	_guns.trigger(true)
	await _wait(0.5)
	t.equal(_guns._reload.get("w", -1), W, "an empty tank is changed")
	t.check(absf(_guns._reload.until - _guns._reload.from - 4.8) < 0.01, "in 4.8 s")
	_guns.trigger(false)
	_guns._reload = {}
	return true


func test_a_wall_stops_the_stream_and_all_behind_it_is_safe() -> bool:
	await _start()
	await _stand(PI, 0.0)
	_dead.all.clear()
	var eye := Vector3(24, 0.5, -9)
	var way := Vector3(0, 0, 1)
	var end := _fire.follow(eye, way, 12.0)
	t.check(end.s < 11.9 and end.normal != Vector3.ZERO, "the house is before him: %s" % [end])
	_zombie(1, Vector3(24, -0.9, -9 + end.s * 0.5))
	_zombie(2, Vector3(24, -0.9, -9 + end.s + 1.5))
	_zombie(3, Vector3(27, -0.9, -9 + end.s * 0.5))
	_fire.valve(true, false)
	_fire.streams[-1].from -= 2.0
	var out := _fire.report(eye, way)
	t.equal(out.get("z", []), [1] as Array[int], "only the one before the wall and in the stream")
	t.check(out.has("y") and out.y < 0.0, "the fuel runs down to the ground: %s" % [out])
	_fire.streams[-1].from = _fire._now
	t.equal(_fire.report(eye, way), {}, "no fuel in the first 0.15 s")
	_fire.streams[-1].from = _fire._now - FireModule.VALVE - 0.05
	t.check(not _fire.report(eye, way).has("y"), "fuel that flies does not burn at the own feet")
	_fire.valve(false, false)
	_dead.all.clear()
	return true


func test_the_way_of_the_fuel_is_that_of_the_server() -> bool:
	await _start()
	var p := _fire.path(Vector3.ZERO, Vector3.FORWARD, 12.0)
	t.check(p.is_equal_approx(Vector3(0, -0.65, -12)), "it falls 0.65 m at 12 m: %s" % p)
	return true


func test_the_news_of_the_server() -> bool:
	await _start()
	_fire.clear()
	var z := _zombie(9, Vector3(20, -0.9, -14))
	_fire.take({"t": "burn", "p": [[1, 20, -0.9, -12, 5.0], [2, 21, -0.9, -12, 5.0]], "z": [[9, 4.0, 0.3]]})
	t.equal([_fire.patches.size(), _fire.zombies_.size()], [2, 1], "two patches, one zombie")
	t.check(absf(z.panic_until - _fire._now - 0.5) < 0.02, "0.3 of its 0.8 s are over, on each page")
	var was := z.panic_until
	_fire.take({"t": "burn", "z": [[9, 4.0, 1.5]], "off": [1]})
	t.equal([z.panic_until, _fire.patches.size()], [was, 1], "more fuel is no new panic; a patch is gone")
	_fire.take({"t": "zdie", "z": 9, "by": 1, "w": W, "part": 0, "p": [20, -0.9, -14], "gib": false})
	t.equal([_fire.zombies_.size(), _fire.corpses.size()], [0, 1], "the corpse burns on")
	_fire.take({"t": "burn", "b": [[5, 3.0]], "c": [[0, 3.0]]})
	_fire.take({"t": "burn", "b": [[5, 0.0]]})
	t.equal([_fire.people.size(), _fire.cars.size()], [0, 1], "somebody beat out the flames")
	# who joins sees the same
	_fire.take({"t": "welcome", "fires": {"p": [[7, 1, 0, 1, 2.0]]}, "jets": [4]})
	t.equal([_fire.patches.keys(), _fire.streams.keys(), _fire.corpses.size()], [[7] as Array[int], [4] as Array[int], 0], "after a join")
	_fire.patches[7].until = _fire._now - 1.0
	_fire._all_fires(Vector3.ZERO)
	t.check(_fire.patches.is_empty(), "it burns out without a message")
	_fire.clear()
	_dead.all.clear()
	return true


## A row of two trees and one far away.
class Woods extends Node:
	const Trees := preload("res://plants/trees.gd")
	var by_id := {}
	var burnt := {}

	func add(id: int, at: Vector3) -> Object:
		var t := Trees.Plant.new()
		t.id = id
		t.at = at
		t.h = 9.0
		t.r = 0.2
		by_id[id] = t
		return t

	func near(x: float, z: float, r: float) -> Array:
		return by_id.values().filter(func(t: Object) -> bool: return Vector2(t.at.x - x, t.at.z - z).length() < r)

	func crown(_t: Object) -> Vector2:
		return Vector2(2.0, 5.0)

	func burn(t: Object, part: float) -> void:
		burnt[t.id] = part

	func through(from: Vector3, to: Vector3) -> Array:
		var out := []
		for t: Object in by_id.values():
			var s: float = (t.at - from).dot(from.direction_to(to))
			if s > 0.0 and s < from.distance_to(to) and absf(t.at.x - from.x) < 0.3:
				out.append({"t": t, "s": s, "y": 1.0, "r": 0.2})
		return out


class Plants extends Node:
	var trees := Woods.new()

	func _init() -> void:
		add_child(trees)


class Town extends Node:
	var house := 100

	func aim_house(_from: Vector3, _to: Vector3) -> int:
		return house

	func ready_at(_x: float, _z: float, _y := NAN) -> bool:
		return true

	func water_depth(_at: Vector3) -> float:
		return 0.0


func test_trees_burn() -> bool:
	await _start()
	_fire.clear()
	var plants := Plants.new()
	_world.modules[&"plants"] = plants
	_world.add_child(plants)
	var eye := Vector3(24, 0.6, -30)
	plants.trees.add(5, Vector3(24, -0.9, -24))
	plants.trees.add(6, Vector3(29, -0.9, -22))
	plants.trees.add(7, Vector3(60, -0.9, -24))
	_fire.valve(true, false)
	_fire.streams[-1].from -= 2.0
	var out := _fire.report(eye, Vector3(0, 0, 1))
	t.equal([out.get("tr", -1), out.get("nt", -1)], [5, 6], "the tree and the crown beside it")
	t.check(out.p[2] < -23.9, "it stops the stream")
	_fire.valve(false, false)
	_fire.take({"t": "burn", "r": [[5, 15.0]]})
	_fire.wood.step(0.1, _fire._now, eye, null)
	t.check(_fire.wood.blazes().size() >= 4, "it burns up to the crown")
	t.equal(plants.trees.burnt.get(5, 0.0), 0.0, "7 s old: the crown burns before it is black")
	_fire.take({"t": "burn", "r": [[5, 8.0]]})
	_fire.wood.step(0.1, _fire._now, eye, null)
	t.check(plants.trees.burnt.get(5, 0.0) > 0.5, "14 s old: its leaves are gone")
	t.check(_fire.smokes(Vector3(24, 0, -34), Vector3(24, 0, -14)), "its smoke hides who is behind it")
	t.check(not _fire.smokes(Vector3(20, 0, -34), Vector3(20, 0, -14)), "beside it one sees him")
	_fire.wood.trees[5].until = 0.0
	_fire.wood.step(0.1, _fire._now, eye, null)
	t.check(_fire.wood.trees.is_empty() and _fire.wood.charred.has(5), "it burnt out and stays black")
	_fire.wood.charred[5] = _fire._now - 301.0
	_fire.wood._fade_in = 0.0
	_fire.wood.step(0.1, _fire._now, eye, null)
	t.equal([plants.trees.burnt[5], _fire.wood.charred.size()], [0.0, 0], "after 300 s it is as before")
	var plant: Object = plants.trees.by_id[5]
	plant.hash = 0.7
	plant.burnt = 0.5
	t.check(absf(plant.custom().r - 4.7) < 0.001, "4 eighths of char and the hash in one number")
	_world.modules.erase(&"plants")
	plants.queue_free()
	_fire.clear()
	return true


func test_a_wooden_wall_burns_and_a_hole_does_not() -> bool:
	await _start()
	await _stand(PI, 0.0)
	_fire.clear()
	t.equal([FireWood.is_wooden(100), FireWood.is_wooden(1017), FireWood.is_wooden(1045), FireWood.is_wooden(2622)], [true, true, false, false], "the houses of the issue")
	var town := Town.new()
	_world.modules[&"territory"] = town
	_world.add_child(town)
	var eye := Vector3(24, 0.5, -9)
	var end := _fire.follow(eye, Vector3(0, 0, 1), 12.0)
	t.equal(_fire.wood.meets(eye, end).get("w", [])[0], 100, "a face of wood")
	town.house = 1045
	t.equal(_fire.wood.meets(eye, end), {}, "brick does not burn")
	var normal: Vector3 = end.normal
	var a := atan2(normal.z, normal.x)
	var p: Vector3 = end.p
	_fire._burn({"w": [[1, p.x, p.y, p.z, a, 24.0, 100], [2, p.x, p.y + 90.0, p.z, a, 24.0, 100]]})
	_fire.wood.squares[2].blaze.at = p + normal * 3.0      # no wall is there
	_fire.wood.step(0.1, _fire._now, eye, null)
	t.equal(_fire.wood.squares.keys(), [1] as Array[int], "only the one on the wall")
	t.check(_fire.wood.squares[1].known and _fire.wood.blazes().size() == 1, "it burns")
	_fire._burn({"wo": [1]})
	t.check(_fire.wood.squares.is_empty(), "the server let it go out")
	_world.modules.erase(&"territory")
	town.queue_free()
	_fire.clear()
	return true


func test_128_fires_do_not_fill_the_page() -> bool:
	await _start()
	_fire.clear()
	var rows := []
	for i in 128:
		rows.append([i + 1, 20.0 + i % 12, -0.9, -30.0 + i / 12, 30.0])
	_fire.take({"t": "burn", "p": rows})
	var fx: Node = _world.module(&"fx")
	var flames: FxParticles = fx._flame
	flames.clear()
	var from := flames.clock
	await _wait(1.0)
	# the ring keeps the dead ones too: the living ones are the starts in the mean life of a flame
	var alive := flames._used / maxf(flames.clock - from, 0.1) * 1.5
	t.check(alive > 100.0 and alive < 1200.0, "%d flames live at one time, of %d places" % [alive, flames.multimesh.instance_count])
	_fire.clear()
	return true


class Ears extends Node:
	var played: Array[String] = []
	var loops: Array[Loop] = []

	class Loop:
		var title := ""
		var stopped := false

		func move(_to: Vector3) -> void: pass
		func rate(_value: float) -> void: pass
		func gain(_value: float) -> void: pass
		func stop() -> void: stopped = true

	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		played.append(title)

	func foley(_id: String, _event: String, _at: Variant = null) -> void: pass      # the hands with the gun

	func loop(title: String, _at: Vector3) -> Loop:
		var l := Loop.new()
		l.title = title
		loops.append(l)
		return l

	func now() -> Array:
		return loops.filter(func(l: Loop) -> bool: return not l.stopped).map(func(l: Loop) -> String: return l.title)


func test_a_stream_has_its_own_voice_and_the_fires_go_on() -> bool:
	await _start()
	_fire.clear()
	await _wait(0.3)
	var ears := Ears.new()
	_world.modules[&"audio"] = ears
	var feet := _world.player.global_position
	_fire.take({"t": "burn", "p": [[1, feet.x + 9.0, feet.y, feet.z, 30.0]]})
	await _wait(0.3)
	t.equal(ears.now(), ["car_fire_loop"], "a fire crackles")
	var first: Ears.Loop = ears.loops[0]
	_fire.valve(true, false)
	_fire.aim(feet + Vector3(0, 1.5, 0), Vector3.FORWARD, 0.0)
	await _wait(0.6)
	t.check("smoke_start" in ears.played and "rocket_launch" in ears.played, "the valve hisses, then the fuel catches: %s" % [ears.played])
	t.check("rocket_fly_loop" in ears.now() and "smoke_loop" in ears.now(), "the stream roars: %s" % [ears.now()])
	t.check(not first.stopped and ears.now().count("car_fire_loop") == 1, "the other fire did not start again")
	_fire.valve(false, false)
	await _wait(0.3)
	t.equal(ears.now(), ["car_fire_loop"], "the valve is closed: only the fire is heard")
	_fire.clear()
	await _wait(0.4)
	t.equal(ears.now(), [], "no fire, no voice")
	_world.modules.erase(&"audio")
	ears.free()
	return true


func test_a_fat_one_that_burns_bursts_into_flames() -> bool:
	await _start()
	var flames: FxParticles = _world.module(&"fx")._flame
	var starts := {}
	for kind: int in [ZombieKinds.FAT, 0]:
		_fire.clear()
		var z := _zombie(700 + kind, _world.player.global_position + Vector3(0, 0, -8))
		z.k = kind
		_fire.take({"t": "burn", "z": [[z.id, 4.0, -1.0]]})
		flames.clear()
		_fire.take({"t": "zdie", "z": float(z.id), "by": 1.0, "w": float(W), "p": [z.draw.x, z.draw.y, z.draw.z], "gib": false})
		starts[kind] = flames._used
		_dead.all.erase(z.id)
	t.check(starts[ZombieKinds.FAT] >= 16 and starts[0] == 0, "flames of the burst: %s" % starts)
	_fire.clear()
	return true


func test_nothing_stays_after_the_game() -> bool:
	_guns = null
	_fire = null
	_dead = null
	_world.player.queue_free()
	_world.queue_free()
	_world = null
	for i in 3:
		await (t as SceneTree).process_frame
	return true
