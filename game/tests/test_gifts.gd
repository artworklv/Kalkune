extends RefCounted
## What a free sector gives (#112): the dealers and the crates of the strongpoints, the choice of the place after a death, the card of the map.

const Ground := preload("res://tests/front_ground.gd")
const Base := preload("res://tests/test_people.gd")

class Works extends Node:
	var on := false
	var models: Sacks
	var asked := 0

	func sacks() -> Sacks:
		return models

	func load_models() -> void:
		asked += 1

var t: Object
var _base: Object
var _world: World
var _people: Node
var _sectors: Sectors
var _works := Works.new()


func _start() -> void:
	if _base:
		return
	_base = Base.new()
	_base.t = t
	await _base._start()
	_world = _base._world
	_people = _base._people
	_sectors = Sectors.new()
	_sectors.clock = func() -> int: return Ground.clock
	_world.modules[&"sectors"] = _sectors
	_world.modules[&"works"] = _works
	_world.add_child(_works)
	_world.add_child(_sectors)
	_base._net.event.connect(_sectors.take)      # after `people`, as in the game


## The sector `manor` has its strongpoint at (−12, 0, 0), `sidings` its dealer at (0, 0, 20).
func _join(more := {}, gifts := true) -> void:
	var ev := Ground.welcome()
	for s: Dictionary in ev.sectors.list:
		if s.id == "manor":
			s.sp = {"p": [-12.0, 0.0, 0.0], "yaw": 0.5}
		elif s.id == "home":      # its real place is over the ground of other suites
			s.sp = {"p": [9000.0, 0.0, 0.0], "yaw": 0.0}
	if gifts:
		ev.dealers = [{"s": 3, "sec": "sidings", "p": [0.0, 0.0, 20.0], "yaw": 0.0, "open": false}, {"s": 4, "sec": "martas", "p": [-1410.0, 0.0, -1461.0], "yaw": 1.0, "open": false}]
	_base._welcome(ev.merged(more, true))
	await _base._frames(2)


func _pass(seconds: float) -> void:
	for i in int(seconds * 20.0):
		_people._process(0.05)


func _look_at(from: Vector3, to: Vector3) -> void:
	_world.player.position = from
	_world.player.camera.look_at_from_position(from + Vector3(0, 1.6, 0), to + Vector3(0, 1.0, 0))


func test_a_dealer_comes_and_leaves() -> bool:
	await _start()
	await _join()
	var shops: Shops = _people.shops
	t.equal([shops.list.size(), shops.list[3].index, shops.list[3].open], [5, 3, false], "the yard has 3 dealers, the sectors 2")
	t.equal(_people.shop_places().size(), 3, "the map shows only who is there")
	_look_at(Vector3(0, 0, 8), Vector3(0, 0, 20))
	_pass(3.0)
	t.check(not shops.list[3].built, "no tent before the server says it")
	_base._tell({"t": "dealer", "s": 3, "open": true})
	_pass(3.0)
	t.check(not shops.list[3].built, "it does not grow before the eyes of a player")
	_look_at(Vector3(0, 0, 8), Vector3(0, 0, 0))
	_pass(2.0)
	var s := shops.list[3]
	t.check(s.built and s.tent.is_inside_tree() and absf(s.at.origin.y) < 0.01, "it is there when he looks away")
	t.equal(_people.shop_places()[-1].title, "Railway sidings", "the map has him under the name of the sector")
	t.check(not s.racks.is_empty() and s.racks.all(func(r: Node3D) -> bool: return r.visible), "his guns hang on the rack")
	_look_at(Vector3(Shops.GOODS + 40.0, 0, 8), Vector3.ZERO)
	_pass(0.1)
	t.check(not s.racks.any(func(r: Node3D) -> bool: return r.visible), "from afar nobody sees them")
	var site: Object = _world.site
	_world.site = Site.new()
	_world.site.set_sight(true)
	_pass(0.1)
	t.check(s.racks.all(func(r: Node3D) -> bool: return r.visible), "a sight or the binoculars show them from afar")
	_world.site.free()
	_world.site = site
	_look_at(s.counter, s.counter + Vector3(0, 0, 2))
	_pass(0.1)
	t.check(s.racks.all(func(r: Node3D) -> bool: return r.visible), "and near they are there again")
	_world.player.yaw = s.yaw + PI
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), "arms dealer: Railway sidings", "the counter")
	_people.open_shop(s)
	_people.purse = {"money": 5000, "own": 0, "gren": [0, 0, 0], "flares": 0}
	_people._read_kit()
	_people._buy("f1")
	t.equal(_base._net.sent[-1], {"t": "buy", "s": 3, "i": "f1"}, "the number of the server goes with the purchase")
	_base._tell({"t": "dealer", "s": 3, "open": false})
	t.check(not _people.shop_open() and shops.at(s.counter) == null, "an attack comes: he sells nothing, the goods close")
	t.equal(_people.shop_places().size(), 3, "the mark is gone")
	_look_at(Vector3(0, 0, 8), Vector3(0, 0, 20))
	_pass(3.0)
	t.check(s.built, "he packs while somebody looks")
	_pass(Shops.PATIENCE)
	t.check(not s.built and s.tent == null and s.dealer == null, "after a while the tent is gone")
	# a new link has the state of the server, and no tent stays behind
	_base._tell({"t": "dealer", "s": 3, "open": true})
	_look_at(Vector3(0, 0, 8), Vector3(0, 0, 0))
	_pass(2.0)
	await _join({}, false)
	t.equal([shops.list.size(), _people.shop_places().size()], [3, 3], "a server without gifts has only the yard")
	await _base._frames(2)
	t.equal(shops.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("shop_sector")).size(), 0, "no tent of the old link")
	return true


func test_the_crate_of_a_strongpoint() -> bool:
	await _start()
	_works.models = null
	await _join({"crates": [{"id": 70, "p": [-12, 0, 0]}, {"id": 5, "p": [9, 0, 0]}]})
	var all: Supplies = _people.supplies
	_look_at(Vector3(-12, 0, 6), Vector3(-12, 0, 0))
	_pass(1.0)
	t.check(_works.asked > 0 and all.stats().is_empty(), "it asks for the model")
	t.equal(_people.things.count(), 1, "the crate of a mission is a thing as before")
	_works.models = await Sacks.open(t as SceneTree)
	_pass(1.0)
	t.equal(all.stats(), [["manor", "full", 0, true]], "the crate is full")
	var shut_boards := all.boxes.manor.node.multimesh.instance_count
	_look_at(Vector3(-12.5, 0, 0.8), Vector3(-12, 0, 0))
	var u: Dictionary = _people.usable(Vector3.ZERO, Vector3.ZERO)
	t.equal(u.text, "Open the crate", "the use key opens it")
	u.use.call()
	t.equal(_base._net.sent[-1], {"t": "crateuse", "id": 70}, "the server hears it")
	_base._tell({"t": "crateoff", "id": 70, "by": 1})
	_pass(1.0)
	t.check(all.stats()[0].slice(0, 2) == ["manor", "empty"] and all.stats()[0][2] in [599, 600], "empty, full again in 10 min: %s" % [all.stats()])
	t.equal(all.boxes.manor.lid, 1.0, "the lid is open")
	u = _people.usable(Vector3.ZERO, Vector3.ZERO)
	t.equal([u.text, u.dead, u.has("use")], ["Empty. It fills again", true, false], "a hint without a key")
	_base._tell({"t": "crate", "id": 71, "p": [-12, 0, 0]})
	_pass(1.0)
	t.equal([all.stats(), all.boxes.manor.lid], [[["manor", "full", 0, true]], 0.0], "it is full again, and shut")
	# the server takes it away a moment before it tells of the attack
	_base._tell({"t": "crateoff", "id": 71, "by": 0})
	_pass(1.0)
	t.equal([all.stats()[0][1], all.boxes.manor.lid], ["shut", 0.0], "an attack: locked")
	t.check(all.boxes.manor.node.multimesh.instance_count < shut_boards, "without its cross")
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).text, "Locked until the sector is free", "it says why")
	# a late page: the sector is free, and the server has no crate for it
	await _join()
	_pass(1.0)
	t.equal(all.stats(), [["manor", "empty", 0, true]], "somebody used it before this page came")
	await _join({"crates": [{"id": 72, "p": [-12, 0, 0]}]}, false)
	_pass(1.0)
	t.equal([all.stats(), _people.things.count()], [[], 1], "an older server: nothing stands at the strongpoints")
	return true


func test_the_crate_costs_no_pipeline() -> bool:
	await _start()
	var sacks: Sacks = await Sacks.open(t as SceneTree)
	_works.models = sacks
	await _join({"crates": [{"id": 70, "p": [-12, 0, 0]}]})
	_look_at(Vector3(-12, 0, 6), Vector3(-12, 0, 0))
	_pass(1.0)
	var many: MultiMesh = _people.supplies.boxes.manor.node.multimesh
	t.equal(many.mesh.surface_get_material(0), sacks.near_material, "the material of the walls")
	t.equal([many.mesh.surface_get_format(0), many.use_custom_data, many.use_colors], [sacks.sack(0, 0).surface_get_format(0), true, false], "and their vertex form")
	return true


## `next` of the server: a place in the yard, or in the sector `sec`.
func _next(sec: String, choice := true) -> Dictionary:
	var ev := {"t": "next", "p": [0, 0, 0], "yaw": 0.0}
	if sec:
		ev.sec = sec
	if choice:
		ev.choice = true
	return ev


func test_the_yard_or_the_front() -> bool:
	var was := Prefs.text(ComeBack.KEY)
	Prefs.put(ComeBack.KEY, "")
	var b := ComeBack.new()
	t.equal([b.take(_next("", false), true), b.offers, b.home], [{}, false, true], "no place at the front: nothing to choose")
	b.clear()
	t.equal(b.take(_next("manor"), true), {"t": "respawn", "home": true}, "a new player comes back in the yard")
	t.equal([b.offers, b.home, b.front, b.fits()], [true, true, "manor", false], "the camera waits for the answer")
	t.equal([b.take(_next(""), true), b.home, b.fits()], [{}, true, true], "the yard")
	t.equal(b.choose(false), {"t": "respawn", "home": false}, "he takes the front")
	t.equal(b.choose(false), {}, "the same wish again says nothing")
	t.equal(b.choose(true), {"t": "respawn", "home": true}, "and the yard, before the first answer came")
	b.take(_next("manor"), true)
	t.equal([b.home, b.fits()], [true, false], "an old answer changes nothing")
	b.take(_next(""), true)
	t.equal([b.home, b.fits()], [true, true], "the last wish counts")
	b.choose(false)
	b.take(_next("manor"), true)
	b.clear()
	t.equal([b.take(_next("strad"), true), b.home, b.front], [{}, false, "strad"], "the next death: the page knows his wish")
	b.take(_next("", false), true)
	t.equal([b.offers, b.home], [false, true], "an attack took the place away: the yard")
	Prefs.put(ComeBack.KEY, "")
	b.clear()
	t.equal([b.take(_next("strad"), false), b.home], [{}, false], "who was here before comes back at the front")
	t.equal(b.take({"t": "next", "p": [0, 0, 0], "yaw": 0.0}, false), {}, "a server without this choice")
	t.check(not b.offers, "shows no cards")
	Prefs.put(ComeBack.KEY, was)
	return true


func test_the_camera_turns_to_the_other_place() -> bool:
	var f := DeathFlight.new(Vector3(0, 1.6, 0), 0.0, 0.0, 6.0, NAN)
	f.aim(Vector3(300, 0, 0), 0.0)
	var was := Vector3.INF
	var most := 0.0
	for i in 501:
		var s := i / 100.0
		if i == 330:
			f.aim(Vector3(0, 0, 300), 1.0)
		f.at(s)
		if was.is_finite():
			most = maxf(most, f.position.distance_to(was))
		was = f.position
	t.check(was.distance_to(Vector3(0, DeathFlight.EYE, 300)) < 0.1 and absf(f.yaw - 1.0) < 0.01, "it ends in the eyes at the new place: %s" % was)
	t.check(most < 11.0, "without a jump: at most %.1f m in 10 ms" % most)
	return true


func test_the_cards_of_the_two_places() -> bool:
	var c := BackCards.new()
	(t as SceneTree).root.add_child(c)
	c.show_choice(["Yard", "Kalkūni manor"], ["340 m", "120 m"], ["A", "D"], true, false)
	t.equal([c.words, c.home, c._keys.size()], [["Yard", "340 m", "Kalkūni manor", "120 m"], true, 2], "both places with their keys")
	c.show_choice(["Yard", "Kalkūni manor"], ["340 m", "120 m"], ["A", "D"], false, true)
	t.equal([c.home, c.final, c._keys.size()], [false, true, 0], "too late: no keys")
	c.hide_choice()
	t.check(not c.visible, "gone")
	c.free()
	return true


func test_the_card_of_the_map_and_the_lookout() -> bool:
	var s := Ground.open()
	var words := func(id: String) -> Array: return FrontCard.content(s, s.row(id), Vector2.ZERO).map(func(r: Array) -> String: return r[0])
	t.check("Gives: a car" in words.call("brick") and not "You can come back to life here" in words.call("home"), "a server without gifts: the old line")
	var ev := Ground.welcome()
	ev.dealers = []
	s.take(ev)
	t.check(["A crate with health and a vest", "You can come back to life here", "A car"].all(func(w: String) -> bool: return w in words.call("brick")) and not "When it is free:" in words.call("brick"), "a free sector: %s" % [words.call("brick")])
	t.check("When it is free:" in words.call("sidings") and "An arms dealer" in words.call("sidings"), "a held one says what it would give")
	var near := s.row("tower").near[0]
	Ground.row(s, near, "threatened", {"left": 120})
	t.check("The lookout on the water tower saw them early" in words.call(near), "the neighbour of the tower")
	var seen := s.watch.look(s, Ground.at(s, near))
	t.equal([seen.kind, seen.left, seen.lookout], ["warn", 120, true], "the time of the server and the reason")
	t.check(I18n.text("war.lookout") in SectorHud._parts(seen), "the HUD says it")
	Ground.row(s, "tower", "held")
	t.check(not s.looked_out(s.row(near)), "nobody looks out of a lost tower")
	s.free()
	return true
