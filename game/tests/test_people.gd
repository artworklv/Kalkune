extends RefCounted
## The people, the quests and the dealers against recorded events of the server: a talk, a delivery from its start to its reward,
## a search with the held key, a vote, a crate, the rules of the shop, a purchase.

const FRAME := 1.0 / 60.0

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var my_id := 1
	var mode := "play"
	var alive := true
	var seated := false
	var weapon := 1
	var kit := {"k": [1, 2, 0, 3, 4], "m": []}
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

## The module `weapons` for the kit.
class Weapons extends Node:
	var armor := 0.0
	var kit := {"k": [1, 2, 0, 3, 4], "m": []}
	var selected := -1
	var flushed := false

	func set_kit(next: Dictionary) -> void:
		kit = next

	func flush_kit() -> void:
		flushed = true

	func select(w: int) -> void:
		selected = w

var t: Object
var _world: World
var _people: Node
var _net: Net
var _weapons: Weapons


func _start() -> void:
	if _world:
		return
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
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(600, 1, 600)
	shape.position.y = -0.5
	ground.add_child(shape)
	_world.add_child(ground)
	_net = Net.new()
	_weapons = Weapons.new()
	for row: Array in [[&"net", _net], [&"weapons", _weapons]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_people = load("res://people/people.gd").new()
	_world.modules[&"people"] = _people
	_world.add_child(_people)
	_people.setup(_world)
	await _people.shops.load_models()
	await _people.things.load_models()
	await tree.physics_frame
	await tree.physics_frame


## As the server sends it: all numbers are floats.
func _tell(ev: Dictionary) -> void:
	_net.event.emit(JSON.parse_string(JSON.stringify(ev)))


func _welcome(more := {}) -> void:
	_net.sent.clear()
	_net.alive = true
	_world.player.position = Vector3(0, 0, 0)
	_world.player.yaw = 0.0
	_tell({"t": "welcome", "id": 1, "npcs": [{"id": 1, "name": "Zinaida Petrovna", "role": "the eyes of house 16", "look": 5, "p": [0, 0, -3], "yaw": 3.0},
		{"id": 2, "name": "Valera", "role": "the mechanic", "look": 4, "p": [30, 0, 0], "yaw": 0.0}], "quests": [], "crates": []}.merged(more, true))


func _frames(n := 2) -> void:
	for i in n:
		await (t as SceneTree).process_frame


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _use() -> void:
	var u: Dictionary = _people.usable(Vector3.ZERO, Vector3.FORWARD)
	if u.get("use") is Callable:
		u.use.call()


func _quest(step: Dictionary, more := {}) -> Dictionary:
	return {"t": "quest", "q": {"id": 7, "kind": "job", "title": "The parcel", "text": "Bring it to the mechanic", "by": 1, "all": false, "mine": true, "step": step, "at": 0, "n": 2, "reward": "a vest"}.merged(more, true)}


func test_a_talk() -> bool:
	await _start()
	_welcome()
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("talk.start", {"name": "Zinaida Petrovna"}), "the person before the player")
	_use()
	t.equal(_net.sent, [{"t": "talk", "npc": 1}] as Array[Dictionary], "the use key starts the talk")
	_tell({"t": "talk", "npc": 1, "text": "", "choices": [], "mood": 0, "wait": true, "end": false})
	_key(KEY_1)
	t.equal(_net.sent.size(), 1, "no answer while she thinks")
	_tell({"t": "talk", "npc": 1, "text": "Sit down, dear. [b]Not[/b] bold.", "choices": ["I will do it", "What is new?"], "mood": 0, "wait": false, "end": false})
	await _frames(3)
	_people.page.talk.shown = 999.0
	await _frames(2)
	t.equal(_people.page._line.text, "Sit down, dear. [b]Not[/b] bold.", "the text of the server is plain text")
	_key(KEY_3)
	t.equal(_net.sent.size(), 1, "there is no third answer")
	_key(KEY_1)
	t.equal(_net.sent[-1], {"t": "talk", "npc": 1, "choice": 0}, "key 1 = the first answer")
	_tell({"t": "talk", "npc": 1, "text": "Good.", "choices": [], "mood": 1, "wait": false, "end": false})
	_key(KEY_ENTER)
	t.check(_people.page.is_typing() and not _world.player.active, "Enter: own words, the player stands still")
	_people.page._input.text = "  How is the pond? "
	_people._set_people([{"id": 1, "name": "Zinaida Petrovna", "role": "pensioner"}])       # news of the people draw the talk again
	t.check(_people.page.is_typing() and _people.page._input.has_focus() and _people.page._input.text == "  How is the pond? ", "his words stay")
	_people.page._input.text_submitted.emit(_people.page._input.text)
	t.equal(_net.sent[-1], {"t": "talk", "npc": 1, "text": "How is the pond?"}, "his words go to the server")
	t.check(_world.player.active, "then he can walk again")
	_world.player.position = Vector3(0, 0, 6)
	await _frames(2)
	t.check(not _people.talking() and _net.sent[-1] == {"t": "bye", "npc": 1}, "who goes away ends the talk")
	return true


func test_a_delivery() -> bool:
	await _start()
	_welcome()
	_world.player.position = Vector3(10, 0, 0)
	_tell(_quest({"type": "bring", "text": "Take the parcel", "p": [10, 0, -1], "carrier": 0, "left": 90}))
	var q: Quests.Quest = _people.quests.list[7]
	t.check(q.thing() == "bring" and _people.things.count() == 1, "the parcel lies there")
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.take"), "the use key takes it")
	_use()
	t.equal(_net.sent[-1], {"t": "use", "q": 7}, "… and tells the server")
	_tell(_quest({"type": "bring", "text": "To Valera", "p": [30, 0, 0], "npc": 2, "carrier": 1, "left": 60}, {"at": 1}))
	t.equal(_people.things.count(), 0, "he carries it: nothing lies there")
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO), {}, "not here")
	t.equal(_people.quests.mark(q, 1, _people._player_at, _people._person_at, _people._car_at), Vector3(30, 1.4, 0), "the mark stands at the goal")
	await _frames(2)
	_world.player.position = Vector3(28, 0, 0)
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.give"), "he hands it over")
	_people.quests.step(1.5)
	t.check(q.left < 58.6, "the time of the step runs")
	_tell({"t": "qend", "id": 7, "ok": true, "text": "Valera is glad.", "reward": "a vest"})
	t.check(q.over > 0.0 and q.ok and q.reward == "a vest", "the reward")
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("talk.start", {"name": "Valera"}), "the quest is over")
	_people.quests.step(Quests.END + 0.1)
	t.check(_people.quests.list.is_empty() and _people.page._card_of.is_empty(), "its card goes")
	return true


func test_steps() -> bool:
	await _start()
	_welcome()
	_world.player.position = Vector3(50, 0, 0)
	# a hidden thing: the use key held for a second
	_tell(_quest({"type": "find", "text": "Search", "p": [50, 0, 5], "r": 15, "thing": [51, 0, 0], "hold": 1, "have": 1, "need": 3}))
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.find"), "the hidden thing")
	_use()
	t.equal(_net.sent.size(), 0, "a tap does nothing")
	_world.player.keys[&"use"] = true
	_people._step_hold(0.6)
	t.check(str(_people.usable(Vector3.ZERO, Vector3.ZERO).text).ends_with("60%"), "the hint shows how far it is")
	_people._step_hold(0.5)
	t.equal(_net.sent, [{"t": "use", "q": 7}] as Array[Dictionary], "a second later it is found")
	_world.player.keys.clear()
	# the suitcase in the hands of another
	_tell(_quest({"type": "tag", "text": "Get the suitcase", "p": [50, 0, 0], "carrier": 0}, {"at": 1}))
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.take"), "the suitcase")
	t.equal(_people.quests.usable(Vector3.ZERO, 1, func(_id: int) -> Vector3: return Vector3.INF), {}, "too far")
	_tell(_quest({"type": "tag", "text": "Get the suitcase", "p": [50, 0, 0], "carrier": 9}, {"at": 1}))
	t.equal(_people.quests.usable(Vector3(1, 0, 0), 1, func(_id: int) -> Vector3: return Vector3(2, 0, 0)).get("key"), "q7s", "he takes it from another player")
	# a vote and an event of all
	_tell(_quest({"type": "choose", "text": "What now?", "options": ["Tea", "War"], "have": 0, "need": 2, "left": 20}, {"at": 2}))
	_key(KEY_8)
	t.equal(_net.sent[-1], {"t": "vote", "q": 7, "o": 1}, "key 8 = the second option")
	_key(KEY_9)
	t.equal(_net.sent[-1].get("o"), 1, "there is no third option")
	_tell(_quest({"type": "reach", "text": "To the pond", "p": [0, 0, 80]}, {"id": 8, "all": true, "mine": false}))
	_key(KEY_J)
	t.equal(_net.sent[-1], {"t": "qjoin", "id": 8}, "key J takes part")
	_tell(_quest({"type": "reach", "text": "To the pond", "p": [0, 0, 80]}, {"id": 8, "all": true, "mine": true}))
	_key(KEY_J)
	t.equal(_net.sent[-1], {"t": "qleave", "id": 8}, "and leaves")
	_tell(_quest({"type": "reach", "text": "To the pond", "p": [0, 0, 80]}, {"id": 8, "all": true, "mine": false}))
	# a crate
	_tell({"t": "crate", "id": 3, "p": [51, 0, 1]})
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("crate.open"), "a crate")
	_use()
	t.equal(_net.sent[-1], {"t": "crateuse", "id": 3}, "the use key opens it")
	_tell({"t": "crateoff", "id": 3, "by": 1})
	t.check(_people.quests.crates.is_empty(), "it is gone")
	_net.closed.emit("")
	t.check(_people.persons.is_empty() and _people.quests.list.is_empty() and _people.things.count() == 0, "the end of the game clears all")
	return true


## The steps of the journeys (protocol 17): the story of the place, a door to knock on, a quiet way, people to take along, a car.
func test_a_journey() -> bool:
	await _start()
	_welcome()
	_world.player.position = Vector3(50, 0, 0)
	_tell(_quest({"type": "reach", "text": "To the mill", "p": [200, 0, 0], "quiet": 0.4}, {"kind": "silent"}))
	var q: Quests.Quest = _people.quests.list[7]
	t.equal(q.story, 0.0, "its first text is no news")
	_tell(_quest({"type": "knock", "text": "Knock", "p": [50, 0, 0.8], "hold": 3}, {"at": 1, "text": "The door is shut. Somebody breathes behind it."}))
	t.equal(q.story, Quests.STORY, "what they find there shows for some time")
	var u: Dictionary = _people.usable(Vector3.ZERO, Vector3.ZERO)
	t.equal(u.get("text"), I18n.text("quest.knock"), "the door")
	_use()
	_world.player.keys[&"use"] = true
	_people._step_hold(1.6)
	_people._step_hold(1.6)
	t.equal(_net.sent[-1], {"t": "use", "q": 7}, "3 s of knocks")
	_world.player.keys.clear()
	_tell(_quest({"type": "knock", "text": "The switch", "p": [50, 0, 0.8], "hold": 3}, {"at": 2, "kind": "signal"}))
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.use"), "a switch is no door")
	_tell(_quest({"type": "board", "text": "Take them along", "p": [60, 0, 0], "folk": [60001, 60002]}, {"at": 3, "kind": "evac"}))
	t.equal([_people.quests.leads(7), _people.quests.needs_bag(7)], [true, false], "they come along")
	t.equal(_people.quests.calls(), [{"kind": "sos", "x": 60.0, "z": 0.0, "name": "The parcel"}] as Array[Dictionary], "their mark on the map")
	_tell(_quest({"type": "away", "text": "Drive", "p": [90, 0, 0], "car": 2}, {"at": 4, "kind": "convoy"}))
	var car := func(c: int) -> Vector3: return Vector3(20, 0, 0) if c == 2 else Vector3.INF
	t.equal(_people.quests.mark(q, 1, _people._player_at, _people._person_at, car), Vector3(20, 1.8, 0), "the mark is over the car")
	_tell(_quest({"type": "find", "text": "The bag", "p": [50, 0, 0], "thing": [50, 0, 1]}, {"at": 5, "kind": "medicine"}))
	t.check(_people.quests.needs_bag(7), "the wounded wait for the bag")
	# a voice from the radio has no place in the yard
	_tell({"t": "say", "npc": 0, "text": "Is anybody there?", "radio": true})
	_net.closed.emit("")
	return true


func test_marks() -> bool:
	await _start()
	var camera := _world.player.camera
	camera.fov = 75.0
	camera.global_transform = Transform3D.IDENTITY
	var size := Vector2(1600, 900)
	t.check((QuestPage.pin(camera, Vector3(0, 0, -10), size)[0] as Vector2).distance_to(Vector2(800, 450)) < 0.1, "straight ahead = the middle")
	t.check(absf((QuestPage.pin(camera, Vector3(0, 2, -10), size)[0] as Vector2).y - camera.unproject_position(Vector3(0, 2, -10)).y / camera.get_viewport().get_visible_rect().size.y * 900.0) < 1.0, "as the camera projects")
	var right := QuestPage.pin(camera, Vector3(100, 0, -10), size)
	t.check(right[1] and right[0].x > 1500.0 and right[0].x < 1600.0, "outside: at the edge")
	var behind := QuestPage.pin(camera, Vector3(1, 0, 10), size)
	t.check(behind[1] and behind[0].y > 800.0, "behind: at the lower edge")
	return true


func test_shop() -> bool:
	await _start()
	_welcome()
	# prices and rules of the server (data/arsenal.json, src/game/shop.rs)
	t.equal([Shops.item("deagle").price, Shops.item("val").price, Shops.item("pkp").price, Shops.item("vest").price, Shops.item("f1").max], [800, 1900, 2600, 500, 4], "the prices")
	t.equal(Shops.goods("pistol") + Shops.goods("rifle"), ["deagle", "val", "m16"] as Array[String], "only guns with a price are for sale")
	var rich := {"money": 1000, "own": 0, "gren": [4, 1, 0]}
	t.equal([Shops.stop("deagle", rich, 0), Shops.stop("val", rich, 0), Shops.stop("f1", rich, 0), Shops.stop("rgd5", rich, 0), Shops.stop("vest", rich, 100), Shops.stop("vest", rich, 40)], ["", "money", "full", "", "full", ""], "what stops a purchase")
	t.equal(Shops.stop("deagle", {"money": 9999, "own": 1 << Guns.number("deagle"), "gren": [0, 0, 0]}, 0), "full", "a gun is bought once")
	await _frames(3)
	var s: Shops.Shop = _people.shops.list[0]
	t.check(_people.shops.list.all(func(x: Shops.Shop) -> bool: return x.built) and absf(s.at.origin.y) < 0.01, "three tents stand on the ground")
	_tell({"t": "purse", "money": 1000, "own": 0b10011000111111, "gren": [1, 1, 1], "gain": 0})
	_world.player.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	_world.player.position = s.counter
	_world.player.yaw = s.yaw + PI
	await _frames(1)
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("shop.hint", {"name": I18n.named("Гаражи")}), "the counter")
	_world.player.yaw = s.yaw
	_world.player.position = s.at * Vector3(0, 0, -2.2)
	_world.player.camera.global_position = _world.player.position + Vector3(0, 1.6, 0)
	t.check(not Shops.faces(s, _world.player.position, s.yaw), "not with the back to it")
	_world.player.yaw = s.yaw + PI
	_use()
	t.check(_people.shop_open() and not _world.player.active, "the use key opens the goods")
	_people.shop_page.pick("deagle")
	(_people.shop_page._card.find_child("buy", true, false) as Button).pressed.emit()
	t.equal(_net.sent[-1], {"t": "buy", "s": 0, "i": "deagle"}, "the purchase goes to the server")
	var w := Guns.number("deagle")
	_tell({"t": "purse", "money": 200, "own": 0b10011000111111 | 1 << w, "gren": [1, 1, 1], "gain": -800, "why": "buy"})
	await _frames(2)
	t.check(_weapons.selected == w and int(_weapons.kit.k[2]) == w and _weapons.flushed, "the pistol goes into its slot and into the hand")
	_people.shop_page.pick("m16")
	t.check((_people.shop_page._card.find_child("buy", true, false) as Button).disabled, "200 Ls are not enough for the next gun")
	_tell({"t": "nobuy", "i": "m16", "why": "far"})
	t.equal(_people.shop_page._why, "far", "the server refuses")
	var tree: SceneTree = t
	var was := tree.root.size
	for size: Vector2i in [Vector2i(700, 900), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = size
		for i in 3:
			await tree.process_frame
		var page: ShopPage = _people.shop_page
		var px := page._root.get_global_transform_with_canvas().get_scale().x * tree.root.get_screen_transform().get_scale().x
		t.check(22.0 * px >= 12.0, "a window of %s: the letters have %.1f px" % [size, 22.0 * px])
		t.check(page._goods.size.x <= page._scroll.size.x + 1.0 and page._paper.get_global_rect().end.x <= page._root.get_global_rect().end.x + 1.0, "all goods and the card are in it")
	tree.root.size = was
	await tree.process_frame
	_people.shop_page.close()
	t.check(not _people.shop_open() and _world.player.active, "he leaves")
	_world.queue_free()
	for i in 3:
		await (t as SceneTree).process_frame
	return true
