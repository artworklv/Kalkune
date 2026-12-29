class_name FirstSteps
extends Node
## The first minutes of a player: the title with the goal, and six short lines that help only who needs them. The server does not tell who
## is new, so the browser keeps what this player saw and what he did himself: neither comes again. Who comes with the kills or the purse of
## an earlier visit, and has nothing stored, is not new: he gets none of it. All of it reads what the page knows already, 4 times in a second.

const STORE := "k16.hints"       ## {id: true}
const LOOK := 0.25               ## s between two looks
const SHOW := 5.0                ## s of a line
const READ := 2.0                ## s: he read it, and it does not come again
const PAUSE := 2.0               ## s between two lines
const FAR := 60.0                ## m: the first zombies dig out up to here; in the rain nobody sees them there without a mark
const NEAR := 40.0               ## m: "Shoot them", and no other advice while one is this near
const FIGHT := 150.0             ## m: the second group is here
const STILL := 6.0               ## s without a shot
const HITS := 10                 ## without a head
const EMPTY := 3.0               ## s
const PRICE := 800               ## the cheapest gun of the dealers
const KILLS := 5                 ## of a profile, as the server counts who is new
const START := 1000              ## Ls of a new purse
const OFF := 1500                ## ms: a raid that ends so much before its time was called off
const CALM: Array[String] = ["buy", "car", "map"]      ## not while a zombie is near
const DEALER := 60.0             ## s: his mark
const AT_DEALER := 8.0           ## m
const DRIVE := 400.0             ## m to the goal
const WALK := 15.0               ## s
const CALL := 60.0               ## s after the first call for help

## The lines, first who has the first right to the screen: what stands before the text `hint.<id>`.
const LINES: Dictionary[String, Variant] = {"shoot": &"click", "reload": {"key": &"reload"}, "head": &"aim", "buy": &"shop", "car": &"car", "map": {"key": &"map"}}

var known: Dictionary = Prefs.table(STORE)      ## `old` = he is not new
var line := ""                   ## the one that shows

var _world: World
var _quests: Quests
var _shops: Shops
var _judged := false             ## his first purse came: it tells if he is new
var _title := 0.0                ## s until the title with the goal counts as read, 0 = it does not show
var _since := 0.0                ## the last look
var _left := 0.0                 ## of the line
var _pause := 0.0                ## after it
var _still := 0.0
var _hits := 0
var _empty := 0.0
var _walked := 0.0
var _called := NAN               ## s since the first call, NAN = none came
var _raids: Dictionary[int, int] = {}      ## the announced raids: when they come (ms)
var _raided := false             ## a raid came …
var _met := false                ## … its zombies are here …
var _beaten := false             ## … and now they are not
var _money := 0
var _dealer := 0.0               ## s that his mark still shows
var _nearest: Zombie
var _target: Zombie              ## the nearest one without a wall before it


func setup(world: World, quests: Quests, shops: Shops) -> void:
	_world = world
	_quests = quests
	_shops = shops
	quests.came.connect(_on_came)
	quests.ended.connect(_on_ended)
	quests.gone.connect(_on_gone)


## His first call for help always has a card, also with two nearer missions.
func _on_came(q: Quests.Quest) -> void:
	if q.data.get("kind") != "rescue":
		return
	if is_nan(_called):
		_called = 0.0
	if not known.has("call") and not known.has("old") and _quests.first == 0:
		_quests.first = q.id


func _on_ended(q: Quests.Quest) -> void:
	if q.id == _quests.first:
		_did("call")


func _on_gone(q: Quests.Quest) -> void:
	if q.id == _quests.first:
		_quests.first = 0


## He did it himself: its line goes at once.
func _did(id: String) -> void:
	if line == id:
		_hide()
	_store(id)


## It does not come any more.
func _store(id: String) -> void:
	if not known.has(id):
		known[id] = true
		Prefs.put(STORE, JSON.stringify(known))


func _hide() -> void:
	line = ""
	_pause = PAUSE
	var hud := _world.module(&"hud")
	if hud:
		hud.tip([])


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			for r: Dictionary in ev.get("raids", []):
				_on_raid(r)
		"raid":
			_on_raid(ev)
		"zhurt", "zdie":
			var net := _world.module(&"net")
			if net and int(ev.by) == net.my_id:
				if int(ev.part) == ZombieKinds.HEAD:
					_did("head")
				elif ev.t == "zhurt":
					_hits += 1
		"purse":
			_money = int(ev.money)
			var bought := false
			for w in Guns.list.size():
				bought = bought or Guns.list[w].has("price") and int(ev.own) >> w & 1
			if not _judged and known.is_empty() and (bought or _money != START or _kills() >= KILLS):
				_did("old")
				_quests.first = 0
			_judged = true
			if bought:
				_did("buy")


## Of his profile, 0 = a guest.
func _kills() -> int:
	var net := _world.module(&"net")
	return int(net.profile.stats.get("kills", 0)) if net and net.get("signed") else 0


## `left` = 0: its zombies come now, or it was called off before its time.
func _on_raid(ev: Dictionary) -> void:
	var id := int(ev.id)
	var now := Time.get_ticks_msec()
	if float(ev.left) > 0.0:
		_raids[id] = now + int(float(ev.left) * 1000.0)
		return
	if _raids.get(id, now) - now < OFF and Quests.point(ev.p).distance_to(_world.player.position) < 2.0 * FIGHT:
		_raided = true
		_met = false
	_raids.erase(id)


## The link is gone, or he died: nothing of this moment counts any more.
func rest() -> void:
	if line:
		_hide()
	_title = 0.0
	_still = 0.0
	_empty = 0.0
	_walked = 0.0
	_nearest = null
	_target = null


## Another link: what he lived through (the second group, his hits, the first call) stays.
func clear() -> void:
	rest()
	_raids.clear()
	_dealer = 0.0


## Each frame while he lives and the game shows. A hidden page has no frames, and the engine makes `delta` short after it.
func step(delta: float) -> void:
	_left -= delta
	_pause -= delta
	_dealer -= delta
	if line and _left <= SHOW - READ:
		_store(line)
		if _left <= 0.0:
			_hide()
	if _title > 0.0:
		_title -= delta
		if _title <= 0.0:
			_store("goal")
	_since += delta
	if _since >= LOOK:
		_look(_since)
		_since = 0.0


func _look(dt: float) -> void:
	if not _judged or known.has("old"):
		return
	_watch(dt)
	if not Options.opts.hints:
		if line:
			_hide()
		return
	if not known.has("goal") and _title <= 0.0 and not _fights():
		_title = READ
		var hud := _world.module(&"hud")
		if hud:
			hud.title(I18n.text("hint.goal"), "", I18n.text("hint.goalSub"))
	if line in CALM and _far() < NEAR:
		_hide()
		_pause = 0.0
	var map := _world.module(&"map")
	if line or _pause > 0.0 or map and map.open:
		return
	for id in LINES:
		if not known.has(id) and _needs(id):
			line = id
			_left = SHOW
			if id == "buy":
				_dealer = DEALER
			var hud := _world.module(&"hud")
			if hud:
				var text := I18n.text("hint." + id)
				hud.tip([LINES[id], text], text)
			return


## m to the nearest zombie, INF = there is none.
func _far() -> float:
	return _nearest.draw.distance_to(_world.player.position) if _nearest else INF


## A zombie is near, or a siege or a raid has the title and the countdown of the screen.
func _fights() -> bool:
	var zombies := _world.module(&"zombies")
	return _far() < NEAR or not _raids.is_empty() or zombies != null and zombies.fight().st in ["prep", "wave", "rest"]


## What he does, and what he does not do.
func _watch(dt: float) -> void:
	var player := _world.player
	var net := _world.module(&"net")
	var weapons := _world.module(&"weapons")
	var map := _world.module(&"map")
	var gun: Dictionary = weapons.gun_state() if weapons else {}
	if weapons and is_finite(weapons.since_shot):
		_did("shoot")
	if gun.get("reload") != null and int(gun.n) > 0:      # an empty gun loads by itself
		_did("reload")
	if net.seated:
		_did("car")
	if map and map.open:
		_did("map")
	_nearest = _find()
	var far := _far()
	_target = _find(FAR, true) if far < FAR and (line == "shoot" or not known.has("shoot")) else null
	if far >= FAR or gun.is_empty() or net.seated:
		_still = 0.0
	elif _target:
		_still += dt
	_empty = _empty + dt if gun and int(gun.n) == 0 and gun.get("reload") == null and not gun.get("c4", false) else 0.0
	if _raided and far < FIGHT:
		_met = true
	elif _raided and _met:
		_raided = false
		_beaten = true
	var moves := Vector2(player.velocity.x, player.velocity.z).length() > 1.0
	if _goal() <= DRIVE:
		_walked = 0.0
	elif moves and not net.seated:
		_walked += dt
	if not is_nan(_called):
		_called += dt


func _needs(id: String) -> bool:
	match id:
		"shoot":
			return _still >= STILL and _target != null and _target.draw.distance_to(_world.player.position) < NEAR
		"head":
			return _hits >= HITS
		"reload":
			return _empty >= EMPTY
	if _far() < NEAR:
		return false
	match id:
		"buy":
			return _beaten and _money >= PRICE
		"car":
			return _walked >= WALK
		"map":
			return not is_nan(_called) and _called >= CALL
	return false


## The nearest zombie within `reach` that he may know of: not one that hides or sleeps. `clear` = no wall is before it.
func _find(reach := INF, clear := false) -> Zombie:
	var zombies := _world.module(&"zombies")
	var best: Zombie = null
	var feet := _world.player.position
	var eye := _world.player.camera.global_position
	for z: Zombie in (zombies.all.values() if zombies else []):
		var far := z.draw.distance_to(feet)
		if far < reach and z.mode != ZombieKinds.Mode.HIDDEN and z.mode != ZombieKinds.Mode.DEAD \
				and (not clear or _world.ray(eye, z.draw + Vector3(0, 0.8 * z.height(), 0), Site.LAYER_WORLD).is_empty()):
			best = z
			reach = far
	return best


## m to the goal of the mission that has the first card, 0 = none.
func _goal() -> float:
	var feet := _world.player.position
	for q in _quests.shown(feet):
		if q.over == 0.0:
			var far := _quests.away(q, feet)
			return far if is_finite(far) else 0.0
	return 0.0


## The marks in the view for the lines, as `QuestPage.show_marks` takes them.
func marks() -> Array[Array]:
	var out: Array[Array] = []
	if not Options.opts.hints or known.has("old"):
		return out
	if _target and (line == "shoot" or _still >= STILL and not known.has("shoot")):
		out.append([_target.draw + Vector3(0, _target.height() + 0.1, 0), PeopleUi.RED, true])
	if _dealer > 0.0:
		var feet := _world.player.position
		var best := Vector3.INF
		for s in _shops.list:
			if not s.open:
				continue
			var at := s.counter if s.built else Vector3(s.at.origin.x, feet.y, s.at.origin.z)
			if at.distance_squared_to(feet) < best.distance_squared_to(feet):
				best = at
		if best.distance_to(feet) < AT_DEALER:
			_dealer = 0.0
		elif best.is_finite():
			out.append([best + Vector3(0, 1.6, 0), PeopleUi.GREEN])
	return out
