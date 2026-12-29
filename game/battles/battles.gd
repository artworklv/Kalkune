extends Node3D
## The battles that a player sees and hears from far away (#155). The server sends each step of a fight in numbers (`battle`), FarBattle
## makes a list of events from it, and this module shows them by the clock of the server: flashes, tracers, a glow, smoke, figures, sounds.
## The nearest battle has all, two more only light and sound. Within 250 m of the strongpoint the live fight shows itself. Shots and
## blasts of players far away get the same light, and a zombie that is too far for its body is a card. A group of the horde on its way
## (FarMarch) walks as figures too.

const LIVE := 250.0                ## m from the strongpoint, as `AREA` of the server
const FLAME := 220.0               ## m: nearer a survivor shows the flame of his gun himself
const WAIT := 1.5                  ## s: so long the figures stay within that, until the server tells that the fight is live
const CARDS := Vector2(570.0, 620.0)      ## m: the cards fade out
const BODY := 214.0                ## m: nearer a zombie has its body (`ZombieHorde.FAR` is 220)
const FADE := 0.4                  ## s
const FAR := 2000.0                ## m: no light and no sound from farther
const LIGHT := 2200.0              ## m: the faintest light in clear air, as far as the server tells of a battle
const SHELL := 1100.0              ## m: farther light is drawn here (sparks.gdshader)
const MOST := 3
const SKIP := 0.5                  ## s without a frame: what happened then does not show
const LEAVES := 1.2                ## s that a figure waits for its zombie
const SAME := 3.0                  ## m between a figure and its zombie
const FALL := 0.7
const LIES := 6.0
const COLUMN := 60.0               ## s of fight before the smoke stands
const COLUMN_HIGH := 50.0          ## m
const PUFF := 0.4                  ## s
const LOOK := 1.0                  ## s between two looks at what hides a battle
const DAY := 0.35                  ## the part of the light by day
## sound: from, to (m), its volume at the ears at 250 m
const SOUNDS: Dictionary[String, Array] = {
	"shot_far": [250, 1500, 0.025], "nade_blast_far": [250, 2000, 0.06], "call_fight_far": [700, 2000, 0.06], "siege_howl": [250, 1200, 0.06], "z_scream": [250, 1200, 0.035],
	"amb_howl": [250, 1200, 0.04], "amb_crows": [250, 900, 0.02], "z_death": [250, 700, 0.014], "z_death_f": [250, 700, 0.014], "z_attack": [250, 700, 0.014],
	"call_shout_m": [250, 500, 0.014], "call_shout_f": [250, 500, 0.014],
}
const SLOW := 0.6                  ## s after a step in which the next one can still come over a slow link
## The survivors of a call for help shoot until somebody comes: each of them once in so many s.
const CALL := 8.0
const CALL_NEAR := 110.0           ## m: from here on the server lets them fight
const CALL_FAR := 1300.0
const HORDE := [250.0, 900.0, 0.03]

## A place that shines: what hides it, and the light of the last moment.
class Spot:
	extends RefCounted
	var at: Vector3
	var power := 0.0
	var horizon := -INF            ## the lowest height there that the eye sees
	var hidden := false            ## … is over the heads
	var look_in := 0.0
	var fired := -INF              ## the last shot
	var carpet_in := 0.0

class Fight:
	extends RefCounted
	var now: FarBattle             ## the step that shows
	var next: FarBattle
	var sp: Vector3
	var from: Vector3
	var walks: Array[FarBattle.Walk] = []
	var spot := Spot.new()
	var i := 0                     ## the next event
	var last := 0.0                ## s of the step at the last frame
	var shown := 0.0               ## 0..1: the figures
	var near := 0.0                ## s within LIVE
	var gone := false
	var puff_in := 0.0
	var column := false            ## the smoke stands
	var horde: Object

	func flat(p: Vector3) -> Vector2:
		return Vector2(p.x, p.z)

	func walk(k: int) -> FarBattle.Walk:
		while walks.size() <= k:
			walks.append(FarBattle.Walk.new(walks.size(), now.seed, from.x, from.z, sp.x, sp.z))      # the server has the same 32 bits
		return walks[k]

## A figure whose fight is live now: it waits for its zombie.
class Leaver:
	extends RefCounted
	var fight: Fight
	var k: int
	var alpha: float
	var age := 0.0

class Card:
	extends RefCounted
	var at: Vector3
	var k: int
	var alpha := 0.0
	var right := true
	var born := 0                  ## ms
	var figure := false            ## it was a figure of the numbers

class Fallen:
	extends RefCounted
	var at: Vector3
	var k: int
	var right: bool
	var born: float

var fights: Dictionary[String, Fight] = {}
var sparks := BattleSparks.new()
var figures := BattleFigures.new()
var spots: Array[Spot] = []          ## of shots and blasts of players
var relief: BattleRelief
var march := FarMarch.new()

var _world: World
var _net: Node
var _leavers: Array[Leaver] = []
var _cards: Dictionary[int, Card] = {}      ## by the number of the zombie
var _fallen: Array[Fallen] = []
var _offset := INF                   ## the clock of the server − that of the page
var _eye := Vector3.ZERO
var _right := Vector3.RIGHT
var _zoom := 1.0
var _night := 0.0
var _cover := 0.0
var _sky := ""
var _sight := FAR                    ## m: how far tracers and flashes are seen in this weather
var _glow_sight := FAR
var _haze := 1.0                     ## the glow in thick fog is weak
var _shots := 0
var _called: Dictionary[int, int] = {}      ## survivor of a call -> his last round
var _frame_at := 0                   ## ms


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	add_child(sparks)
	add_child(figures)
	if _net:
		_net.event.connect(_on_event)


func warm_up() -> void:
	await Shaders.grains(self, _world.player.camera, [], [sparks.material, figures.material])


# ---------------------------------------------------------------- the server

## The time of the server that the page shows, 0.1 s behind; the way of the link counts, so that two pages show the same. After a lost
## link its last clock goes on.
func clock() -> float:
	var own := Time.get_ticks_usec() / 1e6
	var time: float = _net.time if _net else INF
	if is_finite(time):
		_offset = time + maxf(_net.ping, 0.0) / 2000.0 - own
	return own + _offset


func _on_event(ev: Dictionary) -> void:
	if Time.get_ticks_msec() - _frame_at > 2000:      # a hidden tab: nothing changes the volume of a loop
		for id in fights:
			_hush(fights[id])
		march.hush()
	match ev.t:
		"welcome":
			_clear()
			if ev.get("war") is Dictionary:
				for b: Dictionary in ev.war.get("battles", []):
					_start(b)
		"battle":
			_start(ev)
		"battleoff":
			_stop(ev)
		"march":
			if march.take(ev):
				_load()
				_warn()
		"war":
			if ev.get("rows"):
				for id in fights:
					fights[id].gone = true
		"shot":
			var from := _vec(ev.o)
			far_shot(from, from + _vec(ev.d) * 100.0)
		"rocket":
			_far_blast(_vec(ev.o), 2.5)
		"boom", "gblast":
			if int(ev.get("k", 0)) != 2:             # not a cloud of smoke
				_far_blast(_vec(ev.p), 9.0)
		"blast":
			_far_blast(_vec(ev.p), 16.0)
		"zdie":
			_drop(int(ev.z))


static func _vec(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _clear() -> void:
	for id in fights:
		_hush(fights[id])
	fights.clear()
	spots.clear()
	_leavers.clear()
	_cards.clear()
	_fallen.clear()
	march.clear()
	sparks.sparks.clear()
	_offset = INF


## A group came near: one line says how many, how far, and what a player can do.
func _warn() -> void:
	var people := _world.module(&"people")
	if people == null:
		return
	people.page.show_line(I18n.text("radio"), I18n.text("march.line", {"n": march.n}), true)
	var audio := _world.module(&"audio")
	if audio:
		audio.play("call_radio" if audio.has("call_radio") else "light_click")


func map_marks() -> Array[Dictionary]:
	return march.map_marks()


func _start(ev: Dictionary) -> void:
	var step := FarBattle.new(ev)
	var f: Fight = fights.get(step.sector)
	if f == null or f.gone or f.now.seed != step.seed:
		var sectors := _world.module(&"sectors")
		var s: Sectors.Sector = sectors.row(step.sector) if sectors else null
		if s == null or step.from >= s.breach.size():
			return
		if f:
			_hush(f)
		f = Fight.new()
		f.sp = s.sp
		f.from = _vec(s.breach[step.from])
		f.spot.at = f.sp + Vector3(0, 3, 0)
		f.now = step
		fights[step.sector] = f
		_load()
	else:
		if f.next:
			_turn(f)
		f.next = step


func _stop(ev: Dictionary) -> void:
	var f: Fight = fights.get(ev.sec)
	if f == null:
		return
	if ev.why == "live":
		var time := clock()
		if f.shown > 0.0 and is_finite(time):
			for k in mini(FarBattle.FIGURES, f.now.left(time - f.now.at)):
				var one := Leaver.new()
				one.fight = f
				one.k = k
				one.alpha = f.shown
				_leavers.append(one)
		_hush(f)
		fights.erase(ev.sec)
	else:
		f.gone = true


## The sounds and the heights come with the first battle.
func _load() -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.load_siege()
	var territory := _world.module(&"territory")
	if relief or territory == null:
		return
	relief = BattleRelief.new(PackedByteArray())
	var bytes: PackedByteArray = await Files.fetch("models/town_relief.bin")
	relief = BattleRelief.new(bytes)
	var map := _world.module(&"map")
	if map:
		for h in map.world_map.houses:
			for ring: Array in h.rings:
				relief.add_ring(ring, h.height)
	relief.add_houses(get_tree(), territory.meta.houses)


func _hush(f: Fight) -> void:
	if f.horde:
		f.horde.stop(2.0)
		f.horde = null


## The survivors of a call shoot by the clock of the server, so all pages hear the same.
func _hear_calls(time: float) -> void:
	var folk := _world.module(&"folk")
	var people := _world.module(&"people")
	var audio := _world.module(&"audio")
	if folk == null or people == null or folk.all.is_empty():
		_called.clear()
		return
	for id: int in folk.all:
		var n: Survivor = folk.all[id]
		var call: Quests.Quest = people.quests.list.get(n.quest) if n.quest else null
		if call == null or call.over > 0.0 or call.step.get("type") != "reach" or n.state in ["down", "dead", "ride", "follow"]:
			_called.erase(id)
			continue
		var t := time + CALL * FarBattle.part(id, 0, 0)
		var turn := floori(t / CALL)
		# three rounds of his turn, 0.35 s apart
		var number := turn * 3 + clampi(floori((t - turn * CALL - (CALL - 1.5) * FarBattle.part(id, turn, 1)) / 0.35), -1, 2)
		var was: int = _called.get(id, number)
		_called[id] = number
		var d := n.position.distance_to(_eye)
		if number <= was or number - was > 1 or d < CALL_NEAR or d > CALL_FAR:
			continue
		var from := n.position + Vector3(0, 1.6, 0)
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * FarBattle.part(id, turn, 2))
		if audio:
			audio.shot(n.weapon, from)
		far_shot(from, from + way * 30.0 + Vector3.UP * 4.0)


# ---------------------------------------------------------------- shots and blasts of players and survivors

func _spot(at: Vector3) -> Spot:
	for s in spots:
		if s.at.distance_squared_to(at) < 200.0 * 200.0:
			return s
	var out := Spot.new()
	out.at = at
	spots.append(out)
	_load()
	return out


## A shot that is too far for the flame of a gun.
func far_shot(from: Vector3, to: Vector3) -> void:
	var d := from.distance_to(_eye)
	if d < FLAME or d > FAR or not is_finite(clock()):
		return
	var spot := _spot(from)
	_shots += 1
	_shoot(spot, from, from.direction_to(to), _shots % FarBattle.TRACER == 0, _shots % 30 == 0, clock(), randf())
	_carpet(spot)


func _far_blast(at: Vector3, size: float) -> void:
	var d := at.distance_to(_eye)
	if d >= LIVE and d <= FAR and is_finite(clock()):
		var spot := _spot(at)
		sparks.blast(at + Vector3(0, 1, 0), clock(), spot, size)
		spot.power += size / 9.0


# ---------------------------------------------------------------- the events of a step

func ground(x: float, z: float, other: float) -> float:
	var territory := _world.module(&"territory")
	var y: float = territory.ground(x, z) if territory else NAN
	if is_nan(y) and relief:
		y = relief.at(x, z)
	return other if is_nan(y) else y


func _foot(f: Fight, k: int, time: float) -> Vector3:
	var p := f.walk(k).at(time)
	return Vector3(p.x, ground(p.x, p.y, f.sp.y), p.y)


func _muzzle(f: Fight, gun: int) -> Vector3:
	var to := f.flat(f.from - f.sp).angle() + (gun - 1.5) * 0.8
	var at := f.sp + Vector3(cos(to), 0, sin(to)) * (4.0 + gun)
	return Vector3(at.x, ground(at.x, at.z, f.sp.y) + 1.4, at.z)


func _shoot(spot: Spot, from: Vector3, way: Vector3, bright: bool, glances: bool, time: float, luck: float) -> void:
	sparks.flash(from, time, spot)
	spot.power += 0.14
	spot.fired = time
	if not bright:
		return
	# to the ground, as the bullets that miss
	var length := 0.0
	var lands := false
	while length < 700.0 and not lands:
		length += 12.0
		var p := from + way * length
		lands = p.y < ground(p.x, p.z, spot.at.y - 3.0)
	var bounce := Vector3.ZERO
	if lands and glances:
		var up := deg_to_rad(lerpf(10.0, 40.0, luck))
		var flat := Vector3(way.x, 0, way.z).normalized().rotated(Vector3.UP, 0.5 * (fmod(luck * 7.0, 1.0) - 0.5))
		bounce = flat * cos(up) + Vector3.UP * sin(up)
	sparks.tracer(from, way, length, bounce, time, spot)


func _show(f: Fight, e: FarBattle.Event, full: bool) -> void:
	var time := f.now.at + e.at
	match e.kind:
		FarBattle.SHOT:
			var from := _muzzle(f, e.gun)
			var luck := FarBattle.part(f.now.seed, 9000 + f.now.step, e.n)
			var way := from.direction_to(_foot(f, e.k, time) + Vector3(0, 1.1, 0))
			way = way.rotated(Vector3.UP, 0.05 * (luck - 0.5))
			_shoot(f.spot, from, way, e.n % FarBattle.TRACER == 0, e.n / FarBattle.TRACER % 6 == f.now.step % 6, time, luck)
			_say("shot_far", from, f.spot, 0.85, 0.94 + 0.06 * e.gun)
			if e.first:
				_carpet(f.spot)
		FarBattle.KILL:
			if full and f.shown > 0.0 and e.n <= FarBattle.FIGURES:
				var one := Fallen.new()
				one.at = _foot(f, e.k, time)
				one.k = e.k
				one.right = (f.sp - f.from).dot(_right) >= 0.0
				one.born = time
				_fallen.append(one)
		FarBattle.GRENADE:
			var at := _foot(f, e.k, time) + Vector3(0, 0.5, 0)
			sparks.blast(at, time, f.spot)
			f.spot.power += 1.0
			_say("nade_blast_far", at, f.spot)
		FarBattle.DEATH:
			_say("z_death_f" if e.k % 3 == 1 else "z_death", _foot(f, e.k, time), f.spot)
		FarBattle.ATTACK:
			_say("z_attack", f.sp, f.spot)
		FarBattle.SHOUT:
			_say("call_shout_m" if e.n else "call_shout_f", f.sp, f.spot)
		FarBattle.HOWL:
			_say("siege_howl", f.from, f.spot)
		FarBattle.CRY:
			_say("amb_howl" if e.n == 1 else "z_scream", _foot(f, e.k, time), f.spot)
		FarBattle.CROWS:
			_say("amb_crows", f.sp + Vector3(0, 12, 0), f.spot)


# ---------------------------------------------------------------- the sounds

## The part of a sound at `d` m, 0 = it is not heard; it falls slowly, the air makes it dull (audio.js).
static func loudness(title: String, d: float) -> float:
	var row: Array = SOUNDS[title]
	if d < row[0] or d > row[1]:
		return 0.0
	return row[2] * (LIVE / d) ** 0.3 * (1.0 - smoothstep(0.85 * row[1], row[1], d))


func _say(title: String, at: Vector3, spot: Spot, level := 1.0, rate := 1.0) -> void:
	var audio := _world.module(&"audio")
	var loud := loudness(title, at.distance_to(_eye)) * level
	if audio and loud > 0.0:
		audio.far(title, at, loud, spot.hidden, rate)


## The far fight as a carpet: only while somebody fires.
func _carpet(spot: Spot) -> void:
	if spot.carpet_in <= 0.0:
		spot.carpet_in = 5.0
		_say("call_fight_far", spot.at, spot, smoothstep(700.0, 1000.0, spot.at.distance_to(_eye)))


func _hear_horde(f: Fight, d: float, n: int) -> void:
	var audio := _world.module(&"audio")
	var loud: float = HORDE[2] * minf(1.0, n / 18.0) * smoothstep(HORDE[1], 0.7 * HORDE[1], d) if d >= HORDE[0] else 0.0
	if audio == null or loud <= 0.0 and f.horde == null:
		return
	if loud <= 0.0:
		_hush(f)
		return
	if f.horde == null:
		f.horde = audio.voice("z_horde_loop", f.from, {"loop": true, "volume": 0.0, "cut": 900.0, "outdoor": true})
	if f.horde:
		f.horde.set_mix(loud * d / 36.0 * (0.6 if f.spot.hidden else 1.0), 700.0 if f.spot.hidden else 1500.0, 1.0)
		f.horde.move(f.from.lerp(f.sp, 0.5), 1.0)


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	if _world == null:
		return
	var sectors := _world.module(&"sectors")
	if sectors:
		sectors.tell_due()
	_frame_at = Time.get_ticks_msec()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_eye = camera.global_position
	var time := clock()
	if is_finite(time):
		_hear_calls(time)
	var zombies := _world.module(&"zombies")
	_zoom = maxf(1.0, tan(deg_to_rad(37.5)) / tan(deg_to_rad(camera.fov) / 2.0))
	march.walk(delta)
	if march.n == 0 and fights.is_empty() and spots.is_empty() and _leavers.is_empty() and _fallen.is_empty() and _cards.is_empty() and not _any_far(zombies):
		if sparks.visible or figures.visible:
			sparks.visible = false
			figures.visible = false
		return
	_right = camera.global_basis.x
	_weather()
	sparks.begin()
	figures.begin()
	if is_finite(time):
		var order := fights.values()
		order.sort_custom(func(a: Fight, b: Fight) -> bool: return a.sp.distance_squared_to(_eye) < b.sp.distance_squared_to(_eye))
		for n in order.size():
			_step(order[n], n, time, delta)
		_draw_fallen(time)
		_draw_leavers(time, delta, zombies)
		sparks.step(time, delta, _light)
	march.show(self, _eye, _right, time if is_finite(time) else 0.0, delta)
	_draw_zombies(delta, zombies)
	for i in range(spots.size() - 1, -1, -1):
		_shine(spots[i], delta)
		if spots[i].power < 0.001 and spots[i].carpet_in <= 0.0:
			spots.remove_at(i)
	sparks.finish()
	figures.finish()


func _any_far(zombies: Node) -> bool:
	if zombies:
		for id: int in zombies.all:
			if zombies.all[id].draw.distance_to(_eye) > BODY * _zoom:
				return true
	return false


func _weather() -> void:
	var environment := _world.module(&"environment")
	if environment == null:
		_night = 1.0
		return
	_night = environment.night
	var fog := maxf(environment.fog, 1e-4)
	_sight = minf(LIGHT, 6.0 / fog)
	_glow_sight = clampf(9.0 / fog, 400.0, LIGHT)
	_haze = clampf(0.015 / fog, 0.2, 1.0)
	if environment.weather != _sky:
		_sky = environment.weather
		for w: Dictionary in environment.WEATHERS:
			if w.id == _sky:
				_cover = w.cover


## The part of the light of a spark at `at` that comes to the eye. Nearer than the shell the picture itself hides it.
func _light(at: Vector3, spot: Spot) -> float:
	var d := at.distance_to(_eye)
	if d > SHELL and spot and at.y < spot.horizon:
		return 0.0
	return (1.0 - smoothstep(0.75 * _sight, _sight, d)) * lerpf(DAY, 1.0, _night)


func _shine(s: Spot, delta: float) -> void:
	s.carpet_in -= delta
	s.look_in -= delta
	if s.look_in <= 0.0:
		s.look_in = LOOK * randf_range(0.8, 1.2)      # not all battles in one frame
		s.horizon = relief.hidden_below(_eye, s.at) if relief else -INF
		s.hidden = s.horizon > s.at.y + 1.0
	s.power = minf(3.0, s.power * exp(-delta / 0.3))
	var d := s.at.distance_to(_eye)
	var k := minf(1.0, s.power) * _night * (1.0 + 0.6 * _cover) * (1.0 - smoothstep(0.75 * _glow_sight, _glow_sight, d))
	if k > 0.01 and d >= LIVE:
		# over the roofs and the hills that hide the place
		var at := Vector3(s.at.x, maxf(s.at.y + 30.0 + 20.0 * _cover, minf(s.horizon, _eye.y + 0.6 * d)), s.at.z)
		sparks.draw(at, at, BattleSparks.GLOW, lerpf(260.0, 420.0, minf(1.0, s.power)), 0.0, BattleSparks.EMBER * (0.25 * k * _haze))


func _turn(f: Fight) -> void:
	f.now = f.next
	f.next = null
	f.i = 0
	f.last = 0.0


func _step(f: Fight, n: int, time: float, delta: float) -> void:
	if f.next and time >= f.next.at:
		_turn(f)
	if not f.now.ready:
		f.now.prepare()
	elif f.next:
		f.next.prepare()
	var t := time - f.now.at
	var d := f.flat(f.sp).distance_to(f.flat(_eye))
	f.near = f.near + delta if d < LIVE else 0.0
	var over := t > f.now.s + (0.0 if f.now.end else SLOW) or f.gone
	var full := n == 0
	var shows := full and not over and f.near < WAIT and not (f.now.end and t > 0.9 * f.now.s)
	f.shown = move_toward(f.shown, 1.0 if shows else 0.0, delta / FADE)
	if over:
		_hear_horde(f, INF, 0)
		if f.shown <= 0.0 and (f.gone or t > f.now.s + 1.5):
			fights.erase(f.now.sector)
			return
	if n >= MOST:
		_hear_horde(f, INF, 0)
	if not f.now.ready:
		return
	# the events since the last frame
	var events := f.now.events
	if t - f.last > SKIP:
		while f.i < events.size() and events[f.i].at < t:
			f.i += 1
	f.last = maxf(f.last, t)
	while f.i < events.size() and events[f.i].at <= t:
		if n < MOST and d >= LIVE and not f.gone:
			_show(f, events[f.i], full)
		f.i += 1
	if n >= MOST:
		return
	_shine(f.spot, delta)
	if over:
		return
	var left := f.now.left(t)
	_hear_horde(f, d, left)
	if d >= LIVE:
		_smoke(f, (f.now.step - 1) * f.now.s + t, delta)
	if f.shown > 0.0 and d < CARDS.y + 100.0:
		var right := (f.sp - f.from).dot(_right) >= 0.0
		for k in mini(FarBattle.FIGURES, left):
			_draw_figure(f, k, time, f.shown, right)


# ---------------------------------------------------------------- the figures

func _range(at: Vector3) -> float:
	return 1.0 - smoothstep(CARDS.x, CARDS.y, at.distance_to(_eye))


func _draw_figure(f: Fight, k: int, time: float, alpha: float, right: bool) -> void:
	var walk := f.walk(k)
	var p := walk.at(time)
	if time > walk.looked + 0.25 or p.z < 0.5:      # the ground under who walks changes slowly
		walk.looked = time
		walk.ground = ground(p.x, p.y, f.sp.y)
	var at := Vector3(p.x, walk.ground, p.y)
	# it goes away at the wall and comes again at the breach place
	figures.draw(at, k, time, alpha * _range(at) * clampf(minf(p.z, p.w) / FADE, 0.0, 1.0), right)


func _draw_fallen(time: float) -> void:
	for i in range(_fallen.size() - 1, -1, -1):
		var one := _fallen[i]
		var t := time - one.born
		if t > LIES:
			_fallen.remove_at(i)
		elif t >= 0.0:
			var u := minf(1.0, t / FALL)
			figures.draw(one.at, one.k, 0.0, _range(one.at) * minf(1.0, LIES - t), one.right, u * u)


## The fight is live now: each figure goes on until its zombie stands there, and the card of that zombie takes its place.
func _draw_leavers(time: float, delta: float, zombies: Node) -> void:
	for i in range(_leavers.size() - 1, -1, -1):
		var one := _leavers[i]
		one.age += delta
		if one.age > LEAVES:
			one.alpha -= delta / FADE
		var right := (one.fight.sp - one.fight.from).dot(_right) >= 0.0
		if one.alpha <= 0.0:
			_leavers.remove_at(i)
			continue
		var at := _foot(one.fight, one.k, time)
		var best := 0
		var least := SAME * SAME
		for id: int in zombies.all if zombies else {}:
			var z: Zombie = zombies.all[id]
			var d := Vector2(z.draw.x - at.x, z.draw.z - at.z).length_squared()
			if d >= least or z.body == null and z.draw.distance_to(_eye) <= BODY * _zoom:
				continue
			# the server tells of its zombies before it ends the numbers
			var card: Card = _cards.get(id)
			if card == null or not card.figure and Time.get_ticks_msec() - card.born < 2000:
				best = id
				least = d
		if best:
			var card := Card.new()
			card.k = one.k
			card.at = zombies.all[best].draw
			card.alpha = one.alpha
			card.right = right
			card.figure = true
			_cards[best] = card
			_leavers.remove_at(i)
		else:
			_draw_figure(one.fight, one.k, time, one.alpha, right)


## A zombie that is too far for its body is a card.
func _draw_zombies(delta: float, zombies: Node) -> void:
	if zombies == null:
		return
	for id: int in zombies.all:
		var z: Zombie = zombies.all[id]
		var d := z.draw.distance_to(_eye)
		var far := d > BODY * _zoom and d < CARDS.y and z.mode != ZombieKinds.Mode.HIDDEN and z.mode != ZombieKinds.Mode.DEAD and z.mode != ZombieKinds.Mode.RISE
		var card: Card = _cards.get(id)
		if card == null:
			if not far or _leavers:            # one of the figures may be its card
				continue
			card = Card.new()
			card.k = id % 60
			card.at = z.draw
			card.born = Time.get_ticks_msec()
			_cards[id] = card
		card.alpha = move_toward(card.alpha, 1.0 if far else 0.0, delta / FADE)
		var side := (z.draw - card.at).dot(_right)
		if absf(side) > 0.002:
			card.right = side > 0.0
		card.at = z.draw
		if card.alpha <= 0.0:
			_cards.erase(id)
		else:
			figures.draw(z.draw, card.k, clock() if is_finite(_offset) else 0.0, card.alpha * _range(z.draw), card.right)
	for id: int in _cards.keys():
		if not zombies.all.has(id):
			_cards.erase(id)


## The zombie of a card died.
func _drop(id: int) -> void:
	var card: Card = _cards.get(id)
	if card == null or not is_finite(_offset):
		return
	var one := Fallen.new()
	one.at = card.at
	one.k = card.k
	one.right = card.right
	one.born = clock()
	_fallen.append(one)
	_cards.erase(id)


# ---------------------------------------------------------------- the smoke

## After a minute of fight a column stands over the place and leans with the wind.
func _smoke(f: Fight, age: float, delta: float) -> void:
	f.puff_in -= delta
	var fx := _world.module(&"fx")
	if age < COLUMN or f.puff_in > 0.0 or fx == null:
		return
	# who comes later finds the column there
	var some := 1 if f.column or age < COLUMN + 2.0 else 30
	f.column = true
	f.puff_in = PUFF
	var environment := _world.module(&"environment")
	var wind: Vector3 = environment.wind if environment else Vector3.ZERO
	var v := Vector3(wind.x, 0, wind.z) * (1.0 + 3.0 * wind.y) + Vector3.UP * 3.6
	var life := COLUMN_HIGH / v.y
	var foot := f.sp.lerp(f.from, 0.2)
	foot.y = ground(foot.x, foot.z, f.sp.y) + 1.0
	# behind a hill only its upper part shows
	var k := minf(1.0, SHELL / foot.distance_to(_eye))
	var low := maxf(0.0, (f.spot.horizon - foot.y) / COLUMN_HIGH) if k < 1.0 else 0.0
	for i in some if low < 1.0 else 0:
		var gone := lerpf(low, 1.0, float(i) / some)
		var at := foot + v * life * gone
		at += Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		fx.smoke(_eye + (at - _eye) * k, v * k, life * (1.0 - gone) + 1.0, (4.0 + 12.0 * gone) * k, 18.0 * k, Color(0.09, 0.086, 0.08), 0.32 * (1.0 - smoothstep(0.4 * _sight, 1.1 * _sight, foot.distance_to(_eye))))


# ---------------------------------------------------------------- for the tests

## The fights: [sector, step, s of the step, the next event, zombies left, figures 0..1, hidden].
func stats() -> Dictionary:
	var time := clock()
	return {"time": time if is_finite(time) else -1.0, "fights": fights.values().map(func(f: Fight) -> Array: return [f.now.sector, f.now.step, snappedf(time - f.now.at, 0.001) if is_finite(time) else -1.0, f.i, f.now.left(time - f.now.at), f.shown, f.spot.hidden]),
		"sparks": sparks.sparks.size(), "drawn": [sparks.multimesh.visible_instance_count, figures.multimesh.visible_instance_count], "leavers": _leavers.size(), "cards": _cards.size()}
