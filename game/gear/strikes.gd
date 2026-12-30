class_name Strikes
extends Node3D
## The artillery strikes (#286): what the player asks for, what all pages hear and see of it. The server owns the times and the damage; the page of
## the caller says where each shell ends, because only a page knows the roofs.

const WARN := 150.0                ## m from the place: the HUD warns
const FALL := 160.0                ## m of the way of a shell that shows
const AFTER := 3.0                 ## s: a strike stays on the maps
const REPORT_S := 1.5              ## s from the shot of a gun to its report here. True for 5 km are 14.6 s, but then the guns are heard after their shells

class Strike:
	var id := 0
	var by := 0
	var at := Vector3.ZERO
	var from := Vector3.ZERO
	var shells: Array[Dictionary] = []     ## {p, fired, at (s of the server), told, comes, down}
	var end := 0.0

var list: Dictionary[int, Strike] = {}
var rule := {}
var ready_at := 0.0                ## s of the server: the battery is free again

var _world: World
var _combat: Combat
var _land: GearLand


func _init(world: World, combat: Combat, land: GearLand) -> void:
	_world = world
	_combat = combat
	_land = land
	name = "Strikes"


func open(field: Dictionary) -> void:
	rule = field.get("strike", {})


func clear() -> void:
	list.clear()


func now() -> float:
	var net := _world.module(&"net")
	return net.server_time() if net and net.has_method("server_time") else Time.get_ticks_msec() / 1000.0


# ---------------------------------------------------------------- the call

## The dead hold the land there, or players take it back now: only there the battery fires.
func dead_land(p: Vector2) -> bool:
	var sectors := _world.module(&"sectors") as Sectors
	if sectors == null:
		return false
	var row: Sectors.Sector = sectors.rows.get(sectors.sector_at(Vector3(p.x, 0, p.y)))
	return row != null and not row.ours()


## Why no strike can hit `p` now, "" = one can. The server has the same rules.
func stop(p: Vector2) -> String:
	var me := Vector2(_world.player.global_position.x, _world.player.global_position.z)
	if rule.is_empty() or _combat.bag.get("strike", 0) <= 0:
		return "none"
	if not dead_land(p):
		return "free"
	if now() < ready_at:
		return "wait"
	if me.distance_to(p) < float(rule.near):
		return "near"
	if me.distance_to(p) > float(rule.far):
		return "far"
	return "" if _land.inside(p) else "fence"


func call_at(p: Vector2) -> String:
	var why := stop(p)
	if why.is_empty():
		var shells := aim(p)
		var y := _land.ground(p)
		if shells.is_empty() or is_nan(y):
			return "none"
		_combat.tell({"t": "strike", "p": Combat.point(Vector3(p.x, y, p.y)), "s": shells})
		_combat.sound(&"play", ["ui_click"])
	return why


## Where the shells end: spread over the circle, on what they hit first, and none on free land.
func aim(p: Vector2) -> Array:
	var out := []
	var tries := 0
	while out.size() < int(rule.shells) and tries < 200:
		tries += 1
		var q := p + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * (float(rule.spread) - 1.0)
		var y := _land.top(q)
		if not is_nan(y) and dead_land(q):
			out.append(Combat.point(Vector3(q.x, y, q.y)))
	return out if out.size() == int(rule.shells) else []


func refuse(ev: Dictionary) -> void:
	if ev.why == "wait":
		ready_at = now() + float(ev.left)
	_combat.note([{"icon": "strike", "cls": "ban"}], words(ev.why))


func words(why: String) -> String:
	return _combat.text("strike." + why, {"near": rule.get("near", 0), "far": rule.get("far", 0), "s": ceili(maxf(0.0, ready_at - now()))})


# ---------------------------------------------------------------- the strike

func add(ev: Dictionary) -> void:
	var s := Strike.new()
	s.id = int(ev.id)
	s.by = int(ev.by)
	s.at = Combat.vec(ev.p)
	s.from = Combat.vec(ev.from)
	for q: Dictionary in ev.s:
		s.shells.append({"p": Combat.vec(q.p), "fired": float(q.fired), "at": float(q.at), "told": false, "comes": false})
		s.end = maxf(s.end, float(q.at) + AFTER)
	list[s.id] = s
	ready_at = maxf(ready_at, now() + float(rule.get("gap", 0.0)))
	var far := s.at.distance_to(_combat.view.origin)
	if s.by == _combat.my_id():
		_combat.note([{"icon": "strike"}, {"icon": "check"}], _combat.text("strike.called"))
	elif far < WARN:
		_combat.note([{"icon": "strike", "cls": "bad"}, {"icon": "warning", "cls": "bad"}], _combat.text("strike.warn", {"n": roundi(far)}))


## A shell is down. The rest is the blast of a big charge.
func lands(ev: Dictionary) -> void:
	var s: Strike = list.get(int(ev.id))
	var at := Combat.vec(ev.p)
	if s and int(ev.k) < s.shells.size():
		s.shells[int(ev.k)].comes = true
	_combat._blast(ev, "shell", Vector3.DOWN, false)
	var broke: Dictionary = _combat._break_round(at, 9.0, float(ev.hole), int(ev.by) == _combat.my_id())
	_combat._break_list({"g": _combat._panes(at, 9.0), "l": broke.l, "m": broke.m}, at)


func step(_dt: float) -> void:
	if list.is_empty():
		return
	var t := now()
	var audio := _world.module(&"audio")
	for id: int in list.keys():
		var s := list[id]
		if t > s.end:
			list.erase(id)
			continue
		if audio:
			for q in s.shells:
				_hear(audio, s, q, t)
		for q in s.shells:
			_see(q, t)


func _hear(audio: Node, s: Strike, q: Dictionary, t: float) -> void:
	var ears: Vector3 = audio.ears()
	if not q.told and t >= q.fired:
		q.told = true
		if t < q.fired + 1.0:              # a late page hears only what comes
			var r := ShellSound.battery(ears, s.from - ears, REPORT_S)
			audio.far(r.title, r.place, r.heard)
	if not q.comes:
		var p := ShellSound.plan(ears, q.p, q.at, t)
		if p.title and t >= p.start:
			q.comes = true
			audio.far(p.title, p.place, p.heard)


## The last moment of its way: a dark line from the sky.
func _see(q: Dictionary, t: float) -> void:
	var left: float = q.at - t
	if left > 0.0 and left < 0.3 and not q.has("seen"):
		q.seen = true
		_combat.shots.streak(q.p + Vector3(0.35, 1.0, 0.2).normalized() * FALL, q.p, false, left)


func map_marks() -> Array:
	return list.values().map(func(s: Strike) -> Dictionary: return {"kind": "strike", "x": s.at.x, "z": s.at.z})
