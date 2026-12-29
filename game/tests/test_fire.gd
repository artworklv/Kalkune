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


func test_128_fires_do_not_fill_the_page() -> bool:
	await _start()
	_fire.clear()
	var rows := []
	for i in 128:
		rows.append([i + 1, 20.0 + i % 12, -0.9, -30.0 + i / 12, 30.0])
	_fire.take({"t": "burn", "p": rows})
	var fx: Node = _world.module(&"fx")
	var flames: FxParticles = fx._add
	flames.clear()
	var from := flames.clock
	await _wait(1.0)
	# the ring keeps the dead ones too: the living ones are the starts in the longest life of a near flame
	var alive := flames._used / maxf(flames.clock - from, 0.1) * 1.75
	t.check(alive > 200.0 and alive < 1300.0, "%d flames live at one time, of %d places" % [alive, flames.multimesh.instance_count])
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
