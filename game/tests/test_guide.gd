extends RefCounted
## The cards of the guide (#225): when they come and go, one at a time, what the browser keeps, the switch, the keys of the player, and their
## place on the HUD in each language and size.

const SIZES: Array[Vector2i] = [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440)]

class Net extends Node:
	signal joining_again
	var my_id := 1
	var mode := "play"
	var alive := true
	var alone := false
	var seated := false
	var signed := false
	var welcome := {"id": 1}
	var ping := 20.0

class Weapons extends Node:
	var alive := true
	var hp := 100
	var armor := 40
	var money := 1000
	var current := 1
	var since_shot := INF
	var page_open := false
	var wheel_open := false
	var aim_held := false
	var aimed := 0.0
	var binoculars := {"up": false}
	var aiming := false
	var dark := false
	var device := false
	var gun := {"w": 1, "n": 30, "max": 30, "mode": "auto", "reload": null, "c4": false, "device": false, "radio": 0}
	var nades := {"counts": [1, 1, 1], "k": 0, "flares": 5, "lit": false}

	func gun_state() -> Dictionary:
		return gun

	func nades_state() -> Dictionary:
		return nades

	func breath_state() -> float:
		return NAN

	func slots_state() -> Dictionary:
		return {}

	func sill_gun() -> String:
		return ""

	func _is_dark() -> bool:
		return dark

class Zombies extends Node:
	var all: Dictionary[int, Zombie] = {}
	var state := {"st": "idle"}

	func fight() -> Dictionary:
		return state

class Folk extends Node:
	var squads := {"orders": {"now": {}}}

class Map extends Node:
	var open := false

class Menu extends Node:
	signal options_changed
	signal language_changed
	var open_page := ""
	var hud_scale := 1.0

	func paused_over_game() -> bool:
		return false

var t: Object
var _world: World
var _hud: Node
var _net := Net.new()
var _weapons := Weapons.new()
var _zombies := Zombies.new()
var _folk := Folk.new()
var _map := Map.new()
var _menu := Menu.new()
var _steps: FirstSteps


func _start() -> void:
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
		camera.make_current()
		player.position = Vector3(0, 900, 0)
		_hud = load("res://hud/hud.gd").new()
		for row: Array in [[&"net", _net], [&"weapons", _weapons], [&"zombies", _zombies], [&"folk", _folk], [&"map", _map], [&"menu", _menu], [&"hud", _hud]]:
			_world.modules[row[0]] = row[1]
			_world.add_child(row[1])
		_hud.setup(_world)
		_steps = FirstSteps.new()
		_world.add_child(_steps)
		var shops := Shops.new()
		_world.add_child(shops)
		_steps.setup(_world, Quests.new(), shops)
		await tree.process_frame
	I18n.language = "en"
	Options.opts.hints = true
	_net.seated = false
	_weapons.dark = false
	_weapons.gun.device = false
	_weapons.gun.radio = 0
	_weapons.current = 1
	_folk.squads.orders.now = {}
	_map.open = false
	_zombies.all.clear()
	_zombies.state = {"st": "idle"}
	_new({"first": true, "goal": true, "walk": true, "kit": true})


## A visit: `known` = what the browser kept.
func _new(known: Dictionary) -> void:
	_steps.rest()
	_hud._guide.show_card("")
	_hud._guide.step(1.0, _hud.view_size(), [] as Array[Rect2], 1.0, true)
	_hud._timers.clear()
	_steps.known = known
	_steps._judged = true
	_steps.evening.on = false
	_steps._clock = 0.0
	_steps._quiet = 0.0
	_steps._pause = 0.0
	_steps._next.clear()
	_steps.watch = GuideWatch.new(_world)


func _pass(seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		_steps.step(0.1)
		_hud._process(0.1)


func _zombie(id: int, far: float) -> void:
	_zombies.all[id] = Zombie.new({"id": float(id), "k": 0.0, "p": [far, 900.0, 0.0], "yaw": 0.0, "v": 1.0, "hp": 100.0, "max": 100.0, "own": 1.0, "how": 0.0, "lost": 0.0})


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	_steps._input(e)


func test_a_card_comes_when_it_is_useful_and_goes_when_it_is_done() -> bool:
	await _start()
	_pass(6.0)
	t.equal(_steps.line, "", "by day at a quiet place nothing is new")
	_weapons.dark = true
	_pass(3.0)
	t.equal(_steps.line, "", "3 s of darkness")
	_pass(2.0)
	t.equal([_steps.line, _hud._guide.id, _hud._guide.visible], ["lamp", "lamp", true], "then the lamp")
	_key(KEY_N)
	t.equal([_steps.line, _steps.known.has("lamp"), Prefs.table(FirstSteps.STORE).has("lamp")], ["", true, true], "his key: learned, and the browser keeps it")
	_pass(0.4)
	t.check(_hud._guide.visible and _hud._guide._hook.visible, "the card says so for a moment")
	_pass(1.5)
	t.check(not _hud._guide.visible, "and goes")
	_steps.known = Prefs.table(FirstSteps.STORE)
	_pass(400.0)
	t.check(_steps.known.has("lamp") and _steps.seen("lamp") == 0, "it never comes again")
	return true


func test_a_card_goes_after_some_seconds_and_comes_two_times_at_most() -> bool:
	await _start()
	_weapons.dark = true
	_steps.known.flare = true
	_pass(4.5)
	t.equal(_steps.line, "lamp", "the first time")
	_pass(FirstSteps.CARD_S)
	t.equal(_steps.line, "", "9 s")
	_pass(100.0)
	t.equal([_steps.line, _steps.seen("lamp")], ["", 1], "not soon again")
	_pass(90.0)
	t.equal(_steps.seen("lamp"), 2, "the second time")
	_new(Prefs.table(FirstSteps.STORE))
	t.equal(_steps.seen("lamp"), 2, "the browser keeps the count")
	_pass(300.0)
	t.equal([_steps.line, _steps.seen("lamp")], ["", 2], "no third time")
	return true


func test_one_at_a_time_and_who_saves_the_life_is_first() -> bool:
	await _start()
	_weapons.dark = true
	_folk.squads.orders.now = {"k": "watch"}
	_pass(6.0)
	t.equal(_steps.line, "squad", "two are useful: one shows")
	_pass(9.0)
	t.equal(_steps.line, "", "then none")
	_pass(20.0)
	t.equal(_steps.line, "", "also not at once the next one")
	_pass(9.0)
	t.equal(_steps.line, "lamp", "after a rest the other one")
	# the dead strike the door before him
	var doors := ZombieDoors.new(_world, null)
	var b := ZombieDoors.Breach.new()
	b.middle = Vector3(0, 900, -1)
	b.along = Vector3(1, 0, 0)
	b.side = 1
	b.crew = [7] as Array[int]
	doors.all[1] = b
	_zombie(7, 2.0)
	_world.modules[&"zombies"] = _with_doors(doors)
	_pass(0.4)
	t.equal([_steps.line, _hud._guide.id], ["door", "door"], "the door is first, also in the first seconds of a fight")
	t.equal(_shown(), 1, "one card")
	b.crew.clear()
	_pass(0.5)
	t.equal(_steps.line, "", "nobody strikes it any more: the card goes")
	_world.modules[&"zombies"].free()
	_world.modules[&"zombies"] = _zombies
	doors.free()
	return true


class DoorZombies extends Zombies:
	var doors: ZombieDoors


func _with_doors(doors: ZombieDoors) -> Node:
	var out := DoorZombies.new()
	out.doors = doors
	out.all = _zombies.all
	return out


func _shown() -> int:
	return int(_hud._guide.visible and _hud._guide.modulate.a > 0.0) + int(_hud._tip.get_child_count() > 0)


func test_a_fight_is_not_disturbed() -> bool:
	await _start()
	_steps.known.merge({"shoot": true, "head": true, "reload": true})
	for i in 4:
		_zombie(i, 15.0 + i)
	_pass(7.0)
	t.equal(_steps.line, "", "the first seconds of a fight are quiet")
	_pass(4.0)
	t.equal(_steps.line, "grenade", "a crowd: the grenade")
	_key(KEY_G)
	_pass(2.0)
	t.equal([_steps.line, _steps.known.has("grenade")], ["", true], "he took one")
	_steps.known.erase("kit")
	_key(KEY_I)
	t.check(_steps.known.has("kit"), "the inventory is learned with its key: its page stops the game")
	# a card that needs quiet gives way
	await _start()
	_steps.known.merge({"shoot": true, "head": true, "reload": true, "grenade": true})
	_weapons.current = Arsenal.C4
	_pass(1.5)
	t.equal(_steps.line, "c4", "the charge in his hand")
	_zombie(1, 20.0)
	_pass(0.5)
	t.equal([_steps.line, _steps.seen("c4")], ["", 0], "a zombie comes: it goes, and that did not count")
	return true


func test_who_knows_the_game_gets_only_what_is_new_for_him() -> bool:
	await _start()
	_new({"old": true})
	_weapons.dark = true
	_steps.watch.played = 1000.0
	_pass(60.0)
	t.check(_steps.seen("lamp") + _steps.seen("map") + _steps.seen("kit") + _steps.seen("walk") == 0 and _hud._title.modulate.a == 0.0, "no first steps for him")
	_folk.squads.orders.now = {"k": "back"}
	_pass(3.0)
	t.equal(_steps.line, "squad", "an order he never gave")
	_steps.take({"t": "forder", "by": 2, "s": "a", "k": "back"})
	t.equal(_steps.line, "squad", "somebody else gave one")
	_steps.take({"t": "forder", "by": 1, "s": "a", "k": "back"})
	t.equal(_steps.line, "", "he gave one")
	_steps.take({"t": "bnew", "b": [[1, 0, 0, 0, 0, 0, 0, 0, 0, 0]]})
	t.check(not _steps.known.has("build"), "the wall of another player")
	_steps.take({"t": "bnew", "b": [[1, 0, 0, 0, 0, 0, 0, 0, 1, 0]]})
	_pass(0.5)
	t.check(not _steps.known.has("build"), "his own site is still empty")
	var works := Works.new()
	works.builder.work_id = 1
	_world.modules[&"works"] = works
	_pass(0.5)
	t.check(_steps.known.has("build"), "he fills it")
	_world.modules.erase(&"works")
	works.free()
	return true


func test_after_a_death_with_a_choice() -> bool:
	await _start()
	Prefs.put(ComeBack.KEY, "")
	var players := Dead.new()
	_world.modules[&"players"] = players
	players.back.offers = true
	_steps.rest()
	players.back.clear()              # he lives again
	_pass(4.0)
	t.equal(_steps.line, "back", "the yard or the front")
	Prefs.put(ComeBack.KEY, "front")
	_pass(0.5)
	t.equal([_steps.line, _steps.known.has("back")], ["", true], "he chose")
	Prefs.put(ComeBack.KEY, "")
	_world.modules.erase(&"players")
	players.free()
	return true


class Works extends Node:
	var on := true
	var builder := {"mode": 0, "work_id": 0}


class Dead extends Node:
	var back := ComeBack.new()


class Any extends Node:
	var on := true
	var stock: Array = []
	var all: Dictionary = {}
	var list: Array = []
	var page := {"visible": false}
	var pulls := Pulls.new()
	var seats: VehicleSeats


class Pulls extends RefCounted:
	var shown := {}

	func _shown() -> Dictionary:
		return shown


## The moments that need a fight, a zombie at the own car or land of the dead.
func test_the_moments_of_the_other_cards() -> bool:
	await _start()
	var w := _steps.watch
	t.check(not w.wants("flare", 30.0), "by day no flare")
	_weapons.dark = true
	t.equal([w.wants("flare", 30.0), w.wants("flare", 5.0), w.wants("flare", 90.0)], [true, false, false], "at night with a zombie, not beside him and not far away")
	_weapons.nades.flares = 0
	t.check(not w.wants("flare", 30.0), "he has none")
	_weapons.nades.flares = 5
	var vehicles := Any.new()
	_world.modules[&"vehicles"] = vehicles
	t.check(not w.wants("throw", 0.0), "nobody pulls him")
	vehicles.pulls.shown = {"warn": 0.5}
	t.check(not w.wants("throw", 0.0), "a warning is not yet the moment")
	vehicles.pulls.shown = {"key": true}
	_zombie(1, 1.0)
	_pass(0.4)
	t.equal([_steps.line, _hud._guide.id], ["throw", "throw"], "the key counts: the card comes at once")
	t.check(_hud._guide.scale.x > 1.0, "and it is large: %s" % _hud._guide.scale.x)
	vehicles.pulls.shown = {}
	_pass(0.4)
	t.equal(_steps.line, "", "he is free")
	_world.modules.erase(&"vehicles")
	vehicles.free()
	_zombies.all.clear()
	var sectors := Sectors.new()
	var ours := Sectors.Sector.new()
	ours.id = "ours"
	ours.seed = Vector2(500, 0)
	var dead := Sectors.Sector.new()
	dead.id = "dead"
	dead.st = "held"
	dead.live = true
	dead.near = ["ours"] as Array[String]
	dead.sp = Vector3(100, 900, 0)
	sectors.rows = {"ours": ours, "dead": dead}
	_world.modules[&"sectors"] = sectors
	t.check(w.wants("sector", INF), "100 m to a strongpoint of the dead")
	dead.sp.x = 200.0
	t.check(not w.wants("sector", INF), "200 m")
	dead.sp.x = 100.0
	dead.near.clear()
	t.check(not w.wants("sector", INF), "nobody can take it now")
	_world.modules.erase(&"sectors")
	sectors.free()
	return true


## The rule of the body that stays: after 2 min of the game, with a zombie near. It tells a rule, so he knows it when he read it.
func test_who_leaves_in_a_fight_hears_the_rule_of_the_body() -> bool:
	await _start()
	_steps.known.merge({"shoot": true, "head": true, "reload": true})
	var w := _steps.watch
	w.played = 119.0
	t.check(not w.wants("leave", 30.0), "not in the first 2 min")
	w.played = 120.0
	t.equal([w.wants("leave", 30.0), w.wants("leave", 41.0), w.wants("leave", INF)], [true, false, false], "a zombie within 40 m, not farther, not without one")
	_world.player.seat = Node.new()
	t.check(not w.wants("leave", 30.0), "not in a car")
	_world.player.seat.free()
	_world.player.seat = null
	_pass(12.0)
	t.equal(_steps.line, "", "no zombie: no card")
	_zombie(1, 30.0)
	_pass(7.0)
	t.equal(_steps.line, "", "the first seconds of a fight are quiet")
	_pass(4.0)
	t.equal([_steps.line, _hud._guide.id], ["leave", "leave"], "then the card")
	_pass(3.0)
	_steps.rest()                     # he dies before he read all of it
	t.equal([_steps.line, _steps.seen("leave"), _steps.known.has("leave")], ["", 1, false], "it came one time, and he does not know it yet")
	_pass(170.0)
	t.equal(_steps.seen("leave"), 1, "not soon again")
	_pass(15.0)
	t.equal([_steps.line, _steps.seen("leave")], ["leave", 2], "the second time")
	_pass(FirstSteps.CARD_S)
	t.equal([_steps.line, _steps.known.has("leave"), Prefs.table(FirstSteps.STORE).has("leave")], ["", true, true], "9 s: he read it, and the browser keeps it")
	_pass(400.0)
	t.equal([_steps.line, _steps.seen("leave")], ["", 2], "it never comes again")
	_new({"old": true, "shoot": true, "head": true, "reload": true})
	_steps.watch.played = 500.0
	_pass(4.0)
	t.equal(_steps.line, "leave", "the rule is new also for who knows the game")
	_zombies.all.clear()
	return true


func test_the_switch_and_the_keys_of_the_player() -> bool:
	await _start()
	_weapons.dark = true
	_key(KEY_K)
	t.check(Options.opts.hints, "without a card the key does nothing")
	Binds.bind("KeyN", "KeyJ")
	Binds.bind("KeyK", "KeyO")
	_pass(5.0)
	t.equal(_steps.line, "lamp", "a card")
	var letters: Array = _hud._guide.find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)
	t.check("J" in letters and "O" in letters and "N" not in letters, "it shows his keys: %s" % [letters])
	Binds.bind("KeyE", "KeyN")
	t.check(Guide.words("build").contains("N") and not Guide.words("build").contains("{"), "also in the text: %s" % Guide.words("build"))
	_key(KEY_O)
	t.equal([_steps.line, Options.opts.hints], ["", false], "do not show again")
	t.equal(Options._read(Options.OPTS_KEY, Options.OPTS).hints, false, "it is stored with the other settings")
	_pass(60.0)
	t.equal([_steps.line, _steps.seen("lamp")], ["", 0], "no card any more")
	var page := SettingsPage.new()
	(t as SceneTree).root.add_child(page)
	page.sync()
	t.equal(page._checks.hints.button_pressed, false, "the settings show it")
	page._checks.hints.button_pressed = true
	t.equal(Options.opts.hints, true, "and turn it on")
	page.free()
	Binds.reset()
	Options.store_opts()
	return true


func test_each_card_has_its_words_and_its_picture() -> bool:
	await _start()
	t.check(Guide.ready(), "data/ui/guide.webp")
	t.equal(Guide._sheet.get_size(), Vector2i(Guide.COLUMNS, 4) * Guide.CELL, "the size of the pictures")
	t.equal(Guide.CARDS.size(), Guide.COLUMNS * 4, "20 pictures: the sheet is full")
	var bytes := Guide._sheet.get_data()
	var colours := {}
	for i in range(0, bytes.size(), 3):
		colours[bytes[i] << 16 | bytes[i + 1] << 8 | bytes[i + 2]] = true
	t.check(colours.size() <= 64, "one palette of at most 64 colours: %d" % colours.size())
	var last := Guide._sheet.get_region(Rect2i(Vector2i(4, 3) * Guide.CELL, Guide.CELL)).get_data()
	var own := {}
	for i in range(0, last.size(), 3):
		own[last[i] << 16 | last[i + 1] << 8 | last[i + 2]] = true
	t.check(Guide.CARDS.keys()[-1] == "leave" and own.size() > 16, "the last cell is the picture of the body that stays: %d colours" % own.size())
	for id in Guide.CARDS:
		t.check(id in Guide.ORDER or Guide.CARDS[id].get("page", false), "%s can come" % id)
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		for id in Guide.CARDS:
			t.check(not Guide.words(id).contains("{"), "%s %s: %s" % [l[0], id, Guide.words(id)])
	I18n.language = "en"
	return true


## The page of the menu: all cards with the keys of now, and the switch.
func test_the_page_shows_all_cards() -> bool:
	await _start()
	Prefs.put(FirstSteps.STORE, JSON.stringify({"build": true}))
	var tree: SceneTree = t
	var page := GuidePage.new()
	tree.root.add_child(page)
	Binds.bind("KeyY", "KeyJ")
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		page.render()
		t.equal(page._buttons.keys(), Guide.CARDS.keys(), "all cards")
		for id in Guide.CARDS:
			page.choose(id)
			await tree.process_frame
			t.check(page._large.get_combined_minimum_size().y + page._large.position.y < page._switch.get_parent().position.y, "%s %s fits over the switch" % [l[0], id])
		t.check(page._switch.get_global_rect().position.x > page._grid.get_global_transform().origin.x + 4.0 * GuidePage.STEP.x, "%s: the switch stands beside the pictures" % l[0])
	page.choose("build")
	var letters: Array = page._large.find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)
	t.check("J" in letters, "the key of now: %s" % [letters])
	t.check(page._buttons.build.get_child_count() > page._buttons.map.get_child_count(), "a hook for what he did")
	page.choose("leave")
	letters = page._large.find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)
	t.check("Esc" in letters, "the key of the pause, which nobody can change: %s" % [letters])
	t.equal(page._buttons.leave.get_child_count(), page._buttons.map.get_child_count(), "no hook for a rule that he did not read")
	Prefs.put(FirstSteps.STORE, JSON.stringify({"build": true, "leave": true}))
	page.render()
	t.check(page._buttons.leave.get_child_count() > page._buttons.map.get_child_count(), "a hook when he read it")
	page._switch.button_pressed = false
	t.equal(Options.opts.hints, false, "the switch")
	page._switch.button_pressed = true
	Binds.reset()
	page.free()
	I18n.language = "en"
	return true


## The real HUD with all that it can show at the same time beside a card.
func test_no_card_lies_on_the_hud() -> bool:
	await _start()
	var tree: SceneTree = t
	var was := tree.root.size
	var hidden := 0
	for size in SIZES:
		tree.root.size = size
		await tree.process_frame
		var view: Vector2 = _hud.view_size()
		for scale: float in [1.0, 1.05, 1.3, 1.6]:
			_menu.hud_scale = scale
			_hud._fit()
			for l: Array in I18n.LANGS:
				I18n.language = l[0]
				for id in Guide.ORDER:
					var life: bool = Guide.CARDS[id].get("life", false)
					_hud._timers.clear()
					_hud._guide.show_card("")
					_hud._guide.step(1.0, view, [] as Array[Rect2], scale, true)
					_hud.purse(1200, 25)
					_hud._process(1.0)
					if not _hud.guide(id):
						hidden += 1
						t.check(scale > 1.5, "%s %s x%.2f %s has a place" % [size, l[0], scale, id])
						continue
					_hud._process(0.5)
					var card := (_hud._guide as Control).get_global_rect()
					var on: Array = _hud.areas(false).filter(func(p: Rect2) -> bool: return p.intersects(card))
					var mid := Rect2(view * Vector2(0.4, 0.0), view * Vector2(0.2, 1.0))
					if on or mid.intersects(card) or not Rect2(Vector2.ZERO, view).encloses(card):
						t.check(false, "%s %s x%.2f %s at %s lies on %s" % [size, l[0], scale, id, card, on])
					elif id == "build":
						t.check(true, "free")
	t.check(hidden == 0, "cards without a place: %d" % hidden)
	# a list of the missions comes at the left and one of the turrets at the right while a card shows
	tree.root.size = Vector2i(1920, 1080)
	_menu.hud_scale = 1.0
	await tree.process_frame
	_hud._fit()
	var side := Vector2(360, 350)
	var right := Rect2(1700, 500, 170, 90)
	var a := GuideCard.place(side, Vector2(1920, 1080), [] as Array[Rect2], 1.0)
	t.check(a.position.x > 1400.0 and a.size.x == 1.0, "at the right: %s" % a)
	var c := GuideCard.place(side, Vector2(1920, 1080), [right] as Array[Rect2], 1.0)
	t.check(c.position.x < 400.0 and c.size.x == 1.0, "else at the left: %s" % c)
	var d := GuideCard.place(side, Vector2(1920, 1080), [Rect2(1500, 352, 400, 440), Rect2(50, 270, 420, 760)] as Array[Rect2], 1.0)
	t.equal(d, Rect2(), "else it waits")
	tree.root.size = was
	I18n.language = "en"
	_steps.known = {}
	Prefs.put(FirstSteps.STORE, "")
	return true
