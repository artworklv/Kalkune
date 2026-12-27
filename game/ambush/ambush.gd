extends Node
## Ambushes on the road (ambush.js). The server decides where, when and what comes; this page shows it: a bank of fog that
## grows on the way, the air that dies, somebody who breathes, figures that are gone at the second look, a howl from one
## side and an answer from the other. The dead themselves are zombies as all others (module `zombies`).

enum Kind { RING, CHASE, CRAWL, LURE, BLOCK }

const THICK := 0.17                    ## density of the bank in its middle, 1/m: about 15 m of view
const GROW: Dictionary[String, float] = {"omen": 1.0 / 9.0, "howl": 1.0, "fight": 0.5, "end": -1.0 / 7.0}      ## of the density in a second
const FIGURES := 3
const FIGURE_NEAR := 12.0
const PALE := Vector3(0.32, 0.35, 0.37)      ## linear: by day the bank has a part of it
const GLOW := Vector3(0.011, 0.0122, 0.0132)      ## at night the fog is a pale grey
const NEARS: Array[String] = ["amb_breath", "amb_twig", "amb_twig", "amb_whisper"]

class Bank:
	var id: int
	var kind: int
	var at := Vector3.ZERO
	var radius := 0.0
	var phase := ""
	var dense := 0.0
	var from := NAN                    ## the yaw of the side from which they howl

class Figure:
	var body: ZombieBody
	var at: Vector3
	var yaw: float
	var left: float

var all: Dictionary[int, Bank] = {}
var chokes := false                    ## the engine of the own car misses now (module `vehicles`: no throttle)
var inside := 0.0                      ## 0..1: how thick the bank round the own player is

var _world: World
var _net: Node
var _effects: ZombieEffects
var _figures: Array[Figure] = []
var _choke := 3.0
var _sounds := 0.0
var _wisps := 0.0
var _next_figure := 0.0
var _clock := 0.0
var _hum: Object                       ## the voice of the fog
var _weep: Object                      ## the woman who weeps


func setup(world: World) -> void:
	_world = world
	_effects = ZombieEffects.new(world)
	_net = world.module(&"net")
	if _net:
		_net.event.connect(_on_event)
		_net.closed.connect(func(_reason: String) -> void: clear())


func _on_event(ev: Dictionary) -> void:
	if ev.t == "welcome":
		clear()
		for e: Dictionary in ev.get("ambush", []):
			_take(e, true)
	elif ev.t == "ambush":
		_take(ev)


func clear() -> void:
	_drop_figures()
	all.clear()
	_stop(_hum, 0.3)
	_stop(_weep, 0.3)
	_hum = null
	_weep = null
	inside = 0.0
	chokes = false
	var environment := _world.module(&"environment")
	if environment:
		environment.set_bank(Vector3.ZERO, 0.0, Vector3.ZERO, 0.0)


## The points for the maps.
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in all:
		if all[id].phase != "end" and all[id].dense > 0.4:
			out.append({"kind": "fog", "x": all[id].at.x, "z": all[id].at.z})
	return out


func stats() -> Dictionary:
	return {"inside": inside, "figures": _figures.size(), "banks": all.values().map(func(a: Bank) -> Array: return [a.id, a.kind, a.phase, a.dense, a.at.x, a.at.y, a.at.z])}


static func _stop(voice: Object, fade: float) -> void:
	if voice:
		voice.stop(fade)


# ---------------------------------------------------------------- the phases

func _take(e: Dictionary, first := false) -> void:
	var a: Bank = all.get(int(e.id))
	var was := a.phase if a else ""
	if a == null:
		if e.phase == "end":
			return
		a = Bank.new()
		a.id = int(e.id)
		a.dense = 1.0 if first and e.phase != "omen" else 0.0
		all[a.id] = a
		_effects.load_sounds()
		var zombies := _world.module(&"zombies")
		if zombies:
			zombies.horde.load_models()
	a.at = Vector3(e.p[0], e.p[1], e.p[2])
	a.kind = int(e.k)
	a.radius = e.r
	a.phase = e.phase
	a.from = e.from if e.get("from") != null else NAN
	if first or was == a.phase or _away(a) >= 1.6 * a.radius:
		return
	match a.phase:
		"omen":
			_effects.sound("amb_crows", _point(a, 0.5))
			_of_zombies(&"light_lamp")
		"howl":
			_howl(a)
		"fight":
			_drop_figures()
			_title(I18n.text("amb.title"), "bad", I18n.text("amb.k%d" % a.kind))
			_effects.sound("amb_sting")
			_of_zombies(&"daze", [0.12])
		"end":
			_drop_figures()
			if e.get("won", false):
				_title(I18n.text("amb.won"), "win")
				_effects.sound("amb_lift")


func _of_zombies(method: StringName, args: Array = []) -> void:
	var zombies := _world.module(&"zombies")
	if zombies:
		zombies.callv(method, args)


func _title(text: String, mood: String, sub := "") -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.title(text, mood, sub)


## m from the eye to the middle of the bank.
func _away(a: Bank) -> float:
	var eye := _effects.ears()
	return Vector2(eye.x - a.at.x, eye.z - a.at.z).length()


## A point in the bank, `k` of the way to its rim, on a random side.
static func _point(a: Bank, k: float) -> Vector3:
	var w := randf() * TAU
	return a.at + Vector3(cos(w) * a.radius * k, 1.2, sin(w) * a.radius * k)


static func _round(eye: Vector3, near: float, far: float, down: float) -> Vector3:
	var w := randf() * TAU
	var d := randf_range(near, far)
	return eye + Vector3(cos(w) * d, -down, sin(w) * d)


## One voice far off, then the answer from the other side, nearer.
func _howl(a: Bank) -> void:
	var w := a.from if not is_nan(a.from) else randf() * TAU
	var ear := _effects.ears()
	var way := Vector3(-sin(w), 0, -cos(w))
	_effects.sound("amb_howl", ear + way * 38.0)
	_effects.sound("amb_howl", ear - way * 22.0, 0.9, 1.5)
	_of_zombies(&"daze", [0.1])


# ---------------------------------------------------------------- the figures in the fog

## Somebody stands where the look goes, at the edge of what the fog lets through.
func _figure(a: Bank) -> void:
	var zombies := _world.module(&"zombies")
	if zombies == null or not zombies.horde.ready_to_draw or _figures.size() >= FIGURES:
		return
	var camera := get_viewport().get_camera_3d()
	var way := -camera.global_basis.z
	var w := atan2(-way.x, -way.z) + randf_range(-0.7, 0.7)
	var eye := camera.global_position
	var at := eye + Vector3(-sin(w), 0, -cos(w)) * randf_range(17.0, 23.0)
	if Vector2(at.x - a.at.x, at.z - a.at.z).length() > a.radius:
		return
	at.y = _effects.floor_under(at + Vector3.UP, 5.0)
	if not is_finite(at.y):
		return
	var f := Figure.new()
	f.body = zombies.horde.create(0 if randf() < 0.7 else 1, randi_range(0, 3))
	if f.body == null:
		return
	f.body.loop("Idle2" if f.body.has("Idle2") else "Idle1", 1.0, 0.0)
	f.at = at
	f.yaw = w + PI
	f.left = randf_range(1.6, 3.4)
	_figures.append(f)


func _drop_figures() -> void:
	for f in _figures:
		_world.module(&"zombies").horde.dispose(f.body)
	_figures.clear()


## Near, or after a look: nobody was there.
func _move_figures(delta: float) -> void:
	var eye := _effects.ears()
	for i in range(_figures.size() - 1, -1, -1):
		var f := _figures[i]
		f.left -= delta
		var horde: ZombieHorde = _world.module(&"zombies").horde
		if f.left < 0.0 or inside == 0.0 or f.at.distance_to(eye) < FIGURE_NEAR:
			horde.dispose(f.body)
			_figures.remove_at(i)
		else:
			horde.move(f.body, delta, f.at, f.yaw)


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	_clock += delta
	chokes = false
	if all.is_empty():
		return
	var best: Bank = null
	var least := INF
	for id: int in all.keys():
		var a := all[id]
		a.dense = clampf(a.dense + GROW[a.phase] * delta, 0.0, 1.0)
		if a.phase == "end" and a.dense <= 0.0:
			all.erase(id)
			continue
		var d := _away(a) - a.radius
		if d < least:
			least = d
			best = a
	if best == null:
		clear()
		return
	var color := _show(best)
	var k := smoothstep(0.0, 1.0, best.dense)
	inside = clampf(0.3 - least / 14.0, 0.0, 1.0) * k
	if inside <= 0.02:
		inside = 0.0
	_voices(best)
	if inside > 0.0 and best.phase != "end":
		_haunt(best, delta, color)
	_move_figures(delta)


## The bank breathes; at night it is a pale grey, by day the colour of the sky. The own lamp lights it. Returns its colour.
func _show(a: Bank) -> Vector3:
	var environment := _world.module(&"environment")
	if environment == null:
		return PALE
	var day: float = 1.0 - environment.night
	var lit: bool = _net != null and _net.device
	var color: Vector3 = environment.fog_color.lerp(PALE, 0.25 * day) + GLOW * (2.6 if lit else 1.7) * (1.0 - day)
	environment.set_bank(a.at, a.radius * (1.0 + 0.03 * sin(_clock * 0.4)), color, THICK * smoothstep(0.0, 1.0, a.dense))
	return color


func _voices(a: Bank) -> void:
	if inside > 0.0 and _hum == null:
		_hum = _effects.voice("amb_fog_loop", null, {"loop": true, "volume": 0.01})
	if _hum:
		_hum.set_mix(0.9 * inside)
		if inside == 0.0:
			_stop(_hum, 2.0)
			_hum = null
	var zombies := _world.module(&"zombies")
	var lures: bool = a.kind == Kind.LURE and (a.phase in ["omen", "howl"] or (a.phase == "fight" and zombies != null and zombies.lured()))
	if lures and _weep == null:
		_weep = _effects.voice("amb_lure_loop", a.at + Vector3(0, 1.3, 0), {"loop": true, "fade": 1.0})
	elif not lures and _weep:
		_stop(_weep, 0.15)
		_weep = null


## What goes on round the player in the bank.
func _haunt(a: Bank, delta: float, color: Vector3) -> void:
	var eye := _effects.ears()
	if _net and _net.seated:
		_choke -= delta
		if _choke < 0.0:
			_choke = randf_range(2.5, 6.0)
			_effects.sound("amb_engine")
		chokes = _choke > 0.0 and _choke < 0.45
	_sounds -= delta
	if _sounds < 0.0:
		_sounds = randf_range(1.6, 4.2)
		_effects.sound(NEARS.pick_random(), _round(eye, 4.0, 15.0, 0.3))
	_wisps -= delta
	if _wisps < 0.0:
		_wisps = 0.12
		var fx := _world.module(&"fx")
		if fx:
			fx.particles({"n": 1, "p": _round(eye, 3.0, 13.0, randf_range(0.4, 1.3)), "v": Vector3(randf_range(-0.4, 0.4), 0.03, randf_range(-0.4, 0.4)), "tile": fx.SMOKE_BOOK,
				"color": Color(color.x, color.y, color.z).linear_to_srgb().to_rgba32() >> 8, "alpha": 0.13 * inside, "size": [2.2, 4.5], "life": 5.0, "drag": 0.1, "spin": 0.1})
	if a.phase == "omen" and _clock > _next_figure and a.dense > 0.55:
		_next_figure = _clock + randf_range(0.8, 2.4)
		_figure(a)
