class_name TurretWarn
extends RefCounted
## Turrets that fire at strangers (#143). The page of the stranger alone knows its walls, so it says that a turret sees its own player (`turseen`): a changed
## page can only protect its own player. The server has the clock, the zones and the dice; `turwarn` tells whom a turret aims at and when it fires.
##
## The warning has a sound that gets faster and higher, a line of dashes that run to the target, an arrow and words: none of it needs a colour.

const EVERY := 0.1                ## s between two looks …
const LOOKS := 2                  ## … at so many turrets
const AGAIN := 0.5                ## s: the word is repeated while it lasts
const TONES: Array[float] = [0.0, 0.42, 0.76, 1.02, 1.22, 1.36]      ## s after the start of the warning
const RATES: Array[float] = [1.0, 1.1, 1.22, 1.36, 1.52, 1.7]
const HOME := Vector2(32.0, 4.9)  ## `HOUSE_CENTRE` of the server
const DASH := 1.1                 ## m …
const GAP := 0.8
const PIXEL := 0.0011             ## rad
const RUN := 9.0                  ## m/s of the dashes
const MODES: Array[String] = ["players", "both"]

var rays := 0                     ## of the last step, for the tests

var _world: World
var _turrets: Node3D
var _seen: Dictionary[int, float] = {}       ## turret that sees the own player -> s until the next word
var _next := 0
var _in := 0.0
var _born := 0.0                  ## s of the clock: he came to life
var _clock := 0.0
var _fights: Dictionary[String, float] = {}      ## sector -> the end of its truce
var _beeps: Array[Array] = []     ## [s of the clock, turret, rate, mine]


func _init(world: World, turrets: Node3D) -> void:
	_world = world
	_turrets = turrets


func clear() -> void:
	_seen.clear()
	_beeps.clear()
	_fights.clear()
	born()


func born() -> void:
	_born = _clock


## The numbers of the server for strangers, {} = it has no such mode.
func rules() -> Dictionary:
	return _turrets.rules.get("people", {})


static func hunts(t: Turret) -> bool:
	return t.mode in MODES


# ---------------------------------------------------------------- where no turret fires at a player

## &"home", &"dealer", &"truce", or &"" = a turret at `at` can fire at strangers.
func peace(at: Vector3) -> StringName:
	var zone := zone_of(at)
	return zone if zone else &"truce" if truce(at) else &""


func zone_of(at: Vector3) -> StringName:
	var r := rules()
	var p := Vector2(at.x, at.z)
	if p.distance_to(HOME) < float(r.get("home_r", 90)):
		return &"home"
	var people := _world.module(&"people")
	if people and people.get("shops"):
		for s: Variant in people.shops.list:
			if p.distance_to(Vector2(s.at.origin.x, s.at.origin.z)) < float(r.get("dealer_r", 40)):
				return &"dealer"
	return &""


func truce(at: Vector3) -> bool:
	var sectors := _world.module(&"sectors")
	if sectors == null:
		return false
	var title: String = sectors.sector_at(at)
	var s: Variant = sectors.row(title)
	if s and s.st in sectors.FIGHTS:
		_fights[title] = _clock + float(rules().get("truce_s", 60))
	return _clock < _fights.get(title, -INF)


## The words for the menu and the outline, "" = no peace here.
func words(at: Vector3) -> String:
	if rules().is_empty():
		return ""
	var why := peace(at)
	return I18n.text("turret.peace." + why, {"m": int(rules().get("home_r" if why == &"home" else "dealer_r", 0)), "s": int(rules().get("truce_s", 60))}) if why else ""


# ---------------------------------------------------------------- the eyes of the stranger

func step(delta: float, net: Node) -> void:
	_clock += delta
	rays = 0
	if rules().is_empty():
		return
	_in -= delta
	if _in <= 0.0:
		_in = EVERY
		for id: int in _turrets.all:          # so the time after a fight starts at its end
			if hunts(_turrets.all[id]):
				truce(_turrets.all[id].place)
		_look(net)
	for id: int in _seen.keys():
		_seen[id] -= delta
		if not _turrets.all.has(id):
			_seen.erase(id)
		elif _seen[id] <= 0.0:
			_seen[id] = AGAIN
			net.send({"t": "turseen", "g": id, "on": true})


func _look(net: Node) -> void:
	var near: Array[int] = []
	for id: int in _turrets.all:
		if _could(_turrets.all[id], net):
			near.append(id)
		elif _seen.has(id):
			_lost(id, net)
	for i in mini(LOOKS, near.size()):
		_next += 1
		var t: Turret = _turrets.all[near[_next % near.size()]]
		if _sees(t):
			if not _seen.has(t.id):
				_seen[t.id] = 0.0
		elif _seen.has(t.id):
			_lost(t.id, net)


func _lost(id: int, net: Node) -> void:
	_seen.erase(id)
	net.send({"t": "turseen", "g": id, "on": false})


## All that this page knows of the rules of the server, before a ray.
func _could(t: Turret, net: Node) -> bool:
	if t.me or not hunts(t) or t.st != &"scan" and t.st != &"hot" or t.n <= 0 or net.seated or _clock - _born < float(rules().get("peace_s", 10)):
		return false
	var at := chest()
	var from: Vector3 = _turrets.eyes.muzzle(t)
	var d := from.distance_to(at)
	if d > _turrets.eyes.range_of(t, at) or d < maxf(float(t.kind.get("least", 0.0)), 0.8):
		return false
	var way := at - t.at()
	if absf(wrapf(atan2(-way.x, -way.z) - t.yaw, -PI, PI)) > deg_to_rad(float(t.kind.arc) / 2.0):
		return false
	return peace(at) == &"" and peace(t.place) == &"" and not _turrets.eyes._smoke_between(from, at)


func _sees(t: Turret) -> bool:
	var eyes: TurretEyes = _turrets.eyes
	var from := eyes.muzzle(t)
	var had := eyes.rays
	var out := eyes._free(t, from, chest()) or eyes._free(t, from, _world.player.camera.global_position)
	rays += eyes.rays - had
	return out


## The middle of the own body.
func chest() -> Vector3:
	var p := _world.player
	return p.global_position + Vector3.UP * (0.25 if p.prone else 0.75 if p.crouched else 1.2)


# ---------------------------------------------------------------- the warning

## `turwarn`: turret `t` aims at player `id` and fires in `left` s; below 0 = no more.
func warn(t: Turret, id: int, left: float, me: int) -> void:
	if left < 0.0:
		t.aims.erase(id)
		_beeps = _beeps.filter(func(b: Array) -> bool: return b[1] != t.id or t.aims.has(b[4]))
		return
	var fresh := not t.aims.has(id)
	t.aims[id] = _clock + left
	if not fresh:
		return
	var all := float(rules().get("warn_s", 1.5))
	for i in TONES.size():
		var at := TONES[i] / 1.5 * all - (all - left)      # it knows him: the end of the tones only
		if at >= -0.01:
			_beeps.append([_clock + at, t.id, RATES[i], id == me, id])
	if id == me:
		var hud := _world.module(&"hud")
		if hud:
			hud.say(I18n.text("turret.warn", {"who": t.whose()}))


## Each frame: the tones, the lines, the arrow. `line` = `Shots.streak`.
func show(me: int) -> void:
	for b: Array in _beeps.duplicate():
		if _clock >= b[0]:
			_beeps.erase(b)
			var t: Turret = _turrets.all.get(b[1])
			if t:
				_turrets._sound("tur_alert", t.at() + Vector3.UP * 1.3, 1.0, 0.0, b[2])
				if b[3]:                                   # also at the ear: 90 m away the turret alone is faint
					_turrets._sound("tur_alert", null, 0.55, 0.0, b[2])
	var rows: Array[Dictionary] = []
	for t: Turret in _turrets.all.values():
		if t.aims.is_empty():
			continue
		var id: int = t.aims.keys()[0]
		var at: Variant = person(id)
		if at == null or t.wreck():
			t.aims.erase(id)
			continue
		_line(t, at)
		if t.aims.has(me):
			var way := t.at() - _world.player.global_position
			rows.append({"id": t.id, "k": t.k, "who": t.whose(), "yaw": atan2(-way.x, -way.z), "left": maxf(0.0, t.aims[me] - _clock), "far": way.length()})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far < b.far)
	var hud := _world.module(&"hud")
	if hud and hud.get("aims"):
		hud.aims.show_rows(rows)


## The middle of player `id`, null = nobody there.
func person(id: int) -> Variant:
	var net := _world.module(&"net")
	if net and id == net.my_id:
		return chest() if net.alive else null
	var players := _world.module(&"players")
	var p: RemotePlayer = players.list.get(id) if players else null
	return p.position + Vector3.UP * (0.25 if p.prone else 0.75 if p.crouched else 1.2) if p and p.alive else null


## Dashes that run from the turret to him, as far as the first wall.
func _line(t: Turret, at: Vector3) -> void:
	var weapons := _world.module(&"weapons")
	if weapons == null or weapons.get("shots") == null or t.body == null or t.body.level < 0:
		return
	var from := t.body.mark("laser").origin
	var way := from.direction_to(at)
	var far := from.distance_to(at)
	var hit := _world.ray(from + way * 0.5, at, Site.LAYER_WORLD)
	if hit:
		far = from.distance_to(hit.position)
	# a line has 1 px: three beside each other are seen on the whole way
	var eye := _world.player.camera.global_position
	for dash in dashes(far, _clock):
		var a := from + way * dash.x
		var b := from + way * dash.y
		var side := way.cross(a - eye).normalized() * PIXEL
		for i in 3:
			weapons.shots.streak(a + side * (i - 1) * a.distance_to(eye), b + side * (i - 1) * b.distance_to(eye), false)


## [start, end] of each dash on a line of `far` m at the time `now`.
static func dashes(far: float, now: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := fmod(now * RUN, DASH + GAP) - DASH
	while at < far:
		if minf(far, at + DASH) - maxf(0.3, at) > 0.05:
			out.append(Vector2(maxf(0.3, at), minf(far, at + DASH)))
		at += DASH + GAP
	return out
