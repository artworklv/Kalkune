extends RefCounted
## The first evening of a new player (#262): each step ends only by the deed, the fight goes first, death and a new visit keep what is done, each
## name has its own, and the map has its ring.

class Net extends Node:
	signal joining_again
	var my_id := 1
	var mode := "play"
	var alive := true
	var alone := false
	var seated := false
	var signed := false
	var player_name := "Anna"
	var welcome := {"id": 1}
	var ping := 20.0

class Weapons extends Node:
	var alive := true
	var hp := 100
	var armor := 0
	var money := 1000
	var since_shot := INF
	var page_open := false
	var wheel_open := false
	var aim_held := false
	var aimed := 0.0
	var binoculars := {"up": false}
	var aiming := false
	var gun := {"w": 1, "n": 30, "max": 30, "mode": "auto", "reload": null, "c4": false}

	func gun_state() -> Dictionary:
		return gun

	func nades_state() -> Dictionary:
		return {}

	func breath_state() -> float:
		return NAN

	func slots_state() -> Dictionary:
		return {}

	func sill_gun() -> String:
		return ""

class Zombies extends Node:
	var all: Dictionary[int, Zombie] = {}
	var state := {"st": "idle"}

	func fight() -> Dictionary:
		return state

class Map extends Node:
	var open := false
	var world_shown := false
	var world_map := WorldMap.new()
	var layer := CanvasLayer.new()

	func _init() -> void:
		add_child(layer)
		layer.add_child(world_map)
		world_map.size = Vector2(1920, 1080)
		world_map.visible = false

	func show_map(on: bool, outdoors := true) -> void:
		open = on
		world_shown = on and outdoors

	func guide_layer() -> CanvasLayer:
		return layer

	func areas() -> Array[Rect2]:
		return []

	func away() -> bool:
		return false

class Menu extends Node:
	signal options_changed
	signal language_changed
	var open_page := ""
	var hud_scale := 1.0

	func paused_over_game() -> bool:
		return false

const NEW := {"t": "welcome", "id": 1, "beginner": true}
const PURSE := {"t": "purse", "money": 1000, "own": 0}
const HIGH := 900.0

var t: Object
var _world: World
var _hud: Node
var _net := Net.new()
var _weapons := Weapons.new()
var _zombies := Zombies.new()
var _map := Map.new()
var _menu := Menu.new()
var _quests := Quests.new()
var _shops := Shops.new()
var _steps: FirstSteps


func _start(known := {}) -> void:
	if _world == null:
		var tree: SceneTree = t
		_world = World.new()
		tree.root.add_child(_world)
		var player := Player.new()
		var camera := Camera3D.new()
		camera.name = "Camera"
		player.add_child(camera)
		_world.add_child(player)
		_world.player = player
		player.active = true
		player.set_physics_process(false)
		camera.make_current()
		camera.position.y = 1.6
		var ground := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(400, 1, 400)
		ground.position = Vector3(0, HIGH - 0.5, 0)
		ground.add_child(shape)
		_world.add_child(ground)
		_hud = load("res://hud/hud.gd").new()
		for row: Array in [[&"net", _net], [&"weapons", _weapons], [&"zombies", _zombies], [&"map", _map], [&"menu", _menu], [&"hud", _hud]]:
			_world.modules[row[0]] = row[1]
			_world.add_child(row[1])
		_hud.setup(_world)
		_world.add_child(_shops)
		_shops._world = _world
		var shop := Shops.Shop.new()
		shop.index = 3
		shop.id = "yard22"
		shop.name = "Двор недостроя"
		shop.at = Transform3D(Basis.IDENTITY, Vector3(-120, HIGH, 0))
		shop.counter = shop.at.origin
		_shops.list = [shop] as Array[Shops.Shop]
		_steps = FirstSteps.new()
		_world.add_child(_steps)
		_steps.setup(_world, _quests, _shops)
		await tree.physics_frame
		await tree.physics_frame
	I18n.language = "en"
	Options.opts.hints = true
	_net.player_name = "Anna"
	_zombies.all.clear()
	_quests.list.clear()
	_shops.list[0].open = true
	_map.show_map(false)
	_map.world_map.way = {}
	_weapons.aimed = 0.0
	_weapons.gun = {"w": 1, "n": 30, "max": 30, "mode": "auto", "reload": null, "c4": false}
	_world.player.crouched = false
	_world.player.yaw = 0.0
	_world.player.position = Vector3(0, HIGH, 0)
	_steps.rest()
	_steps.known = known
	_steps.watch = GuideWatch.new(_world)
	_hud._timers.clear()
	_visit()


func _visit(ev := NEW) -> void:
	_steps.take(ev)
	_steps.take(PURSE)


func _pass(seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		_steps.step(0.1)
		_hud._process(0.1)


func _zombie(id: int, at: Vector3, k := 0) -> Zombie:
	_zombies.all[id] = Zombie.new({"id": float(id), "k": float(k), "p": [at.x, HIGH + at.y, at.z], "yaw": 0.0, "v": 1.0, "hp": 65.0, "max": 65.0, "own": 1.0, "how": 0.0, "lost": 0.0})
	return _zombies.all[id]


func _kill(id: int, by := 1) -> void:
	_zombies.all.erase(id)
	_steps.take({"t": "zdie", "z": id, "by": by, "part": 0})


func _has(id: String) -> bool:
	return _steps.evening.done(id)


func _words() -> Array:
	return _hud._guide.find_children("*", "Label", true, false).filter(func(n: Label) -> bool: return n.visible).map(func(n: Label) -> String: return n.text)


## The first three steps by deeds.
func _yard() -> void:
	_pass(0.4)
	_world.player.position = _steps.marks()[0][0]
	_world.player.position.y = HIGH
	_pass(1.3)
	_world.player.crouched = true
	_pass(1.8)
	_weapons.aimed = 1.0
	_pass(2.0)
	_weapons.aimed = 0.0


func test_the_whole_evening() -> bool:
	await _start()
	_pass(0.3)
	t.equal([_steps.line, _hud._guide.id, _hud._guide.visible], ["position", "position", true], "the first words within a second")
	t.check("1/8" in _words() and I18n.text("evening.role") in _words() and Guide.title("position") in _words(), "who he is, what to do, which step: %s" % [_words()])
	t.check(Guide.picture("position") != null and Guide._steps.get_size() == Vector2i(4, 2) * Guide.CELL, "data/ui/evening.webp")
	var mark: Vector3 = _steps.marks()[0][0]
	t.check(absf(mark.z + 6.0) < 0.01 and absf(mark.x) < 0.01, "6 m ahead: %s" % mark)
	_pass(11.0)
	t.check(not _hud._guide._bright, "11 s")
	_pass(20.0)
	t.equal([_steps.line, _hud._guide._bright, _hud._guide.visible], ["position", true, true], "who only stands sees it after 30 s, with a bright key")
	_world.player.position.z = -3.0
	_pass(0.5)
	t.equal([_steps.line, _hud._guide._bright], ["position", false], "he walks: it stays, he makes progress")
	_world.player.position.z = -5.0
	_pass(0.3)
	t.check(_has("position") and _hud._guide._hook.visible, "there: a hook")
	_pass(0.5)
	t.check(_steps.line != "crouch", "for 0.7 s")
	_pass(0.6)
	t.equal(_steps.line, "crouch", "then the next step without a pause")
	_world.player.crouched = true
	_pass(0.3)
	t.check(not _has("crouch"), "0.3 s are not enough")
	_pass(1.8)
	t.equal([_has("crouch"), _steps.line], [true, "sights"], "the sights")
	_world.player.yaw = 1.0
	_world.player.camera.rotation.y = 1.0
	_weapons.aimed = 1.0
	_pass(1.5)
	t.check(not _has("sights"), "beside the approach")
	_world.player.camera.rotation.y = 0.1
	_pass(1.0)
	t.check(_has("sights"), "6 degrees beside it are good")
	_world.player.camera.rotation.y = 0.0
	_weapons.aimed = 0.0
	var z := _zombie(1, Vector3(0, 0, -30))
	_pass(1.0)
	t.equal([_steps.line, _steps.marks().size(), _steps.marks()[0][1]], ["defend", 1, PeopleUi.RED], "a zombie with its mark")
	_weapons.since_shot = 0.1
	_pass(5.0)
	t.check(not _has("defend"), "a shot that misses is no lesson")
	_weapons.gun.n = 12
	_kill(z.id)
	t.check(_has("defend"), "it fell")
	_pass(1.2)
	t.equal(_steps.line, "load", "the magazine")
	_weapons.gun.reload = 0.5
	_pass(1.0)
	t.check(not _has("load"), "he loads")
	_weapons.gun.reload = null
	_weapons.gun.n = 30
	_pass(1.5)
	t.equal([_has("load"), _steps.line], [true, "unfold"], "loaded: the map")
	t.check(I18n.named("Двор недостроя") in _words(), "with the dealer of the yard: %s" % [_words()])
	_map.show_map(true, false)
	_pass(0.5)
	t.check(not _has("unfold") and I18n.text("evening.outside") in _words(), "the plan of a house is not the map")
	_map.show_map(true)
	_pass(1.3)
	t.equal([_steps.line, _map.world_map.goal.get("kind"), _hud._guide.get_parent() == _map.layer, _hud._guide.visible], ["pin", "shop", true, true], "the ring, and the card on the map")
	_map.world_map.way = {"x": 100.0, "z": 0.0, "name": ""}
	_pass(0.5)
	t.check(not _has("pin"), "another place")
	_map.world_map.way = {"x": -118.0, "z": 3.0, "name": ""}
	_pass(1.3)
	t.equal([_has("pin"), _map.world_map.goal], [true, {}], "the goal: the ring goes")
	_map.show_map(false)
	_pass(0.5)
	t.equal([_steps.line, _hud._guide.get_parent() == _hud._view], ["depart", true], "on his way")
	_world.player.position.x = -15.0
	_pass(0.5)
	t.check(not _has("depart"), "15 m")
	_world.player.position.x = -25.0
	_pass(0.5)
	t.check(_has("depart") and not _steps.evening.on and _hud._timers.has(&"title") and not _map.world_map.way.is_empty(), "20 m nearer: the goal of the war, and his way point stays")
	_visit()
	_pass(1.0)
	t.check(not _steps.evening.on and not _hud._guide.id in Evening.STEPS, "it never comes again for him")
	return true


func test_the_fight_goes_first_and_help_counts() -> bool:
	await _start()
	_pass(0.4)
	_zombie(1, Vector3(3, 0, -30))
	_pass(0.6)
	t.equal(_steps.line, "defend", "a zombie at 30 m: the fight before the first mark")
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(60, 12, 1)
	wall.position = Vector3(0, HIGH, -20)
	wall.add_child(box)
	_world.add_child(wall)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	_pass(0.6)
	t.check(_steps.evening.target == null and _steps.marks().all(func(m: Array) -> bool: return m[1] != PeopleUi.RED), "no mark through a wall")
	wall.free()
	await (t as SceneTree).physics_frame
	# a runner at 15 m comes before a walker at 10 m, a boss never
	_zombies.all.clear()
	_zombie(2, Vector3(0, 0, -10))
	_zombie(3, Vector3(5, 0, -14), 1)
	_zombie(4, Vector3(0, 0, -5), 7)
	_pass(0.5)
	t.equal(_steps.evening.target.id, 3, "the runner")
	# another player ends it: only who hurt it shortly before helped
	_kill(2, 2)
	t.check(not _has("defend"), "the kill of a friend")
	_steps.take({"t": "zhurt", "z": 3, "by": 1, "part": 0, "hp": 20})
	_pass(9.0)
	_kill(3, 2)
	t.check(not _has("defend"), "9 s later")
	_zombie(5, Vector3(0, 0, -20))
	_steps.take({"t": "zhurt", "z": 5, "by": 1, "part": 0, "hp": 20})
	_pass(3.0)
	_kill(5, 2)
	t.check(_has("defend") and _steps.evening._record.get("assist", false), "his help, 3 s before")
	_zombies.all.clear()
	_pass(1.2)
	t.equal(_steps.line, "position", "then the step that he left")
	return true


func test_without_a_zombie_the_map_comes() -> bool:
	await _start()
	_yard()
	t.equal(_steps.line, "defend", "he keeps the lookout")
	_pass(21.0)
	t.check(not _has("defend") and _steps.evening._record.has("no_fight"), "25 s and nobody: no fight, and no kill for waiting")
	_pass(1.0)
	t.equal(_steps.line, "unfold", "on with the map")
	_zombie(1, Vector3(0, 0, -25))
	_pass(0.8)
	t.equal(_steps.line, "defend", "the next contact brings the step back")
	_kill(1)
	t.check(_has("defend") and not _steps.evening._record.has("no_fight"), "now he can do it")
	return true


func test_death_a_new_visit_and_another_name() -> bool:
	await _start()
	_pass(0.4)
	_world.player.position.z = -5.0
	_pass(1.3)
	t.equal(_steps.line, "crouch", "one step is done")
	_steps.rest()
	t.equal([_steps.line, _steps.marks()], ["", []], "the dead see nothing")
	_world.player.position = Vector3(40, HIGH, 0)
	_pass(1.0)
	t.equal(_steps.line, "crouch", "he lives again: the same step")
	_steps.known = Prefs.table(FirstSteps.STORE)
	_visit({"t": "welcome", "id": 1, "beginner": false})
	_pass(1.0)
	t.equal([_steps.evening.on, _steps.line], [true, "crouch"], "after a reload it goes on, also when the server knows him now")
	_net.player_name = "Berta"
	_visit()
	_pass(1.0)
	t.equal(_steps.line, "position", "another new player on this computer has his own")
	_net.player_name = "Old hand"
	_visit({"t": "welcome", "id": 1, "beginner": false})
	_pass(1.0)
	t.check(not _steps.evening.on, "who is not new has none")
	for before: Dictionary in [{"old": true}, {"goal": true, "walk": true}]:
		await _start(before)
		t.check(not _steps.evening.on, "nor who had %s in this browser" % [before.keys()])
	return true


func test_a_goal_that_goes_away_the_switch_skip_and_repeat() -> bool:
	await _start()
	var e := _steps.evening
	for id: String in ["position", "crouch", "sights", "defend", "load", "unfold"]:
		e._finish(id)
	var q := Quests.Quest.new()
	q.id = 5
	q.data = {"kind": "rescue", "title": "Help", "step": {"p": [200.0, HIGH, 50.0]}}
	_quests.list[5] = q
	_map.show_map(true)
	_pass(0.5)
	t.equal([_steps.line, e.goal.kind, e.goal.x], ["pin", "sos", 200.0], "a call for help comes before the dealer")
	_map.world_map.way = {"x": 200.0, "z": 50.0, "name": ""}
	_pass(1.5)
	_map.show_map(false)
	_pass(0.5)
	t.equal(_steps.line, "depart", "on his way")
	_quests.list.clear()
	_pass(0.8)
	t.equal([_map.world_map.way, e.goal.kind, _steps.line], [{}, "shop", "unfold"], "the call is over: the way point goes, the map shows another place")
	_map.world_map.way = {"x": -120.0, "z": 0.0, "name": ""}
	_pass(0.5)
	_steps.skip_evening()
	t.equal([e.on, _steps.line], [false, ""], "skip")
	_visit()
	t.check(not e.on, "it stays away")
	_steps.repeat_evening()
	_pass(0.5)
	t.equal([e.on, _steps.line], [true, "position"], "repeat: from the first step")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	k.pressed = true
	_steps._input(k)
	_pass(1.0)
	t.equal([Options.opts.hints, _steps.line, _steps.marks()], [false, "", []], "K: no hints")
	Options.opts.hints = true
	Options.store_opts()
	_pass(0.5)
	t.equal(_steps.line, "position", "on again: it goes on")
	Binds.bind("KeyW", "KeyJ")
	I18n.language = "ru"
	_pass(0.3)
	t.check("J" in _words() and I18n.text("evening.position") in _words(), "the new key and the new language at once: %s" % [_words()])
	Binds.reset()
	I18n.language = "en"
	return true


## Five windows, four sizes of the HUD, three languages, beside the HUD of a fight.
func test_the_steps_have_room_and_few_words() -> bool:
	await _start()
	var tree: SceneTree = t
	var was := tree.root.size
	_steps.evening.close("skip")
	for size: Vector2i in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440)]:
		tree.root.size = size
		await tree.process_frame
		var view: Vector2 = _hud.view_size()
		for scale: float in [1.0, 1.05, 1.3, 1.6]:
			_menu.hud_scale = scale
			_hud._fit()
			for l: Array in I18n.LANGS:
				I18n.language = l[0]
				for id in Evening.STEPS:
					t.check(Guide.title(id).split(" ").size() <= 8, "%s %s: at most 8 words" % [l[0], id])
					_hud._timers.clear()
					_hud._guide.show_card("")
					_hud._guide.step(1.0, view, [] as Array[Rect2], scale, true)
					_hud.purse(1200, 25)
					_hud._process(1.0)
					if not _hud.guide(id):
						t.check(false, "%s %s x%.2f %s has no place" % [size, l[0], scale, id])
						continue
					_hud.guide_note(8, I18n.text("evening.role"), false)
					_hud._process(0.5)
					var card := (_hud._guide as Control).get_global_rect()
					var on: Array = _hud.areas(false).filter(func(p: Rect2) -> bool: return p.intersects(card))
					var mid := Rect2(view * Vector2(0.4, 0.0), view * Vector2(0.2, 1.0))
					if on or mid.intersects(card) or not Rect2(Vector2.ZERO, view).encloses(card):
						t.check(false, "%s %s x%.2f %s at %s lies on %s" % [size, l[0], scale, id, card, on])
	# at 1280 x 720 all steps stay on one side
	tree.root.size = Vector2i(1280, 720)
	await tree.process_frame
	_menu.hud_scale = 1.05
	_hud._fit()
	for id in Evening.STEPS:
		_hud._timers.clear()
		_hud.guide(id)
		_hud._process(0.5)
		t.check(_hud._guide.position.x > _hud.view_size().x / 2.0, "%s stands at the right" % id)
	tree.root.size = was
	_menu.hud_scale = 1.0
	I18n.language = "en"
	Prefs.put(FirstSteps.STORE, "")
	return true
