class_name Evening
extends RefCounted
## "First evening" (#262): eight steps in the real yard for who never played. A step ends only when he did the thing. FirstSteps asks `look` 4 times
## in a second and shows what it says; here is which step is due, when it is done, where its mark stands and what the browser keeps for each name.

const STEPS: Array[String] = ["position", "crouch", "sights", "defend", "load", "unfold", "pin", "depart"]
const AHEAD := 6.0                ## m to the first mark …
const THERE := 1.5                ## … and so near he is there
const WALKED := 8.0               ## m on foot somewhere else count too
const TURNS: Array[float] = [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 180.0]      ## degrees from his view: the first free place
const CROUCHED := 0.5             ## s
const SIGHTS := 0.6               ## s with the sights …
const WITHIN := 12.0              ## … degrees from the approach
const EYE := 0.9                  ## of `weapons.aimed`: the sights are at the eye
const APPROACH := 30.0            ## m: the mark in the direction of the first view
const RUNNER := 20.0              ## m: a runner so near comes before all others
const FAR := 60.0                 ## m
const NEAR := 40.0                ## m: no quiet step while one is this near
const RAYS := 3                   ## in one look
const HURT := 8.0                 ## s: who hurt it so shortly before helped to kill it
const FIRST := 25.0               ## s of the lesson: the first zombies are there by then
const LOOKOUT := 15.0             ## s without a target: no fight now
const PIN := 12.0                 ## m from the way point to the goal
const GONE := 20.0                ## m nearer to it: he is on his way
const STILL := 12.0               ## s without progress: the key gets brighter
const RECORD := "evening"         ## in `FirstSteps.known`: {name: {step: s of play, "over": "done" or "skip", "assist", "no_fight"}}

var step := ""                    ## the one that shows, "" = none
var number := 0                   ## … of STEPS
var goal := {}                    ## {kind, x, z, id, name}: the place on the map, {} = none
var stuck := 0.0                  ## s without progress
var target: Zombie                ## a zombie that he sees

var on := false                   ## the lesson runs

var _world: World
var _quests: Quests
var _shops: Shops
var _record := {}
var _clock := 0.0                 ## s of play in this lesson
var _held := 0.0                  ## s of what the step wants to be held
var _spot := Vector3.INF          ## the mark on the ground
var _from := NAN                  ## m on foot until the mark was put there
var _way := Vector3.INF           ## the direction of the approach
var _empty := 0.0                 ## s without a target
var _loads := false
var _hurt: Dictionary[int, float] = {}
var _start := NAN                 ## m to the way point when he closed the map
var _best := INF                  ## the least distance of this step
var _far := INF                   ## m to the goal of this step at the last look


func _init(world: World, quests: Quests, shops: Shops) -> void:
	_world = world
	_quests = quests
	_shops = shops


# ---------------------------------------------------------------- what the browser keeps

## The lesson of the player with this record begins or goes on; FirstSteps stores the record after each success.
func open(record: Dictionary) -> void:
	_record = record
	on = not record.has("over")
	_clock = 0.0
	_empty = 0.0
	goal = {}
	_hurt.clear()
	rest()


func done(id: String) -> bool:
	return _record.has(id)


## "done" or "skip": nothing of it comes again.
func close(how: String) -> void:
	_record.over = how
	on = false
	step = ""
	goal = {}
	target = null
	_ring()


func _finish(id: String) -> String:
	_record[id] = snappedf(_clock, 0.1)
	_held = 0.0
	stuck = 0.0
	_best = INF
	_start = NAN
	return id


# ---------------------------------------------------------------- news of the server

## Returns the step that this event ends, "" = none. An early kill counts too, a shot that misses teaches nothing.
func take(ev: Dictionary, me: int) -> String:
	if not on or not ev.t in ["zhurt", "zdie"]:
		return ""
	var z := int(ev.z)
	if int(ev.by) == me:
		_hurt[z] = _clock
	if ev.t == "zhurt" or done("defend"):
		return ""
	var helped: bool = _clock - _hurt.get(z, -INF) <= HURT
	_hurt.erase(z)
	if not helped:
		return ""
	if int(ev.by) != me:
		_record.assist = true
	_record.erase("no_fight")
	return _finish("defend")


## He died, the link broke, or it begins: the marks and the times of this moment are gone, the steps stay.
func rest() -> void:
	step = ""
	target = null
	stuck = 0.0
	_held = 0.0
	_spot = Vector3.INF
	_from = NAN
	_way = Vector3.INF
	_empty = 0.0
	_start = NAN
	_best = INF
	_far = INF


# ---------------------------------------------------------------- four times in a second

## Looks at what he does. `near` = m to the nearest zombie, `moved` = m on foot. Returns the step that he ended now, "" = none.
func look(dt: float, near: float, moved: float) -> String:
	_clock += dt
	stuck += dt
	target = _see()
	var due := _due()
	_empty = _empty + dt if due == "defend" and target == null else 0.0
	if due == "defend" and _clock >= FIRST and _empty >= LOOKOUT:      # friends cleared the yard, or nothing came
		_record.no_fight = true
		due = _due()
	var ended := _try(due, dt, moved)
	if ended:
		step = ""
		_ring()
		return ended
	step = due
	if due == "pin" and not _reads():
		step = "unfold"
	elif due == "depart" and not _aims_there():
		step = "pin" if _reads() else "unfold"
	if near < NEAR and not done("defend") and target:      # the fight first, his progress stays
		step = "defend"
	elif near < NEAR and not step in ["sights", "defend", "load"]:
		step = ""
	number = STEPS.find(step) + 1
	_ring()
	return ""


## The first step that is still open. Without a zombie the fight waits for the next contact.
func _due() -> String:
	for id in STEPS:
		if not done(id) and not (id == "defend" and _record.has("no_fight")):
			return id
	return ""


func _try(due: String, dt: float, moved: float) -> String:
	var player := _world.player
	var weapons := _world.module(&"weapons")
	var gun: Dictionary = weapons.gun_state() if weapons else {}
	_far = INF
	match due:
		"position":
			if is_nan(_from):
				_from = moved
				_spot = _free_spot()
			if _spot.is_finite():
				_far = _flat(player.position, _spot)
			if _far <= THERE or moved - _from >= WALKED:
				return _finish(due)
		"crouch":
			_held = _held + dt if player.crouched and player.on_foot() else 0.0
			if _held >= CROUCHED:
				return _finish(due)
		"sights":
			var eye := player.camera.global_position
			var ahead := -player.camera.global_basis.z
			var there := eye.direction_to(approach())
			_held = _held + dt if weapons and weapons.aimed >= EYE and rad_to_deg(ahead.angle_to(there)) <= WITHIN else 0.0
			if _held >= SIGHTS:
				return _finish(due)
		"load":
			var loads: bool = gun.get("reload") != null
			if gun and not loads and (_loads and int(gun.n) > 0 or int(gun.n) >= int(gun.max)):
				_loads = false
				return _finish(due)
			_loads = loads
		"unfold":
			_choose()
			if goal and _reads():
				return _finish(due)
		"pin":
			_choose()
			if goal and _aims_there():
				return _finish(due)
		"depart":
			return _try_depart(due)
	if _far < _best - 1.0:
		_best = _far
		stuck = 0.0
	return ""


func _try_depart(due: String) -> String:
	var map := _world.module(&"map")
	var way: Dictionary = map.world_map.way if map else {}
	if way.is_empty() and _start < INF and _best < PIN + WorldMap.ARRIVED:      # the map took the way point away: he is there
		return _finish(due)
	var had := goal
	_choose()
	if goal != had and way and had and _flat(Vector3(way.x, 0, way.z), Vector3(had.x, 0, had.z)) <= PIN:      # the call is over, the dealer is gone
		map.world_map.way = {}
		way = {}
	if way.is_empty():
		_start = NAN
		return ""
	var far := _flat(_world.player.position, Vector3(way.x, 0, way.z))
	if map.open:
		return ""
	if is_nan(_start):
		_start = far
	_far = far
	return _finish(due) if _start - far >= GONE or far <= PIN else ""


# ---------------------------------------------------------------- the places

## The ring on the map is there only while he must click it.
func _ring() -> void:
	var map := _world.module(&"map")
	if map and map.get("world_map"):
		var shows := on and _reads() and step == "pin" and goal
		map.world_map.show_goal({"kind": goal.kind, "x": goal.x, "z": goal.z} if shows else {})


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The world map is open, not the plan of a house.
func _reads() -> bool:
	var map := _world.module(&"map")
	return map != null and map.world_shown


## The way point lies on the goal.
func _aims_there() -> bool:
	var map := _world.module(&"map")
	var way: Dictionary = map.world_map.way if map else {}
	return not way.is_empty() and not goal.is_empty() and _flat(Vector3(way.x, 0, way.z), Vector3(goal.x, 0, goal.z)) <= PIN


## Dry ground without a thing, 6 m ahead or at the first free side; INF = none.
func _free_spot() -> Vector3:
	var player := _world.player
	var feet := player.position
	var territory := _world.module(&"territory")
	for turn in TURNS:
		var at := feet + Vector3(0, 0, -AHEAD).rotated(Vector3.UP, player.yaw + deg_to_rad(turn))
		var land := WorksGround.land(_world, at)
		if is_nan(land[0]) or land[1]:
			continue
		at.y = land[0]
		if territory and territory.has_method("water_depth") and territory.water_depth(at) > 0.05:
			continue
		var up := Vector3(0, 0.9, 0)
		if _world.ray(feet + up, at + up).is_empty():
			return at
	return Vector3.INF


## Where he must aim: the zombie that he sees, else the direction of his first view.
func approach() -> Vector3:
	var eye := _world.player.camera.global_position
	if target:
		return target.draw + Vector3(0, 0.7 * target.height(), 0)
	if not _way.is_finite():
		_way = Vector3(0, 0, -1).rotated(Vector3.UP, _world.player.yaw)
	return eye + _way * APPROACH


## A runner within 20 m, else the nearest zombie that he sees within 60 m. Bosses, the sleeping and the hidden do not count.
func _see() -> Zombie:
	var zombies := _world.module(&"zombies")
	if zombies == null:
		return null
	var feet := _world.player.position
	var eye := _world.player.camera.global_position
	var list: Array[Array] = []
	for z: Zombie in zombies.all.values():
		var d := z.draw.distance_to(feet)
		if d < FAR and not z.deep and not z.kind.get("boss", false) and z.mode != ZombieKinds.Mode.HIDDEN and z.mode != ZombieKinds.Mode.DEAD:
			list.append([d - (FAR if z.kind.id == "runner" and d < RUNNER else 0.0), z])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row: Array in list.slice(0, RAYS):
		var z: Zombie = row[1]
		if _world.ray(eye, z.draw + Vector3(0, 0.8 * z.height(), 0)).is_empty():
			return z
	return null


## The first call for help, else the nearest dealer of the yard. A goal that he clicked stays while it is there.
func _choose() -> void:
	if goal and goal.kind == "sos":
		var q: Quests.Quest = _quests.list.get(goal.id)
		if q and _is_call(q):
			return
	elif goal and done("pin") and _shops.list.any(func(s: Shops.Shop) -> bool: return s.index == goal.id and s.open):
		return
	goal = {}
	for id in _quests.list:
		var q := _quests.list[id]
		if _is_call(q):
			goal = {"kind": "sos", "x": float(q.step.p[0]), "z": float(q.step.p[2]), "id": id, "name": str(q.data.title)}
			return
	var least := INF
	for s in _shops.list:
		var far := _flat(_world.player.position, s.at.origin)
		if s.open and s.sec == "" and far < least:
			least = far
			goal = {"kind": "shop", "x": s.at.origin.x, "z": s.at.origin.z, "id": s.index, "name": _shops.title(s)}


static func _is_call(q: Quests.Quest) -> bool:
	return q.data.get("kind") == "rescue" and q.over == 0.0 and q.step.get("p") != null


# ---------------------------------------------------------------- what the card and the view show

## The line below the step: who he is, how far it is, where the map leads.
func note() -> String:
	var map := _world.module(&"map")
	match step:
		"position":
			return I18n.text("evening.role")
		"defend":
			return "" if target == null else I18n.text("dist", {"n": roundi(target.draw.distance_to(_world.player.position))})
		"unfold", "pin":
			if step == "unfold" and map and map.open and not map.world_shown:
				return I18n.text("evening.outside")
			return goal.get("name", "")
		"depart":
			return "%s · %s" % [goal.get("name", ""), WorldMap.metres(_far)] if is_finite(_far) else goal.get("name", "")
	return ""


func marks() -> Array[Array]:
	match step:
		"position", "crouch":
			if _spot.is_finite():
				return [[_spot + Vector3(0, 0.3, 0), PeopleUi.BRASS]]
		"sights":
			return [[approach(), PeopleUi.BRASS, target != null]]
		"defend":
			if target:
				return [[target.draw + Vector3(0, target.height() + 0.1, 0), PeopleUi.RED, true]]
			return [[approach(), PeopleUi.BRASS]]
		"load":
			if target == null and _way.is_finite():
				return [[approach(), PeopleUi.BRASS]]
	return []
