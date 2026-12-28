extends Node3D
## The people of the yard, their quests, the arms dealers (quests.js, shops.js, shopView.js). The server runs them: it writes the
## texts in the language of the player, checks each step, gives the rewards and sells. This page shows them and tells when the
## player uses the use key.

const HEAR := 45.0               ## m: a line in the yard
const VOTES := [KEY_7, KEY_8, KEY_9]
const CHOICES := [KEY_1, KEY_2, KEY_3]
const BLOW := 0.55               ## s between two blows on a door while the key is down
const BLOWS := 1.6               ## s: three of them

var persons: Dictionary[int, Person] = {}
var quests := Quests.new()
var shops := Shops.new()
var page: QuestPage
var shop_page: ShopPage
var things: QuestThings
var purse := {"money": 0, "own": 0, "gren": [0, 0, 0]}      ## the last `purse` of the server

var _world: World
var _net: Node
var _view := Actor.View.new()
var _open := false               ## the server sent its `welcome`
var _hold := 0.0                 ## s that the use key is down for `_hold_for`
var _hold_for := ""
var _reveal := 0.0               ## s: the hidden zombies have marks
var _real := RealClock.new()
var _end_in := 0.0               ## s to the end of a talk that the person ended


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	page = QuestPage.new(world)
	shop_page = ShopPage.new(world)
	things = QuestThings.new(world)
	for n: Node in [shops, page, shop_page, things]:
		add_child(n)
	shops.setup(world)
	page.answered.connect(_answer)
	page.typing.connect(func(on: bool) -> void: _world.player.active = not on)
	quests.came.connect(func(_q: Quests.Quest) -> void: _sound("light_click"))
	quests.went_on.connect(func(_q: Quests.Quest) -> void:
		_sound("ui_kill")
		_hold = 0.0)
	quests.told.connect(func(_q: Quests.Quest) -> void: _sound("ui_kill"))
	quests.changed.connect(_on_changed)
	quests.ended.connect(func(q: Quests.Quest) -> void: _sound("armor_pickup" if q.ok else "dry_fire"))
	quests.gone.connect(func(q: Quests.Quest) -> void:
		things.take("q%d" % q.id)
		page.drop_card(q.id)
		page.draw_vote(quests.voting()))
	quests.ticked.connect(_on_tick)
	shop_page.buys.connect(_buy)
	shop_page.takes.connect(take_gun)
	shop_page.closes.connect(_on_shop_closed)
	if _net:
		_net.event.connect(_on_event)
		_net.closed.connect(func(_reason: String) -> void: clear())
	var players := world.module(&"players")
	if players:
		players.died.connect(func(_by: int, _w: int, _s: float) -> void: shop_page.close())
	var menu := world.module(&"menu")
	if menu and menu.has_signal("language_changed"):
		menu.language_changed.connect(_on_language)
		menu.options_changed.connect(page.fit)
	if world.has_signal(&"built"):
		world.built.connect(func() -> void:
			shops.load_models()
			things.load_models())


func _sound(title: String, at: Variant = null) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at)



func _note(parts: Array) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.note(parts)


func _me() -> int:
	return _net.my_id if _net else 0


func _lives() -> bool:
	var rules := _rules()
	if rules:
		return rules.alive
	return _net != null and _net.mode == "play" and _net.alive


## The rules of `weapons` on this page for a player without a server, else null: he has the dealers, but no people, no quests and no siege.
func _rules() -> Object:
	var weapons := _world.module(&"weapons")
	return weapons.get("local") if weapons else null


## They go in while a horde is at them, not at others far away.
func _hides() -> bool:
	var zombies := _world.module(&"zombies")
	return zombies != null and zombies.state.st == "wave" and zombies.here()


func _player_at(id: int) -> Vector3:
	if id == _me():
		return _world.player.position
	var players := _world.module(&"players")
	var p: RemotePlayer = players.get_player(id) if players else null
	return p.position if p else Vector3.INF


func _person_at(id: int) -> Vector3:
	return persons[id].position if persons.has(id) else Vector3.INF


func _car_at(c: int) -> Vector3:
	var vehicles := _world.module(&"vehicles")
	return vehicles.pose(c).origin if vehicles and vehicles.has_vehicle(c) else Vector3.INF


# ---------------------------------------------------------------- for the other modules

## The talk is open: the keys 1 to 3 belong to it.
func talking() -> bool:
	return not page.talk.is_empty()


func shop_open() -> bool:
	return shop_page.shop != null


## The places of the dealers for the map: [{x, z, name (Russian)}].
func shop_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in shops.list:
		out.append({"x": s.at.origin.x, "z": s.at.origin.z, "name": s.name})
	return out


## The calls for help and the goals of the quests for the maps.
func map_marks() -> Array[Dictionary]:
	return quests.calls()


func stats() -> Dictionary:
	return {"persons": persons.values().map(func(p: Person) -> Array: return [p.id, p.name, ZombieBrain.rounded(p.position), p.actor != null]), "quests": quests.list.values().map(func(q: Quests.Quest) -> Dictionary: return q.data),
		"talk": page.talk, "things": things.count(), "crates": quests.crates.size(), "purse": purse, "shops": shops.list.map(func(s: Shops.Shop) -> Array: return [s.id, s.built, ZombieBrain.rounded(s.counter), s.yaw]),
		"shop": shop_page.shop.id if shop_page.shop else "", "picked": shop_page.picked}


## The quest, the crate or the survivor that the use key is for, as Quests.usable; `with` = the names in its text.
func _find_use() -> Dictionary:
	var feet := _world.player.position
	var u := quests.usable(feet, _me(), _player_at)
	var folk := _world.module(&"folk")
	return folk.use_at(feet) if u.is_empty() and folk else u


## What the use key does here, before the doors: the quests, the crates, the survivors, the people, the dealers.
func usable(_from: Vector3, _to: Vector3) -> Dictionary:
	if not _lives() or _net.seated or shop_open():
		return {}
	if talking():
		return {"dist": 0.0, "use": end_talk}
	var feet := _world.player.position
	var u := _find_use()
	if u:
		var text := I18n.text(u.text, u.get("with", {}))
		if _hold_for == u.key and _hold > 0.0:
			text += " %d%%" % roundi(100.0 * _hold / u.hold)
		return {"dist": 0.0, "parts": [text], "text": text, "use": _press.bind(u)}
	var person := _near_person()
	if person:
		var text := I18n.text("talk.start", {"name": person.name})
		return {"dist": 0.0, "parts": [text], "text": text, "use": start_talk.bind(person.id)}
	var s := shops.at(feet)
	if s and Shops.faces(s, _world.player.camera.global_position, _world.player.yaw):
		return {"dist": 0.0, "parts": [&"shop"], "text": I18n.text("shop.hint", {"name": I18n.named(s.name)}), "use": open_shop.bind(s)}
	return {}


func _press(u: Dictionary) -> void:
	if u.hold > 0.0:
		_hold = 0.0
		_hold_for = u.key
	else:
		_do(u)


func _do(u: Dictionary) -> void:
	_net.send(u.event)
	if u.has("sound"):
		_sound(u.sound)


# ---------------------------------------------------------------- the talk

func _near_person() -> Person:
	if _hides():
		return null
	var feet := _world.player.position
	var best: Person = null
	var least := Quests.TALK
	for id in persons:
		var p := persons[id].position
		var d := Vector2(p.x - feet.x, p.z - feet.z).length()
		if d < least and absf(p.y - feet.y) < 1.5:
			best = persons[id]
			least = d
	return best


func start_talk(id: int) -> void:
	page.open_talk(id)
	_end_in = 0.0
	_net.send({"t": "talk", "npc": id})
	_draw_talk()


func _draw_talk() -> void:
	var p: Person = persons.get(page.talk.npc)
	page.draw_talk(p.name if p else "", p.role if p else "")


## The answer of the player: {choice} or {text}.
func _answer(body: Dictionary) -> void:
	if page.talk.is_empty() or page.talk.wait:
		return
	page.talk.wait = true
	page.talk.choices = []
	_net.send({"t": "talk", "npc": page.talk.npc}.merged(body))
	_draw_talk()


func end_talk(tell := true) -> void:
	if page.talk.is_empty():
		return
	if tell:
		_net.send({"t": "bye", "npc": page.talk.npc})
	page.end_talk()


func _on_talk(ev: Dictionary) -> void:
	if page.talk.is_empty() or page.talk.npc != int(ev.npc):
		return
	page.talk.wait = bool(ev.get("wait", false))
	page.talk.choices = ev.choices if ev.get("choices") is Array else []
	if not page.talk.wait:
		page.talk.text = str(ev.text)
		page.talk.shown = 0.0
	_draw_talk()
	if ev.get("end", false):
		_end_in = 1.5 + str(ev.text).length() * 0.045


## Before the keys of the game: the talk takes the digits, Enter and what the player types.
func _input(event: InputEvent) -> void:
	if not _open or not event is InputEventKey or shop_open():
		return
	var key: Key = event.physical_keycode
	if page.is_typing():
		if event.pressed and key == KEY_ESCAPE:
			page.stop_typing()
			get_viewport().set_input_as_handled()
		return
	if not event.pressed or event.echo or not _world.player.active:
		return
	if talking():
		var i := CHOICES.find(key)
		if i >= 0:
			if i < page.talk.choices.size():
				_answer({"choice": i})
			get_viewport().set_input_as_handled()
			return
		if key in [KEY_ENTER, KEY_KP_ENTER] and not page.talk.wait:
			page.start_typing()
			get_viewport().set_input_as_handled()
			return
	var poll := quests.voting()
	var v := VOTES.find(key)
	if v >= 0 and poll and v < poll.step.options.size():
		_net.send({"t": "vote", "q": poll.id, "o": v})
		poll.voted = v
		page.draw_vote(poll)
		get_viewport().set_input_as_handled()
	elif event.is_action(&"take_part"):
		var event_quest := quests.open_event()
		if event_quest:
			_net.send({"t": "qjoin", "id": event_quest.id})
		else:                                   # he takes part: the same key leaves
			event_quest = quests.open_event(true)
			if event_quest:
				_net.send({"t": "qleave", "id": event_quest.id})


# ---------------------------------------------------------------- the quests

func _carries(q: Quests.Quest) -> String:
	var carrier: int = int(q.step.carrier) if q.step.get("carrier") != null else 0
	if carrier == 0:
		return ""
	var players := _world.module(&"players")
	return I18n.text("quest.you") if carrier == _me() else I18n.text("quest.other", {"name": players.name_of(carrier) if players else str(carrier)})


func _on_changed(q: Quests.Quest) -> void:
	var kind := q.thing()
	things.put("q%d" % q.id, kind, Quests.point(q.step.thing if q.step.get("thing") != null else q.step.get("p")), q.id)
	page.draw_card(q, _carries(q))
	page.draw_vote(quests.voting())


func _on_tick(q: Quests.Quest) -> void:
	page.tick(q)
	if q.step.get("type") == "defuse":
		_sound("c4_beep", Quests.point(q.step.p))
		things.blink("q%d" % q.id)


func _on_language() -> void:
	for id in quests.list:
		page.draw_card(quests.list[id], _carries(quests.list[id]))
	page.draw_vote(quests.voting())
	if talking():
		_draw_talk()
	shop_page.draw()


# ---------------------------------------------------------------- the dealers

func open_shop(s: Shops.Shop) -> void:
	_read_kit()
	shop_page.open(s)
	var menu := _world.module(&"menu")
	if menu and menu.has_method("take_mouse"):
		menu.take_mouse(self)
	else:
		_world.player.active = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sound("ui_click")


func _on_shop_closed() -> void:
	var menu := _world.module(&"menu")
	if menu and menu.has_method("give_back"):
		menu.give_back(self)
	else:
		_world.player.active = _lives()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _read_kit() -> void:
	var weapons := _world.module(&"weapons")
	shop_page.purse = purse
	shop_page.armor = float(weapons.armor) if weapons else 0.0
	shop_page.kit = weapons.kit.k if weapons else _net.kit.get("k", []) if _net else []
	shop_page.in_hand = _net.weapon if _net else 255


func _buy(id: String) -> void:
	if not Shops.stop(id, purse, shop_page.armor).is_empty():
		return
	var ev := {"t": "buy", "s": shop_page.shop.index, "i": id}
	var rules := _rules()
	if rules:
		rules.send(ev)
		_on_purse(rules.purse.merged({"why": "buy"}))
	else:
		_net.send(ev)


## The bought gun goes into the kit: the pistol slot, or the main slot that is in the hand.
func take_gun(w: int) -> void:
	var weapons := _world.module(&"weapons")
	if weapons:
		var kit: Dictionary = weapons.kit.duplicate(true)
		kit.k[2 if Guns.list[w].cls == "pistol" else 1 if int(kit.k[1]) == _net.weapon else 0] = w
		weapons.set_kit(kit)
		weapons.flush_kit()
		weapons.select(w)
	_sound("weapon_pickup")
	_read_kit()
	shop_page.draw()


func _on_purse(ev: Dictionary) -> void:
	var fresh := Shops.bought(int(purse.own), int(ev.own))
	purse = {"money": int(ev.money), "own": int(ev.own), "gren": ev.gren}
	if not shop_open():
		return
	_read_kit()
	if ev.get("why", "") == "buy" and fresh >= 0:
		# the module `weapons` hears of the new gun by the same event, maybe after this one
		take_gun.call_deferred(fresh)
	else:
		shop_page.draw.call_deferred()


# ---------------------------------------------------------------- the server

func _set_people(list: Array) -> void:
	for e: Dictionary in list:
		var old: Person = persons.get(int(e.id))
		if old:
			old.rename(e)
		else:
			persons[int(e.id)] = Person.new(e)
	if talking():
		_draw_talk()


func _put_crate(ev: Dictionary) -> void:
	var id := int(ev.id)
	quests.crates[id] = Quests.point(ev.p)
	things.put("c%d" % id, "crate", quests.crates[id], id)


func _on_event(ev: Dictionary) -> void:
	quests.step(_real.step())      # the time before this event does not count for what it brings
	match ev.t:
		"welcome":
			clear()
			_open = true
			_set_people(ev.get("npcs", []))
			for q: Dictionary in ev.get("quests", []):
				quests.take(q)
			for c: Dictionary in ev.get("crates", []):
				_put_crate(c)
		"npcs":
			_set_people(ev.npcs)
		"quest":
			quests.take(ev.q)
		"qend":
			quests.end(ev)
		"talk":
			_on_talk(ev)
		"say":
			var p: Person = persons.get(int(ev.npc)) if ev.get("npc") != null else null
			var radio: bool = ev.get("radio", false)
			var folk := _world.module(&"folk")
			var survivor: String = folk.name_of(int(ev.f)) if folk and ev.get("f") != null else ""
			var audio := _world.module(&"audio")
			if radio or p == null or p.position.distance_to(_view.eye) < HEAR:
				page.show_line(survivor if survivor else p.name if p else I18n.text("radio"), str(ev.text), radio)
				_sound("cloth" if not radio else "call_radio" if audio and audio.has("call_radio") else "light_click", null if radio or p == null else p.position)
		"news":
			if ev.get("items"):
				page.show_news(str(ev.title), ev.items)
		"crate":
			_put_crate(ev)
		"crateoff":
			var id := int(ev.id)
			if quests.crates.has(id):
				_sound("door_creak", quests.crates[id])
				quests.crates.erase(id)
				things.take("c%d" % id)
			if ev.get("by") != null and int(ev.by) == _me():
				_note([&"vest", &"check", I18n.text("crate.taken")])
		"reveal":
			_reveal = ev.left
			_note([&"eye", PeopleUi.clock(ev.left), I18n.text("reveal")])
		"fury":
			_note([&"fire", PeopleUi.clock(ev.left), I18n.text("fury")])
		"purse":
			_on_purse(ev)
		"nobuy":
			_note([{"icon": "money", "cls": "ban"}])
			shop_page.refuse(str(ev.why))
			_sound("shop_no")


func clear() -> void:
	_open = false
	_reveal = 0.0
	_hold_for = ""
	shop_page.close()
	for id in persons:
		persons[id].leave()
	persons.clear()
	quests.clear()
	things.clear()
	page.clear()


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or shops.list.is_empty():
		return
	_view.eye = camera.global_position
	_view.planes = camera.get_frustum()
	var players := _world.module(&"players")
	shops.step(delta, _view, players)
	if not _open:
		return
	var feet := _world.player.position
	var away := _hides()
	for id in persons:
		persons[id].step(delta, _world, players, _view, feet, away)
	quests.step(_real.step())
	_step_hold(delta)
	if talking():
		var at := _person_at(page.talk.npc)
		if not _lives() or away or not at.is_finite() or Vector2(at.x - feet.x, at.z - feet.z).length() > Quests.TALK + 1.2:
			end_talk()
		elif _end_in > 0.0:
			_end_in -= delta
			if _end_in <= 0.0:
				end_talk(false)
	_reveal = maxf(0.0, _reveal - delta)
	page.show_marks(_marks())
	var menu := _world.module(&"menu")
	page.step(delta, not shop_open() and (menu == null or menu.open_page == ""))


## The use key held at a hidden thing, a bomb, a door or a wounded survivor.
func _step_hold(delta: float) -> void:
	if _hold_for.is_empty():
		return
	var u := _find_use() if _lives() else {}
	if u.get("key", "") != _hold_for or not (Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)):
		_hold = 0.0
		_hold_for = ""
		return
	if u.has("knock") and _hold < BLOWS and floori(_hold / BLOW) != floori((_hold + delta) / BLOW):
		var audio := _world.module(&"audio")
		if audio:
			audio.play("hit_wood", u.knock, 1.4)
	_hold += delta
	if _hold >= u.hold:
		_hold = 0.0
		_hold_for = ""
		_do(u)


func _marks() -> Array[Array]:
	var out: Array[Array] = []
	if not _lives():
		return out
	for id in quests.list:
		var at := quests.mark(quests.list[id], _me(), _player_at, _person_at, _car_at)
		if at.is_finite():
			out.append([at, PeopleUi.BRASS])
	var zombies := _world.module(&"zombies")
	if _reveal > 0.0 and zombies:
		for at: Vector3 in zombies.lurkers():
			out.append([at + Vector3(0, 0.9, 0), Color("d8492e")])
	var folk := _world.module(&"folk")
	if folk:
		for at: Vector3 in folk.wounded():
			out.append([at + Vector3(0, 0.9, 0), Color("d8492e")])
	return out
