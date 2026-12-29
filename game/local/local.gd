extends Node3D
## One place of the front needs the players now (#163). The server sends `local` = {id, k, sec, p, cause, pay, n, road, waits, left, why, who}:
## k = rounds (a squad has one box left), convoy (a road block stops the supplies), group (a group of the horde comes near) or supply (car `c`
## with boxes on its roof drives to a squad); with `why` it is over. The page shows a small card for some seconds, a line on the radio, a mark on the maps, and the blocks on the roads. A player may
## ignore all of it: the card goes by itself and comes back only near the place.

const SHOWS := 25.0                ## s: the card after the news, and
const ENDS := 7.0                  ## … after the end
const NEAR := 80.0                 ## m from the place: the card stays
const WAITS := 40.0                ## s: an older line does not come any more
const LOOK := 0.25
const ICONS: Dictionary[String, StringName] = {"rounds": &"bullet1", "convoy": &"roadblock", "group": &"march", "supply": &"car"}
const CAUSES: Array[String] = ["cut", "fight", "block", "march", "road", "jam", "broken"]

class Event:
	extends RefCounted
	var id := 0
	var k := ""
	var sec := ""
	var at := Vector3.ZERO
	var cause := ""
	var pay := 0
	var n := 0                     ## the rounds of the squad, the zombies of the group
	var road: Array = []
	var waits: Array = []
	var c := -1                    ## the car of the supplies

var now: Event                     ## null = nothing
var card := {}                     ## what the card shows: {icon, title, text, more, mood}, {} = nothing
var blocks: Dictionary[String, RoadBlock] = {}      ## "a|b" -> the thing on the road

var _world: World
var _sectors: Sectors
var _left := 0.0                   ## s that the card still shows without the player near
var _heard: Dictionary[int, bool] = {}      ## the events with a line already: a new link says nothing again
var _line_in := 0.0                ## s that the line still waits for silence, 0 = there is none
var _look_in := 0.0
var _shown := {}


func setup(world: World) -> void:
	_world = world
	_sectors = world.module(&"sectors") as Sectors
	var net := world.module(&"net")
	if net and _sectors:
		net.event.connect(take)      # after `sectors`: its rows are new already


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_clear()
		"war":
			if ev.get("rows"):
				_clear()
		"fammo":
			if now and now.k == "rounds" and now.sec == ev.s:
				now.n = int(ev.n)
		"local":
			if ev.get("why"):
				_end(ev)
			elif ICONS.has(ev.k) and _sectors.rows.has(ev.sec):      # a newer server can have more of them
				_begin(ev)


func _begin(ev: Dictionary) -> void:
	var fresh := now == null or now.id != int(ev.id)
	var e := Event.new()
	e.id = int(ev.id)
	e.k = ev.k
	e.sec = ev.sec
	e.at = Vector3(ev.p[0], ev.p[1], ev.p[2])
	e.cause = str(ev.get("cause", ""))
	e.pay = int(ev.get("pay", 0))
	e.n = int(ev.get("n", 0))
	e.road = ev.get("road", [])
	e.waits = ev.get("waits", [])
	e.c = int(ev.get("c", -1))
	var other := not fresh and e.cause != now.cause
	now = e
	if fresh or other:
		_left = SHOWS
	if fresh and not _heard.has(e.id):
		_heard[e.id] = true
		_line_in = WAITS


## Only a success and a loss have words; what went away by itself goes without them.
func _end(ev: Dictionary) -> void:
	if now == null or now.id != int(ev.id):
		return
	var was := now
	now = null
	_line_in = 0.0
	_left = 0.0
	card = {}
	if ev.why in ["done", "lost"]:
		_left = ENDS
		card = {"icon": ICONS[was.k], "title": name_of(was.sec), "text": I18n.text("local.%s.%s" % [was.k, ev.why], _names(was)), "more": ", ".join(ev.get("who", [])), "mood": "win" if ev.why == "done" else "bad"}


func _clear() -> void:
	now = null
	card = {}
	_left = 0.0
	_line_in = 0.0
	for key in blocks:
		blocks[key].queue_free()
	blocks.clear()


# ---------------------------------------------------------------- the words

func name_of(id: String) -> String:
	return _sectors.rows[id].name if _sectors.rows.has(id) else id


func _names(e: Event) -> Dictionary:
	var out := {"sec": name_of(e.sec), "n": e.n, "a": "", "b": ""}
	if e.road.size() == 2:
		out.a = name_of(e.road[0])
		out.b = name_of(e.road[1])
	return out


## The card of an event for a player who is `far` m from its place.
func card_of(e: Event, far: float) -> Dictionary:
	var more: Array[String] = [I18n.text(_key(e, ".do") if e.k == "supply" else "local.%s.do" % e.k)]
	if e.waits.size() > 1:
		more.append(I18n.text("local.waits", {"names": ", ".join(e.waits.map(name_of))}))
	more.append("%s · %s" % [WorldMap.metres(far), I18n.text("local.pay", {"price": Shops.price(e.pay)})])
	return {"icon": ICONS[e.k], "title": name_of(e.sec), "text": I18n.text(_key(e, ""), _names(e)), "more": "\n".join(more), "mood": ""}


## The cause has its own words where it says more than the kind.
static func _key(e: Event, what: String) -> String:
	var own := e.k == "rounds" and e.cause in CAUSES or e.k == "supply" and e.cause in ["jam", "broken"] and what != ".say"
	return "local.%s%s%s" % [e.k, "." + e.cause if own else "", what]


# ---------------------------------------------------------------- the maps

func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if now == null:
		return out
	if now.k == "group":
		var battles := _world.module(&"battles")
		if battles == null or battles.march.n == 0:      # else the group has its own sign, with its way
			out.append({"kind": "march", "x": now.at.x, "z": now.at.z, "way": [], "n": now.n, "name": I18n.text("map.marchOf", {"n": now.n})})
	elif now.k == "supply":
		var car := _car()
		var at := car.position if car else now.at
		out.append({"kind": "supply", "x": at.x, "z": at.z, "name": name_of(now.sec)})
	else:
		out.append({"kind": now.k, "x": now.at.x, "z": now.at.z, "name": name_of(now.sec)})
	return out


## The road a – b has the mark of the event: the mark of a cut road does not lie on top of it.
func covers(a: String, b: String) -> bool:
	return now != null and now.k == "convoy" and now.road == [a, b]


## What the legend of the map explains now.
func legend() -> Array[String]:
	var out: Array[String] = []
	for m in map_marks():
		out.append(m.kind)
	return out


# ---------------------------------------------------------------- the car with the supplies

## The car of the event, null = this page does not have it.
func _car() -> Vehicle:
	var vehicles := _world.module(&"vehicles")
	return vehicles.list[now.c] if now and now.k == "supply" and vehicles and vehicles.has_vehicle(now.c) and not vehicles.list[now.c].off else null


## It has its boxes on the roof as long as the event runs, and its wheels stand on the ground of this page.
func _load_car() -> void:
	var vehicles := _world.module(&"vehicles")
	if vehicles == null:
		return
	var car := _car()
	for v: Vehicle in vehicles.list:
		if v.loaded != (v == car):
			v.set_load(v == car)


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	if _sectors == null:
		return
	_left = maxf(0.0, _left - delta)
	if _line_in > 0.0:
		_line_in = maxf(0.0, _line_in - delta)
		_speak()
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK
	_see_blocks()
	_load_car()
	look(_world.player.position)
	var people := _world.module(&"people")
	if people and card != _shown:
		_shown = card
		people.page.show_event(card)


## Which card shows to a player at `feet`.
func look(feet: Vector3) -> void:
	if now:
		var car := _car()
		if car:
			now.at = car.position      # it drives: its place of now, not that of the last message
		var far := Vector2(now.at.x - feet.x, now.at.z - feet.z).length()
		card = card_of(now, far) if _left > 0.0 or far < NEAR else {}
	elif _left <= 0.0:
		card = {}


## One line of the squad, when nobody else speaks and the player can read it.
func _speak() -> void:
	var people := _world.module(&"people")
	var map := _world.module(&"map")
	var menu := _world.module(&"menu")
	if now == null or people == null or people.page.speaks() or people.shop_open() or map and map.open or menu and menu.open_page != "":
		return
	_line_in = 0.0
	people.page.show_line(name_of(now.sec), I18n.text(_key(now, ".say"), _names(now)), true)
	var audio := _world.module(&"audio")
	if audio:
		audio.play("call_radio")


## The things on the blocked roads: those that the commander knows, and that of the event.
func _see_blocks() -> void:
	var known := {}
	var commander := _world.module(&"commander")
	if commander:
		for b: Dictionary in commander.blocks.values():
			known["%s|%s" % [b.a, b.b]] = b.p
	if now and now.k == "convoy" and now.road.size() == 2:
		known["%s|%s" % now.road] = now.at
	var eye := _world.player.camera.global_position
	for key: String in known:
		if not blocks.has(key):
			blocks[key] = RoadBlock.new(_world, known[key])
			add_child(blocks[key])
	for key: String in blocks.keys():
		blocks[key].open = not known.has(key)
		if blocks[key].look(eye):
			blocks[key].queue_free()
			blocks.erase(key)


func stats() -> Dictionary:
	return {"now": [now.id, now.k, now.sec, now.cause, now.n] if now else [], "card": card, "blocks": blocks.values().map(func(b: RoadBlock) -> Array: return b.stats())}
