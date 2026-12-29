extends Node
## The commander of the horde as the server tells it (#150): who he is, his phase, the nests and the cut roads that the players know, and what they
## saw of his orders. All of it comes from the server: `horde`, `welcome.horde` = {who, phase, known, nests, why, clues, post, saw}; `roadblock`,
## `welcome.roadblocks` = {a, b, p, left}, left = 0: the road is open; the rows of `sectors`; `raid` at a breach place = a probe;
## `assault_end` with why = `feint`. A server without a commander gives no `who`, and nothing of this shows.

signal changed

const STAYS := 300000            ## ms that a sign of the horde stays at a sector
const GROWS := 15                ## points of strength in GROWS_IN: the horde got help there
const GROWS_IN := 330000         ## ms
const ORDERS := 4                ## the last ones on the card
const TOLD := 10000              ## ms from the new state of a sector to the word that the horde left it
const PROBE_R := 2.0             ## m from a breach place to the point of a raid: it is a probe
const PROBE := 60000             ## ms that its place has a mark after the zombies came
const EARLY := 3.0               ## s: a road that is free so long before its end was opened by players
const LOOK := 200                ## ms
const ASLEEP := 2000             ## ms without a frame: the tab is hidden, and what happens then has no voice
const SEEN := 150.0              ## m: a mark in the view

class Order:
	extends RefCounted
	var act := ""                ## assault, cut, nest, left, probe
	var at: Array[String] = []   ## its sector, or the two ends of the road
	var result := "now"          ## now, held, lost, feint, open, gone, blown; "" = there is nothing to say

var who := ""                    ## "" = nobody commands
var phase := ""
var known := false               ## the players know his habit
var orders: Array[Order] = []    ## the newest first
var blocks: Dictionary[String, Dictionary] = {}      ## "a|b" -> {a, b, p, until}
var radio := CommanderRadio.new()
var clues := 0                   ## of him that the players have, at most 2
var post := ""                   ## the sector of his command post, "" = nobody knows it
var _war := 0                    ## the number of the war of the last news
var saw: Array = []              ## his journal, the oldest first: {s, by, at (time of the server), seen, decoy}

static var persons: Dictionary = (load("res://menu/lang/commanders.json") as JSON).data

var _world: World
var _net: Node
var _sectors: Sectors
var _was: Dictionary[String, Array] = {}             ## id -> [state, a known feint] at the last news
var _grown: Dictionary[String, Array] = {}           ## id -> [[ms, strength]] of a held sector
var _signs: Dictionary[String, int] = {}             ## id -> ms: its sign goes
var _freed := ["", 0]                                ## the last held sector that got free without a fight, ms
var _probes: Array[Array] = []                       ## [place, ms: its mark goes]
var _next_look := 0
var _frame_at := -ASLEEP


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	var sectors := world.module(&"sectors") as Sectors
	if _net == null or sectors == null:
		return
	open(sectors)
	_net.event.connect(take)      # after `sectors`: its rows are new already


func open(sectors: Sectors) -> void:
	_sectors = sectors
	sectors.changed.connect(_on_sector)


## A text of the person who commands now in the language of the player: name, habit, counter.
func text(what: String) -> String:
	return persons[who][what][I18n.language]


func emblem() -> String:
	return "cmd_" + who


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_clear()
			if ev.get("horde") is Dictionary:
				_take_horde(ev.horde, true)
			for b: Dictionary in ev.get("roadblocks", []):
				_take_block(b, true)
			for id in _sectors.rows:
				if who and _sectors.rows[id].st in ["threatened", "assault"]:
					_add("assault", [id])
			for r: Dictionary in ev.get("raids", []):
				_take_raid(r)
			changed.emit()
		"horde":
			_take_horde(ev, false)
			changed.emit()
		"roadblock":
			_take_block(ev, false)
			changed.emit()
		"raid":
			_take_raid(ev)
		"war":
			if ev.get("rows"):      # a new war: his plan is over
				orders.clear()
				for id in _sectors.rows:
					_sign(id, "")
				_remember()
				changed.emit()


func _clear() -> void:
	who = ""
	phase = ""
	known = false
	orders.clear()
	clues = 0
	post = ""
	saw = []
	blocks.clear()
	radio.clear()
	_signs.clear()
	_probes.clear()
	_freed = ["", 0]
	_sectors.marks = []
	_remember()


func _remember() -> void:
	_was.clear()
	_grown.clear()
	for id in _sectors.rows:
		_was[id] = [_sectors.rows[id].st, _sectors.rows[id].feint]


func _take_horde(ev: Dictionary, late: bool) -> void:
	var before := who
	who = ev.who if persons.has(ev.who) else ""      # a newer server can have more of them
	phase = ev.phase
	known = ev.get("known", false)
	var why: String = ev.get("why", "") if who else ""
	_take_post(ev, why, before)
	if why == "new":
		orders.clear()
	var nests: Array = ev.get("nests", [])
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		var has := id in nests
		if has == s.nest:
			continue
		s.nest = has
		if has:
			_add("nest", [id])
		else:
			_end("nest", id, "blown" if why == "nest" else "gone")
		_sectors.changed.emit(id)
	if late:
		return
	match why:
		"new":
			_speak("hello")
		"nest":
			_speak("nest")
		"retreat":
			if _freed[0] and _sectors.now() - _freed[1] < TOLD:
				_add("left", [_freed[0]], "")
				_sign(_freed[0], "left")
			_speak("lost")


## His clues, his command post and his journal (#161). `before` = who commanded till now.
func _take_post(ev: Dictionary, why: String, before: String) -> void:
	var was := _sectors.row(post)
	clues = int(ev.get("clues", 0)) if who else 0
	post = str(ev.get("post", "")) if who else ""
	saw = ev.get("saw", []) if who else []
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		if s.post != (id == post):
			s.post = id == post
			_sectors.changed.emit(id)
	match why:
		"clue":
			_title("cmd.clue", "cmd.clueSub" if clues < 2 else "cmd.postDo", {})
		"post":
			if _sectors.row(post):
				_title("cmd.postFound", "cmd.postAt", {"at": _sectors.row(post).name})
		"new":
			if before and _war == _sectors.number:      # the title of the next war says it too
				_title("cmd.fell" if was and was.ours() else "cmd.leaves", "cmd.next", {"name": persons[before].name[I18n.language], "next": text("name")})
	_war = _sectors.number


func _title(title: String, sub: String, with: Dictionary) -> void:
	_sectors.watch.said.append({"title": title, "sub": sub, "mood": "win", "id": "", "with": with})


## The time since `at` on the clock of the server in words.
func ago(at: float) -> String:
	var now: float = _net.server_time() if _net else INF
	return I18n.text("cmd.ago", {"n": maxi(1, roundi((now - at) / 60.0))}) if is_finite(now) and now - at < 3600.0 else I18n.text("cmd.before")


func _take_block(ev: Dictionary, late: bool) -> void:
	var key := "%s|%s" % [ev.a, ev.b]
	var had := blocks.has(key)
	if ev.left > 0:
		blocks[key] = {"a": ev.a, "b": ev.b, "p": Vector3(ev.p[0], ev.p[1], ev.p[2]), "until": _sectors.now() + int(ev.left * 1000.0)}
		if not had:
			_add("cut", [ev.a, ev.b])
			if not late:
				_speak("road", key)
	elif had:
		var opened := _sectors.left(blocks[key].until) > EARLY
		_end("cut", ev.a, "open" if opened else "gone", ev.b)
		if opened and _world and _world.player.position.distance_to(blocks[key].p) < SEEN:
			var hud := _world.module(&"hud")
			if hud:
				hud.title(I18n.text("cmd.road"), "win", "%s – %s" % [_sectors.rows[ev.a].name, _sectors.rows[ev.b].name])
		blocks.erase(key)


## The commander sends a probe to a breach place, and no other raid comes there.
func _take_raid(ev: Dictionary) -> void:
	if who == "" or ev.left <= 0.0:
		return
	var at := Vector2(ev.p[0], ev.p[2])
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		if s.ours() and s.breach.any(func(b: Array) -> bool: return at.distance_to(Vector2(b[0], b[2])) < PROBE_R):
			_probes.append([Vector3(ev.p[0], ev.p[1], ev.p[2]), _sectors.now() + int(ev.left * 1000.0) + PROBE])
			_add("probe", [id], "")
			_sign(id, "probe")
			changed.emit()
			return


# ---------------------------------------------------------------- what the rows of the sectors say

func _on_sector(id: String) -> void:
	var s := _sectors.row(id)
	if s == null:
		return
	var was: Array = _was.get(id, [s.st, s.feint])
	_was[id] = [s.st, s.feint]
	if who == "":
		return
	if s.st != was[0]:
		_turn(s, was[0])
	if s.feint and not was[1]:
		_end("assault", id, "feint")
		_sign(id, "feint")
	if s.st == "held":
		_grows(s)
	else:
		_grown.erase(id)


func _turn(s: Sectors.Sector, was: String) -> void:
	if s.st in ["held", "threatened"] or was == "held":
		_sign(s.id, "")
	var fought := was in ["threatened", "assault"]
	match s.st:
		"threatened":
			_add("assault", [s.id])
			_speak("warning", s.id)
		"assault":
			if not fought:
				_add("assault", [s.id])
		"free":
			if fought:
				_end("assault", s.id, "feint" if s.feint else "held")
			elif was == "contested":
				_speak("lost", s.id)
			elif was == "held":
				_freed = [s.id, _sectors.now()]
		"held":
			if was in Sectors.OURS:
				if not fought:
					_add("assault", [s.id])
				_end("assault", s.id, "lost")
				_speak("won", s.id)
	changed.emit()


func _grows(s: Sectors.Sector) -> void:
	var t := _sectors.now()
	var list: Array = _grown.get_or_add(s.id, [])
	while list and t - list[0][0] > GROWS_IN:
		list.pop_front()
	list.append([t, s.strength])
	if list.any(func(x: Array) -> bool: return s.strength - x[1] >= GROWS):
		_sign(s.id, "strong")


## `sign` = strong, left, probe, feint; "" = none.
func _sign(id: String, sign: String) -> void:
	var s := _sectors.row(id)
	if sign:
		_signs[id] = _sectors.now() + STAYS
	else:
		_signs.erase(id)
	if s and s.sign != sign:
		s.sign = sign
		_sectors.changed.emit(id)


func _add(act: String, at: Array[String], result := "now") -> void:
	var o := Order.new()
	o.act = act
	o.at = at
	o.result = result
	orders.push_front(o)
	if orders.size() > ORDERS:
		orders.pop_back()


## The last order of this kind at the sector has its result.
func _end(act: String, id: String, result: String, to := "") -> void:
	for o in orders:
		if o.act == act and o.at[0] == id and (to == "" or o.at[-1] == to):
			o.result = result
			changed.emit()
			return


# ---------------------------------------------------------------- the radio

func _speak(moment: String, at := "") -> void:
	if who and Time.get_ticks_msec() - _frame_at < ASLEEP and Options.opts.hordeVoice < 2:
		radio.wants(who, moment, "%s %s %s %d" % [who, moment, at, _sectors.number])


func _say() -> void:
	var people := _world.module(&"people")
	if people == null or Options.opts.hordeVoice > 1 or who == "":
		radio.clear()
		return
	var map := _world.module(&"map")
	var menu := _world.module(&"menu")
	var hidden: bool = map and map.open or menu and menu.open_page != "" or people.shop_open()
	var line := radio.next(hidden or people.page.speaks() or _sectors.rows.values().any(func(s: Sectors.Sector) -> bool: return s.st == "assault"))
	if line == "":
		return
	people.page.show_line(text("name"), line, true, emblem())
	var audio := _world.module(&"audio")
	if audio and Options.opts.hordeVoice == 0:
		audio.play("call_radio")


# ---------------------------------------------------------------- the maps and the view

func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var local := _world.module(&"local") if _world else null
	for b: Dictionary in blocks.values():
		if local and local.covers(b.a, b.b):
			continue
		out.append({"kind": "cut", "x": b.p.x, "z": b.p.z})
	return out


## What the legend of the map explains now: the marks of FrontSigns and `cut`.
func legend() -> Array[String]:
	var out: Array[String] = []
	for mark: String in FrontSigns.MARKS:
		if _sectors.rows.values().any(func(s: Sectors.Sector) -> bool: return FrontSigns.has_mark(s, mark)):
			out.append(mark)
	if blocks:
		out.append("cut")
	return out


## The marks in the view of who stands at `feet`: [kind, place].
func points(feet: Vector3) -> Array[Array]:
	var out: Array[Array] = []
	for b: Dictionary in blocks.values():
		out.append(["cut", b.p])
	for p in _probes:
		out.append(["probe", p[0]])
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		if (s.nest or s.post) and s.st == "held":
			out.append(["post" if s.post else "nest", s.sp])
	return out.filter(func(p: Array) -> bool: return feet.distance_to(p[1]) < SEEN)


func _process(_delta: float) -> void:
	if _sectors == null:
		return
	var t := Time.get_ticks_msec()
	_frame_at = t
	if who == "" or t < _next_look:
		return
	_next_look = t + LOOK
	look(_world.player.position)
	_say()


## Old signs go, and the view gets its marks.
func look(feet: Vector3) -> void:
	var now := _sectors.now()
	for id: String in _signs.keys():
		if now >= _signs[id]:
			_sign(id, "")
	_probes = _probes.filter(func(p: Array) -> bool: return now < p[1])
	_sectors.marks = points(feet)


func stats() -> Dictionary:
	return {"who": who, "phase": phase, "known": known, "clues": clues, "post": post, "saw": saw, "orders": orders.map(func(o: Order) -> Array: return [o.act, o.at, o.result]),
		"blocks": blocks.values().map(func(b: Dictionary) -> Array: return [b.a, b.b, b.p.x, b.p.y, b.p.z, roundi(_sectors.left(b.until))]),
		"nests": _sectors.rows.values().filter(func(s: Sectors.Sector) -> bool: return s.nest).map(func(s: Sectors.Sector) -> String: return s.id) if _sectors else [],
		"signs": _signs.keys().map(func(id: String) -> Array: return [id, _sectors.rows[id].sign]), "marks": _sectors.marks.size() if _sectors else 0}
