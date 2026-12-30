class_name Chainsaw
extends Node
## The own chainsaw (#261): the button pulls the cord, then it is the throttle. The server owns the engine, the fuel and the time of the contact
## (kalkune-16-server, src/game/saw.rs); this page says ten times a second what the bar meets, and shows it at once.

enum { OFF, PULL, IDLE, REVS, CUTS, STUCK }

const EACH := 0.1                  ## s between two reports
const REACH := 1.45                ## m from the eye to the end of the bar
const TIP := 0.10                  ## m of it where bone makes the chain rattle
const PULL_S := 0.90
const FLAT_S := 0.25               ## s to turn the bar
const WALK := 0.45                 ## of the speed while it cuts
const BACK := 0.18                 ## s that the bar is free after a body parts
const HARD_S := 0.18               ## s at metal before the chain sticks: a brush of the wall is no mistake
const DIP := 0.021                 ## rad that the view goes down at the bite
const SOUNDS := {IDLE: "saw_idle_loop", REVS: "saw_revs_loop", CUTS: "saw_flesh_loop", STUCK: "saw_idle_loop"}
const FANS := [Vector2.ZERO, Vector2(0, 0.075), Vector2(0, -0.075), Vector2(0.05, 0), Vector2(-0.05, 0)]      ## rad: the bar is no line

var combat: Combat
var hands: ChainsawView
var st := OFF
var flat := 0.0                    ## 0 = the bar stands, 1 = it lies
var meets := {}                    ## what the bar is in: {kind: "z" | "p" | "door" | "th" | "tr" | "hard", id, at, ...}
var done := 0.0                    ## 0..1 of the work at a tree or a door
var _n := 0
var _now := 0.0
var _next := 0.0
var _held := false
var _pull := {}                    ## {from, s, ok}
var _since := 0.0                  ## s of contact with the same thing
var _hard := 0.0
var _free := 0.0
var _stuck_until := INF
var _wet := 0.0
var _chips := 0.0
var _puff := 0.0
var _voice: Voice
var _voice_of := ""
var _page: Control
var _view_debt := 0.0


func _init(owner_: Combat) -> void:
	combat = owner_


func _ready() -> void:
	_n = int(Time.get_unix_time_from_system()) % 1000000 * 1000      # a page that joins again goes on counting
	hands = ChainsawView.new(combat.hands, combat._throw_data)
	_page = Control.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_page)
	var layer := CanvasLayer.new()
	layer.layer = 13
	add_child(layer)
	layer.add_child(_page)


func holds() -> bool:
	return combat.alive and Arsenal.is_saw(combat.current)


func runs() -> bool:
	return st >= IDLE


func cuts() -> bool:
	return not meets.is_empty() and st >= REVS and st != STUCK


func walk() -> float:
	return WALK if cuts() and meets.kind != "hard" else 1.0


func _may() -> bool:
	var player := combat.world.player
	return holds() and combat._is_active() and not combat.page_open and not combat.wheel.open and not combat.throw_view.active and combat.lent == null and not combat.binoculars.busy and combat._reload.is_empty() \
		and combat.seat().is_empty() and player._vault.is_empty() and not player.on_ladder and not player.swims


# ---------------------------------------------------------------- the buttons

func press(down: bool) -> void:
	if not down:
		if _held and runs() and st != STUCK:
			_tell(2)
			_go(IDLE)
		_held = false
		return
	if not _may():
		return
	_held = true
	if st == OFF:
		if combat.ammo[Arsenal.CHAINSAW] <= 0:
			combat.start_reload(Arsenal.CHAINSAW)
			return
		_pull = {"from": _now, "s": PULL_S, "ok": null}
		_go(PULL)
		_tell(1)
		combat.sound(&"play", ["saw_cord", null, 1.0, 0.26])
	elif st == STUCK:
		combat.note([{"icon": "chainsaw"}, {"icon": "reload"}], combat.text("saw.stuck"))


## The right button: a tap at idle stops the engine; while the chain runs it turns the bar.
func aim(down: bool) -> void:
	if down and st == IDLE and not _held:
		stop()


func stop() -> void:
	if st != OFF:
		_tell(0)
		if st >= IDLE:
			combat.sound(&"play", ["saw_brake", null, 0.7])
		_go(OFF)
	_held = false


## The key for the reload. True = there is nothing more to do.
func reload() -> bool:
	if st == STUCK:
		if _stuck_until == INF:
			_stuck_until = _now + 1.2
			combat.tell({"t": "reload", "w": Arsenal.CHAINSAW})
			combat.sound(&"play", ["saw_brake", null, 0.8, 0.35, null, 0.8])
		return true
	stop()
	return false


func cancel() -> void:
	stop()
	flat = 0.0
	meets = {}
	_silence()


func _go(next: int) -> void:
	if next == st:
		return
	if st in [REVS, CUTS] and next == IDLE:
		combat.sound(&"play", ["saw_brake", null, 0.55])
	st = next
	if next < REVS or next == STUCK:
		meets = {}
		_since = 0.0
		done = 0.0
	if next != STUCK:
		_stuck_until = INF


func _tell(act: int, more := {}) -> void:
	_n += 1
	var eye := combat.view
	combat.tell({"t": "saw", "n": _n, "act": act, "o": Combat.point(eye.origin), "d": Combat.unit(-eye.basis.z.normalized()), "a": snappedf(line(), 0.001)}.merged(more))


## The line of the bar on the screen: a quarter = it stands.
func line() -> float:
	return PI / 2.0 * (1.0 - flat)


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_now += dt
	_wet = maxf(0.0, _wet - dt)
	_free = maxf(0.0, _free - dt)
	if st != OFF and not _may():
		stop()
	if st == PULL and _pull.ok != null and _now >= _pull.from + _pull.s:
		if _pull.ok:
			_go(IDLE)
			combat.sound(&"play", ["saw_catch", null, 1.0])
			hands.jolt(Vector3(0.0, 0.25, 0.1))
		else:
			_go(OFF)
			_held = false
			combat.fx_call(&"particles", [{"n": 5, "p": _exhaust(), "v": -combat.view.basis.z * 0.5, "spread": 0.3, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a5a5e, "alpha": 0.5, "size": [0.05, 0.35], "life": 1.0, "drag": 2.0}])
			combat.note([{"icon": "chainsaw"}, {"icon": "click"}], combat.text("saw.again"))
	var wants := _held and runs() and st != STUCK
	var turns := wants and combat._aim_held
	flat = move_toward(flat, 1.0 if turns else 0.0, dt / FLAT_S)
	if wants:
		if st == IDLE:
			_go(REVS)
			_next = 0.0
		if _now >= _next:
			_next = maxf(_next + EACH, _now + 0.04)
			_report()
		_work(dt)
	elif st in [REVS, CUTS]:
		_go(IDLE)
	_smoke(dt)
	_sing()
	_page.queue_redraw()


## What the bar meets now, told to the server.
func _report() -> void:
	var was := meets
	meets = {} if _free > 0.0 else look()
	if meets.is_empty() or was.is_empty() or was.kind != meets.kind or was.get("id") != meets.get("id"):
		_since = 0.0
		done = 0.0
		if meets and meets.kind != "hard":
			_bite()
	_go(CUTS if meets and meets.kind != "hard" else REVS)
	var more := {}
	match meets.get("kind", ""):
		"z":
			more = {"z": [meets.id, ZombieKinds.wire(meets.part)], "tip": meets.tip}
			combat.world.module(&"zombies").saw(meets.id, meets.part, meets.at, meets.plane, meets.way, _since, _since == 0.0)
			_wet = 20.0
		"p":
			more = {"p": meets.id}
		"door":
			more = {"door": [int(meets.town), meets.id]}
		"th":
			more = {"th": [meets.id, meets.need]}
		"tr":
			more = {"tr": [meets.id, meets.wide, meets.y, meets.long]}
		"hard":
			_hard += EACH
			if _hard >= HARD_S and meets.metal:
				more = {"hard": true}
	if meets.get("kind", "") != "hard":
		_hard = 0.0
	_tell(3, more)


func _bite() -> void:
	hands.jolt(Vector3(0.0, -0.35, -0.5))
	var player := combat.world.player
	if player.on_floor and not player.prone:
		player.velocity += Vector3(-combat.view.basis.z.x, 0, -combat.view.basis.z.z).normalized() * 0.9      # about 0.12 m
	_view_debt = DIP * float(Options.opts.shake) / 100.0


## The first thing in the way of the bar.
func look() -> Dictionary:
	var world := combat.world
	var eye := combat.view
	var o := eye.origin
	var d := -eye.basis.z.normalized()
	var a := line()
	var far := REACH
	var out := {}
	var hit := combat.trace.reach(o, d, REACH)
	var leaf := world.ray(o, o + d * REACH, Site.LAYER_DOORS)
	if leaf and (hit.is_empty() or o.distance_to(leaf.position) < hit.dist):      # a bullet goes through the hole in a leaf, the bar does not
		hit = {"position": leaf.position, "normal": leaf.normal, "dist": o.distance_to(leaf.position), "door": leaf.door, "thing": -1, "body": leaf.collider,
			"surface": combat.trace._door_surface(leaf.door) if leaf.door >= 0 else leaf.surface}
	if hit:
		far = hit.dist
		out = _solid(hit)
		if hit.body.has_meta("log"):
			var t: Object = world.module(&"plants").trees.by_id.get(hit.body.get_meta("log"))
			if t and t.down:
				out = {"kind": "tr", "id": t.id, "at": hit.position, "normal": hit.normal, "wide": clampi(roundi(200.0 * t.r), 1, 200), "y": 5, "long": roundi(t.h * 10.0), "plant": t}
	var plants := world.module(&"plants")
	if plants:
		var trunk: Array = plants.trees.through(o, o + d * far)
		if trunk:
			far = trunk[0].s
			var t: Object = trunk[0].t
			out = {"kind": "tr", "id": t.id, "at": o + d * far, "normal": -d, "wide": clampi(roundi(200.0 * t.r), 1, 200), "y": clampi(roundi(trunk[0].y * 10.0), 1, 30), "long": roundi(t.h * 10.0), "plant": t}
		elif out.is_empty() or out.kind == "hard":
			var lies: Dictionary = plants.falls.lying(o, d, far)
			if lies:
				far = lies.s
				out = {"kind": "tr", "id": lies.t.id, "at": o + d * far, "normal": Vector3.UP, "wide": clampi(roundi(200.0 * lies.t.r), 1, 200), "y": 5, "long": roundi(lies.t.h * 10.0), "plant": lies.t}
	var zombies := world.module(&"zombies")
	var best := far
	if zombies:
		for id: int in zombies.all:
			var z: Zombie = zombies.all[id]
			if z.body == null or z.draw.distance_squared_to(o) > 9.0:
				continue
			for fan: Vector2 in FANS:
				var way := (d + eye.basis.x * fan.x + eye.basis.y * fan.y).normalized()
				var h: Dictionary = z.body.raycast(o, way, best)
				if h and h.dist < best:
					best = h.dist
					out = {"kind": "z", "id": id, "part": h.part, "at": h.position, "tip": h.dist > REACH - TIP and h.part in ["head", "chest"], "plane": Katana.plane_of(o, d, a), "way": Katana.way_of(d, a)}
	var players := world.module(&"players")
	if players:
		var h: Dictionary = players.hit(o, o + d * best)
		if h:
			out = {"kind": "p", "id": h.id, "at": h.position, "normal": -d}
	return out


func _solid(hit: Dictionary) -> Dictionary:
	var out := {"kind": "hard", "at": hit.position, "normal": hit.normal, "surface": hit.surface, "metal": hit.surface in ["metal", "steel"], "id": 0}
	var town: Variant = hit.body.get_meta("town_door") if hit.body.has_meta("town_door") else null
	if hit.surface == "wood" and (hit.door >= 0 or town):
		return out.merged({"kind": "door", "town": town != null, "id": town.key if town else hit.door, "need": town.blows() if town else combat.world.site.doors[hit.door].blows}, true)
	var territory := combat.world.module(&"territory")
	var thing: int = hit.thing
	if territory and thing >= 0 and hit.surface == "wood" and territory.thing_strength(thing) > 0.0:
		return out.merged({"kind": "th", "id": thing, "need": territory.thing_strength(thing)}, true)
	return out


## What flies while it cuts.
func _work(dt: float) -> void:
	if meets.is_empty():
		return
	_since += dt
	if _view_debt > 0.0:
		var part := minf(_view_debt, DIP * dt / 0.10)
		_view_debt -= part
		combat._turn(0.0, -part)
	_chips -= dt
	if _chips > 0.0:
		return
	_chips = 0.05
	var back := combat.view.basis.z
	match meets.kind:
		"door", "th":
			_dust(meets.at, back, 0xb48a58, 5)
			done = clampf(_since / (0.35 * maxf(1.0, float(meets.need))) if meets.kind == "door" else _since * 250.0 / maxf(1.0, float(meets.need)), 0.0, 1.0)
		"tr":
			_dust(meets.at, back, 0xd2ab72, 9)
			done = combat.world.module(&"plants").falls.saw_part(meets.plant, combat.view.origin, _since)
		"hard":
			hands.jolt(Vector3(randf_range(-0.12, 0.12), 0.10, 0.18))
			if meets.metal or meets.surface in ["stone", "concrete", "brick", "plaster", "asphalt", "tile"]:
				combat.fx_call(&"particles", [{"n": 7, "p": meets.at, "dir": (meets.normal + back * 0.5).normalized(), "cone": 0.8, "speed": [1.5, 6.0], "tile": ZombieEffects.Tile.SPARK, "color": 0xffb060, "size": 0.006, "life": 0.3, "gravity": 1.0, "stretch": 0.05, "additive": true, "alpha": 3.0}])


func _dust(at: Vector3, back: Vector3, color: int, n: int) -> void:
	combat.fx_call(&"particles", [{"n": n, "p": at, "jitter": 0.03, "dir": (back + Vector3.DOWN * 0.45).normalized(), "cone": 0.38, "speed": [1.5, 4.8], "tile": ZombieEffects.Tile.CHIP, "color": color, "size": 0.009, "life": 1.3, "gravity": 1.0, "drag": 0.9, "spin": 14.0, "hold": true}])
	combat.fx_call(&"particles", [{"n": 1, "p": at, "v": back * 1.3 + Vector3.DOWN * 0.3, "spread": 0.5, "tile": ZombieEffects.Tile.DUST, "color": color, "alpha": 0.30, "size": [0.03, 0.20], "life": 0.7, "drag": 2.5}])


func _exhaust() -> Vector3:
	return combat.view * (hands.saw * Vector3(-0.024, -0.151, -0.35))


## Blue smoke of the exhaust: a puff at each beat of the idle, a stream while the chain runs.
func _smoke(dt: float) -> void:
	_puff -= dt
	if not runs() or _puff > 0.0 or combat.hands.gun == null or not combat.hands.visible:
		return
	var hard := st in [REVS, CUTS]
	_puff = 0.045 if hard else 0.11
	var out := combat.view.basis * (hands.saw.basis * Vector3(-0.8, 0.5, -0.4))
	combat.fx_call(&"particles", [{"n": 1, "p": _exhaust(), "v": out * (1.1 if hard else 0.45) + Vector3.UP * 0.25, "spread": 0.12, "tile": ZombieEffects.Tile.SMOKE, "color": 0x8a8f98, "alpha": 0.55 if hard else 0.42, "size": [0.03, 0.30], "life": 1.0, "drag": 2.2}])


## The engine is one loop at a time; its pitch goes with the work.
func _sing() -> void:
	var title: String = SOUNDS.get(st, "")
	if st == CUTS and meets.get("kind", "") in ["door", "th", "tr"]:
		title = "saw_wood_loop"
	if title != _voice_of:
		_silence()
		var audio := combat.world.module(&"audio")
		if title and audio and audio.has_method("voice"):
			_voice = audio.voice(title, null, {"loop": true, "fade": 0.09})
			if _voice:
				_voice_of = title
	if _voice:
		_voice.rate(1.0 + 0.012 * sin(_now * 7.0) - (0.07 * minf(1.0, _since / 0.12) if st == CUTS else 0.0) + (0.10 if _free > 0.0 else 0.0))


func _silence() -> void:
	if _voice:
		_voice.stop(0.12)
	_voice = null
	_voice_of = ""


# ---------------------------------------------------------------- the picture

## After FirstPerson.update, while the hands are free for it.
func show_hands(dt: float) -> void:
	var pull := clampf((_now - _pull.from) / _pull.s, 0.0, 1.0) if st == PULL else -1.0
	var shake: float = [0.0, 0.0, 0.30, 0.55, 1.0, 0.35][st]
	hands.thrust = lerpf(hands.thrust, clampf(combat.view.origin.distance_to(meets.at) - 0.98, 0.0, 0.30) if cuts() and meets.has("at") else 0.0, 1.0 - exp(-dt * 12.0))
	hands.show_saw(dt, 1.0 if st in [REVS, CUTS] else 0.0, flat, pull, shake, 1.0 if cuts() else 0.0, not combat._reload.is_empty())
	var gun := combat.hands.gun
	if gun == null:
		return
	var fast := st in [REVS, CUTS]
	var odd := fast and Engine.get_process_frames() % 2 == 1
	for row: Array in [["chain", not odd], ["chain_b", odd], ["run", fast], ["blood", _wet > 0.0 and not Options.opts.lessGore]]:
		var part := GunModels.part(gun, row[0])
		if part:
			part.visible = row[1]


## The line of the bar beside the dot, and how far the work is.
func _draw_page() -> void:
	if not holds() or not combat._is_active() or st < IDLE:
		return
	var at := _page.size / 2.0
	var way := Vector2(cos(line()), -sin(line()))
	var color := Color(1, 0.86, 0.55, 0.8) if cuts() else Color(1, 1, 1, 0.45)
	for s: float in [-1.0, 1.0]:
		_page.draw_line(at + way * 9.0 * s, at + way * 20.0 * s, color, 2.0, true)
	if done > 0.0 and cuts():
		_page.draw_arc(at, 26.0, -PI / 2.0, -PI / 2.0 + TAU * done, 40, Color(1, 0.80, 0.35, 0.95), 3.0, true)
	if st == STUCK:
		_page.draw_arc(at, 26.0, 0.0, TAU, 40, Color(0.95, 0.32, 0.22, 0.8), 2.0, true)


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			cancel()
		"sawst":
			_told(ev)
		"zdie":
			if meets.get("kind", "") == "z" and int(ev.z) == meets.id:
				_through()
		"tcut", "crack":
			if meets.get("kind", "") == "tr" and (int(ev.f[0]) if ev.t == "tcut" else int(ev.i)) == meets.id:
				_through()


func _told(ev: Dictionary) -> void:
	combat.ammo[Arsenal.CHAINSAW] = int(ev.fuel)
	var next := int(ev.st)
	match next:
		PULL:
			if st == PULL:
				_pull.s = maxf(float(ev.s), _now - _pull.from + 0.05)
				_pull.ok = bool(ev.ok)
		STUCK:
			if st != STUCK and st != OFF:
				_go(STUCK)
				hands.jolt(Vector3(0.1, 1.5, 0.7))
				combat.sound(&"play", ["saw_clank", null, 1.0])
				combat.note([{"icon": "chainsaw"}, {"icon": "reload"}], combat.text("saw.stuck"))
		OFF:
			if st != OFF and st != PULL:
				_go(OFF)
				_held = false
				if int(ev.fuel) <= 0:
					combat.start_reload(Arsenal.CHAINSAW)
		IDLE:
			if st == STUCK:
				_go(IDLE)


## The two sides part: the bar jumps ahead, and the engine screams.
func _through() -> void:
	meets = {}
	_since = 0.0
	done = 0.0
	_free = BACK
	hands.jolt(Vector3(0.0, 0.25, -1.6))
	_go(REVS)
