extends RefCounted
## The field kit: the start of a new player, the Claymores, the places of the map, the artillery and what stops it, a journey.

const FRAME := 1.0 / 60.0
const FIELD := {"claymore": {"arc": 60.0, "range": 22.0, "arm": 2.0, "most": 6, "rays": 9}, "travel": {"held": 150.0},
	"strike": {"near": 60.0, "far": 900.0, "gap": 90.0, "shells": 8, "spread": 30.0}}

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed
	signal mode_changed(mode: String, problem: String)
	var mode := "play"
	var alone := false
	var alive := true
	var my_id := 1
	var look := 0
	var signed := false
	var weapon := 255
	var device := false
	var kit := {}
	var clock := 100.0
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func server_time() -> float:
		return clock

	func of(kind: String) -> Array[Dictionary]:
		return sent.filter(func(e: Dictionary) -> bool: return e.t == kind)

## A flat land, all of it loaded.
class Land extends Node:
	var meta := {"fence": [[-500, -500], [500, -500], [500, 500], [-500, 500]],
		"roads": [{"cls": "street", "pts": [-4000, 1000, 4000, 1000]}, {"cls": "path", "pts": [-4000, -2000, 4000, -2000]}],
		"houses": [{"p": [-50, 900, 50, 900, 50, 1100, -50, 1100], "y": [0.0, 9.0]}],
		"water": [{"rings": [[1000, -3000, 2000, -3000, 2000, -2500, 1000, -2500]]}]}

	func ready_at(_x: float, _z: float, _y := NAN) -> bool:
		return false

	func ground(_x: float, _z: float) -> float:
		return 0.0

	func water_depth(_at: Vector3) -> float:
		return 0.0

	func blast(_at: Vector3, _radius: float, _own := false, _hole := 0.0) -> Dictionary:
		return {}

class Audio extends Node:
	var heard: Array[Array] = []

	func ears() -> Vector3:
		return Vector3.ZERO

	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		heard.append([title])

	func far(title: String, at: Vector3, volume: float, _hidden := false, _rate := 1.0) -> void:
		heard.append([title, at, volume])

	func blast(kind: String, _at: Vector3, _own := false) -> void:
		heard.append(["blast " + kind])

var t: Object
var _world: World
var _guns: Combat
var _gear: Node
var _net: Net
var _audio: Audio
var _sectors: Sectors
var _wall: StaticBody3D


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.set_meta("surface", "grass")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	_world.add_child(body)
	return body


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	_world.meta = {"levels": {}}
	_world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	_world.player.add_child(camera)
	tree.root.add_child(_world)
	_world.add_child(_world.player)
	_net = Net.new()
	_audio = Audio.new()
	for row: Array in [[&"net", _net], [&"territory", Land.new()], [&"audio", _audio]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_guns = load("res://weapons/weapons.gd").new()
	_world.modules[&"weapons"] = _guns
	_world.add_child(_guns)
	await _guns.setup(_world)
	_guns.always_active = true
	_sectors = load("res://sectors/sectors.gd").new()
	_world.modules[&"sectors"] = _sectors
	_world.add_child(_sectors)
	for row: Array in [["home", Vector2.ZERO, "free"], ["held", Vector2(0, 300), "held"], ["back", Vector2(300, 0), "contested"], ["war", Vector2(-300, 0), "assault"]]:
		var s := Sectors.Sector.new()
		s.seed = row[1]
		s.sp = Vector3(row[1].x, 0, row[1].y)
		s.st = row[2]
		_sectors.rows[row[0]] = s
	_gear = load("res://gear/gear.gd").new()
	_world.modules[&"gear"] = _gear
	_world.add_child(_gear)
	_gear.setup(_world)
	_box(Vector3(300, 1, 300), Vector3(0, -0.5, 0))
	_net.event.emit({"t": "welcome", "id": 1, "field": FIELD})
	_net.event.emit({"t": "purse", "money": 0, "own": Arsenal.free_guns(), "gren": [2, 2, 0], "flares": 0, "bag": {"charge": 1, "claymore": 2, "travel": 1, "strike": 1}})
	_guns.revive()
	_net.event.emit({"t": "inv", "hp": 100, "armor": 0, "ammo": Arsenal.guns.map(func(_g: Dictionary) -> int: return 1)})
	await _stand(Vector3.ZERO, 0.0, -0.45)


func _stand(at: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	_world.player.place(at, yaw)
	_world.player.pitch = pitch
	_world.player.on_floor = true
	_world.player.set_physics_process(false)
	_world.player.camera.position = Vector3(0, 1.63, 0)
	_world.player.camera.rotation = Vector3(pitch, 0, 0)
	_world.player.rotation.y = yaw
	await _wait(0.1)


func _wait(seconds: float) -> void:
	await (t as SceneTree).create_timer(seconds).timeout


func test_a_new_player_has_two_guns_and_one_charge() -> bool:
	await _start()
	t.equal(Arsenal.default_kit().k, [1, 2, Arsenal.NONE], "no pistol")
	t.equal(Arsenal.carried(_guns.kit, Arsenal.free_guns()), [1, 2, Arsenal.C4] as Array[int], "AK, SVD, C4")
	t.equal(Arsenal.places(_guns.kit, Arsenal.free_guns() | 1 << Arsenal.RPG), [1, 2, 255, Arsenal.RPG, Arsenal.C4, 255] as Array[int], "a bought RPG-7 has the key 4, C4 keeps the key 5")
	_guns.select(Arsenal.C4)
	t.equal(_guns.current, Arsenal.C4, "the charge in the hand")
	_net.event.emit({"t": "inv", "hp": 100, "armor": 0, "ammo": Arsenal.guns.map(func(g: Dictionary) -> int: return 0 if g.id == "c4" else 1)})
	_guns.start_reload(Arsenal.C4)
	t.check(_net.of("reload").is_empty() and _guns._reload.is_empty() and _guns.current == 1, "no new charge out of nothing, and the AK is in the hand")
	_net.event.emit({"t": "inv", "hp": 100, "armor": 0, "ammo": Arsenal.guns.map(func(_g: Dictionary) -> int: return 1)})
	t.equal(_guns.ammo[Arsenal.C4], 1, "a bought one is there at once")
	return true


func test_the_health_comes_back_without_a_change_of_the_rounds() -> bool:
	await _start()
	_guns.hp = 40
	var ammo := _guns.ammo.duplicate()
	_guns._reload = {"w": 1, "from": 0.0, "until": INF}
	_net.event.emit({"t": "heal", "hp": 41})
	t.equal([_guns.hp, _guns.ammo, _guns._reload.w], [41, ammo, 1], "one point more, the reload goes on")
	_guns._reload = {}
	return true


func test_a_claymore_goes_where_he_looks_and_knows_the_wall() -> bool:
	await _start()
	var mines: Claymores = _gear.claymores
	for wall: bool in [false, true]:
		if wall:
			_wall = _box(Vector3(12, 3, 0.2), Vector3(0, 1.5, -8))
			await _wait(0.1)
		_net.sent.clear()
		mines.key(true)
		await _wait(0.3)
		t.check(mines.holding and mines.plan.visible, "the outline shows while the key is down")
		mines.key(false)
		await _wait(0.4)
		var said := _net.of("mine")
		t.equal(said.size(), 1, "one mine")
		if said.is_empty():
			return true
		var p: Vector3 = Combat.vec(said[0].p)
		t.check(p.z < -1.0 and p.z > -3.1 and absf(p.x) < 0.1 and absf(p.y) < 0.05 and absf(said[0].yaw) < 0.02, "before his feet, the front away from him: %s" % said[0])
		var free: Array = said[0].f
		var middle := 8.0 + p.z - 0.1 if wall else 22.0
		t.check(free.size() == 9 and absf(free[4] - middle) < 0.2, "the free way of the middle ray: %s" % [free])
	_wall.free()
	return true


func test_a_mine_stands_is_taken_back_and_goes_off() -> bool:
	await _start()
	var mines: Claymores = _gear.claymores
	_net.event.emit({"t": "mine", "id": 5, "by": 1, "p": [0.0, 0.0, -1.4], "yaw": 0.0})
	_net.event.emit({"t": "mine", "id": 6, "by": 2, "p": [6.0, 0.0, -1.4], "yaw": 0.0})
	t.equal([mines.mines.size(), _gear.map_marks().size()], [2, 1], "both stand, the map has only the own one")
	await _stand(Vector3.ZERO, 0.0, -0.85)
	var from := _world.player.camera.global_position
	var u: Dictionary = _gear.usable(from, from - _world.player.camera.global_basis.z * 2.0)
	t.check(u.has("use") and not u.dead, "he can take it")
	_net.sent.clear()
	if u:
		u.use.call()
	t.equal(_net.of("mineback").map(func(e: Dictionary) -> int: return e.id), [5], "he asks the server")
	_net.event.emit({"t": "minegone", "id": 5, "by": 1})
	_audio.heard.clear()
	_net.event.emit({"t": "mineblast", "id": 6, "by": 2, "p": [6.0, 0.0, -1.4], "yaw": 0.0})
	t.equal(mines.mines.size(), 0, "none is left")
	t.check(_audio.heard.has(["blast claymore"]), "its sound")
	return true


func test_the_land_finds_a_road_and_no_house_and_no_water() -> bool:
	await _start()
	var land: GearLand = _gear.land
	var s := land.spot(Vector2(200, 130))
	t.check(s and s.road and s.position.distance_to(Vector3(200, 0.05, 100)) < 0.01, "on the street 30 m away: %s" % s)
	s = land.spot(Vector2(3, 98))
	t.check(s and not land.built(Vector2(s.position.x, s.position.z)), "not in the house on the street: %s" % s)
	s = land.spot(Vector2(-200, -205))
	t.check(s and not s.road and s.position.distance_to(Vector3(-200, 0.05, -205)) < 0.01, "a path is no road: he comes where he clicked")
	t.equal(land.spot(Vector2(150, -275)), {}, "in the middle of the lake there is no place")
	t.equal(land.spot(Vector2(700, 700)), {}, "nor outside the fence")
	t.equal([land.top(Vector2(0, 98)), land.top(Vector2(20, 98))], [9.0, 0.0], "a shell hits the roof, and the ground beside it")
	return true


func test_the_artillery_fires_only_at_the_land_of_the_dead() -> bool:
	await _start()
	var strikes: Strikes = _gear.strikes
	await _stand(Vector3.ZERO)
	var why := {}
	for row: Array in [["held", Vector2(0, 300)], ["contested", Vector2(300, 0)], ["attacked", Vector2(-300, 0)], ["home", Vector2(0, 80)]]:
		why[row[0]] = strikes.stop(row[1])
	t.equal(why, {"held": "", "contested": "", "attacked": "free", "home": "free"}, "infected and partly freed land only")
	_sectors.rows.home.st = "held"
	t.equal([strikes.stop(Vector2(0, 40)), strikes.stop(Vector2(0, 950))], ["near", "far"], "the reach")
	_sectors.rows.home.st = "free"
	# at the border no shell falls on free land
	for i in 20:
		for q: Array in strikes.aim(Vector2(0, 160)):
			t.check(q[2] > 149.9 and Vector2(q[0], q[2] - 160.0).length() <= 30.0, "a shell at %s" % [q])
	_net.sent.clear()
	t.equal(strikes.call_at(Vector2(0, 300)), "", "the call")
	var said := _net.of("strike")
	t.check(said.size() == 1 and said[0].s.size() == 8, "8 shells: %s" % [said])
	_guns.bag.strike = 0
	t.equal(strikes.stop(Vector2(0, 300)), "none", "without one in the bag")
	_guns.bag.strike = 1
	return true


func test_one_hears_the_battery_then_the_shell_then_the_blast() -> bool:
	await _start()
	var strikes: Strikes = _gear.strikes
	_audio.heard.clear()
	_net.clock = 200.0
	_net.event.emit({"t": "strike", "id": 3, "by": 2, "p": [0.0, 0.0, 300.0], "from": [4000.0, 0.0, 3000.0], "s": [{"p": [0.0, 0.0, 300.0], "fired": 202.0, "at": 216.5}]})
	t.equal(strikes.stop(Vector2(0, 300)), "wait", "the battery loads for all")
	var at := {}
	while _net.clock < 217.0:
		strikes.step(FRAME)
		for h in _audio.heard:
			at.get_or_add(h[0], _net.clock)
		_net.clock += FRAME
	t.check(at.has("arty_far") and absf(at.arty_far - 202.0) < 0.05, "the report: %s" % at)
	t.check(at.has("arty_in_far") and absf(at.arty_in_far - 213.5) < 0.05, "the whistle ends with the impact: %s" % at)
	_net.event.emit({"t": "shell", "id": 3, "k": 0, "by": 2, "p": [0.0, 0.0, 300.0], "hole": 0.0, "crater": 3.0, "town": false})
	t.check(_audio.heard.has(["blast arty"]), "the blast")
	_net.clock = 230.0
	strikes.step(FRAME)
	t.check(strikes.list.is_empty() and _gear.map_marks().is_empty(), "the mark goes")
	_net.clock = 1000.0
	return true


func test_what_stops_a_journey_on_the_page() -> bool:
	await _start()
	t.equal([_gear.travel_stop(Vector2(0, 100)), _gear.travel_stop(Vector2(0, 290)), _gear.travel_stop(Vector2(700, 0))], ["", "held", "fence"], "free land, a strongpoint of the dead, outside")
	_guns.bag.travel = 0
	t.equal(_gear.travel_stop(Vector2(0, 100)), "none", "without one in the bag")
	_guns.bag.travel = 1
	_net.sent.clear()
	_gear.travel(_gear.land.spot(Vector2(200, 130)))
	t.equal(_net.of("travel").size(), 1, "he asks the server")
	return true


func test_each_reason_has_its_words() -> bool:
	for l: String in ["en", "lv", "ru"]:
		for key: String in ["travel.none", "travel.seat", "travel.fight", "travel.fence", "travel.held", "travel.dead", "travel.room", "strike.none", "strike.free", "strike.wait", "strike.near", "strike.far",
				"strike.fence", "strike.called", "strike.warn", "mine.none", "mine.put", "mine.ground", "mine.wall", "mine.many", "mine.take", "mine.other", "gear.go.travel", "gear.go.strike", "gear.pick", "map.mine", "map.strike"]:
			t.check(I18n._texts[l].has(key), "%s in %s" % [key, l])
	return true
