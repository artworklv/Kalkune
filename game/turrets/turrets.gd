extends Node3D
## The turrets of the war (#138 to #142). The server owns each one: place, rounds, health, dice, money. This page draws them, turns their heads from the
## messages, sees for those near the player (`turkeep`, `turfire`), and sends what the player does with his hands.
## Contract: README of kalkune-16-server, "The turrets". A server without `welcome.turrets` gets no event of this module.

const KEEP := 1.0                 ## s between two words about the turrets whose ground is here
const KEEP_R := 130.0             ## m
const HAND := 2.4                 ## m from the feet to the middle of a turret; the server permits 2.5
const FLOOR := 1.9
const EYE := 3.2                  ## m from the eye
const BOX := 0.5                  ## m from the middle line to the farthest side of its body
const PRESS := 0.28               ## s: a shorter press opens the menu
const EARLY := 0.05               ## s after the time of the hands the event goes out
const ANSWER := 1.6
const MOTOR := 26.0               ## m: the motor is heard
const MOTORS := 3                 ## at one time
const SMOKE := 60.0               ## m
const SMOKES := 0.4               ## part of the health, less = smoke
const PUFF := 0.12                ## s between two puffs, at least
const GLOW := 7                   ## `GLOW` of fx.gd
const HALO := 0.05                ## s between two lights of a lamp
const FAR_LAMP := 120.0           ## m
const LOW := 0.3                  ## part of the rounds
const HUNGRY := 10.0              ## s between two tones of an empty turret
const RADIO := 60.0               ## s between two lines of the radio
const OWN := 250.0                ## m: the HUD shows an own turret
const NEWS := 0.25                ## s between two looks of the HUD
const FRESH := 12.0               ## s: so long a new wreck throws sparks
const ECHO := 1.2                 ## s: the server repeats a blow that this page showed already
const ARMED := 150.0              ## m: a turret that fires at strangers is on the map of all
const CAR := 3.0                  ## m/s

signal changed(id: int)           ## new, gone, other numbers

var all: Dictionary[int, Turret] = {}
var on := false                   ## the server has turrets
var kinds: Array = []             ## `welcome.turretkinds`
var rules: Dictionary = {}
var cost: Dictionary = {}         ## `welcome.prices.turrets`
var stock: Array = []             ## [[k, rounds, boxes, health], …]
var models: TurretModels
var plan: TurretPlan
var page: TurretPage
var eyes: TurretEyes
var fire: TurretFire
var warns: TurretWarn
var smoke: TurretSmoke
var friends: Array[String] = []   ## names of profiles: their owner is this player
var work := {}                    ## what the own hands do: {g, what, s (needed), t, args}; {} = nothing

var _world: World
var _net: Node
var _effects: ZombieEffects
var _loading := false
var _keep_in := 0.0
var _clock := 0.0
var _press := {}                  ## the use key is down at a turret: {g, t}
var _over := 0                    ## the turret on the view
var _loops: Dictionary[int, Object] = {}
var _puff: Dictionary[int, float] = {}
var _hungry: Dictionary[int, float] = {}
var _shine: Dictionary[int, float] = {}
var _radio_at := -INF
var _hud_in := 0.0
var _fell: Dictionary[int, float] = {}      ## turret -> s of its fall
var _cars: Dictionary[int, float] = {}      ## vehicle -> s until its next blow counts
var _built := 0                   ## the turret that the own player builds
var _blows: Dictionary[int, float] = {}      ## zombie of this page -> s of its last blow at a turret
var _sent := {}                   ## the last event that waits for an answer: {what, g, s}


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	_effects = ZombieEffects.new(world)
	eyes = TurretEyes.new(world)
	fire = TurretFire.new(world)
	warns = TurretWarn.new(world, self)
	smoke = TurretSmoke.new()
	add_child(smoke)
	plan = TurretPlan.new(world, self)
	add_child(plan)
	page = TurretPage.new(world, self)
	add_child(page)
	if _net:
		_net.event.connect(take)
		_net.closed.connect(func(_reason: String) -> void: clear())
	var territory := world.module(&"territory")
	if territory and territory.has_signal("tile_loaded"):
		territory.tile_loaded.connect(func(_key: String, rect: Rect2) -> void:
			for t: Turret in all.values():
				if rect.grow(2.0).has_point(Vector2(t.place.x, t.place.z)):
					_stand(t))
	var destruction := world.module(&"destruction")
	if destruction and destruction.has_signal("crater_made"):
		destruction.crater_made.connect(func(at: Vector3, radius: float, _bowl: float, _kind: int) -> void:
			for t: Turret in all.values():
				if at.distance_to(t.at()) < radius + 1.0:
					_stand(t))
	var players := world.module(&"players")
	if players:
		players.died.connect(func(_by: int, _w: int, _s: float) -> void:
			page.close()
			stop())
		players.revived.connect(func() -> void: warns.born())


func ground() -> WorksGround:
	return _builder().ground


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	if ev.t != "welcome" and not on:
		return
	var t: Turret = all.get(int(ev.g)) if ev.get("g") is float or ev.get("g") is int else null
	match ev.t:
		"welcome":
			clear()
			on = ev.get("turrets") is Array and ev.get("turretkinds") is Dictionary and ev.get("prices") is Dictionary and ev.prices.get("turrets") is Dictionary
			if not on:
				Shops.set_turrets([], 0)
				return
			kinds = ev.turretkinds.kinds
			rules = ev.turretkinds.rules
			cost = ev.prices.turrets
			eyes.rules = TurretEyes.DEFAULTS.merged(rules, true)
			for e: Dictionary in ev.turrets:
				_put(e, true)
			warns.born()
			_tell_shops()
			_keep_in = 0.0
		"turret":
			for e: Dictionary in ev.list:
				_put(e)
		"turs":
			for row: Array in ev.l:
				_numbers(row)
		"turgone":
			_remove(int(ev.g), str(ev.get("why", "")))
		"turstock":
			stock = ev.list
			_tell_shops()
			page.draw()
			if not stock.is_empty():
				load_models()
		"noturret":
			_refused(str(ev.why), int(ev.g) if ev.get("g") != null else 0)
		"turhand":
			if t:
				var who := int(ev.id)
				if ev.on:
					t.hands[who] = true
				else:
					t.hands.erase(who)
					if _net and who == _net.my_id and work.get("g", 0) == t.id and not work.get("sent", false):
						stop(false)
				if t.body:
					t.body.open_lid(ev.on and not t.wreck())
				if ev.on and _net and who != _net.my_id:
					_sound("kpvt_cover", t.at() + Vector3.UP, 0.7)
		"turown":
			for row: Array in ev.l:
				if all.has(int(row[0])):
					all[int(row[0])].keeper = int(row[1])
		"turaim":
			if t:
				var had := t.target
				t.target = int(ev.z)
				if t.target and not had and t.body:
					_sound("tur_alert", t.at() + Vector3.UP * 1.3)
		"turshot":
			if t:
				var z := int(ev.get("z", 0))
				var who := int(ev.get("id", 0))      # a burst at a player (#143)
				if z:
					t.target = z
				t.n = maxi(0, t.n - ceili(float(ev.h.size()) / maxf(1.0, float(t.kind.get("pellets", 1)))))
				fire.burst(t, z, ev.h, who)
		"turhit":
			if t and _clock - _blows.get(int(ev.z), -INF) > ECHO:
				_struck(t, int(ev.z))
		"turwarn":
			if t:
				warns.warn(t, int(ev.id), float(ev.left), _net.my_id if _net else 0)
		"friends":
			friends.assign(ev.l)
			page.draw()


func clear() -> void:
	for id: int in all.keys():
		_remove(id, "")
	on = false
	stock = []
	work = {}
	_press = {}
	_built = 0
	_sent = {}
	friends = []
	eyes.clear()
	fire.clear()
	warns.clear()
	smoke.clear()
	_blows.clear()
	page.close()
	stop(false)
	_show_hud()


func _put(e: Dictionary, first := false) -> void:
	var id := int(e.id)
	var t: Turret = all.get(id)
	var fresh := t == null
	if fresh:
		t = Turret.new()
	var was := t.st
	var old := t.at() if not fresh else Vector3.INF
	t.take(e, kinds)
	all[id] = t
	if t.body and t.body.k != t.k:
		t.body.queue_free()
		t.body = null
	_stand(t)
	if fresh:
		load_models()
		_dress(t)
		if t.me and t.st == &"building" and not first:
			_built = id
			var builder := _builder()
			if builder:
				builder.end()
			_hold()
	elif old.y - t.at().y > 0.15:      # the ground opened under it
		_fell[id] = old.y - t.at().y
	if t.body:
		t.body.paint(t.own)
	if not fresh and was != t.st:
		_turned(t, was)
	_tell_shops()
	changed.emit(id)
	page.draw()


func _numbers(row: Array) -> void:
	var t: Turret = all.get(int(row[0]))
	if t == null:
		return
	var was := t.st
	var hp := t.hp
	var n := t.n
	if t.numbers(row):
		_turned(t, was)
	if t.hp < hp:
		t.hurt_at = _clock
	if t.n > n + 1 and t.body:
		_sound("ar_bolt", t.at() + Vector3.UP, 0.8)
	changed.emit(t.id)
	page.draw()


func _remove(id: int, why: String) -> void:
	var t: Turret = all.get(id)
	if t == null:
		return
	all.erase(id)
	if _loops.has(id):
		_loops[id].stop()
		_loops.erase(id)
	for list: Dictionary in [_puff, _hungry, _shine, _fell]:
		list.erase(id)
	if t.body:
		if why == "taken":
			_sound("bipod", t.at() + Vector3.UP * 0.5, 0.8)
		t.body.queue_free()
	if work.get("g", 0) == id:
		stop(false)
	if _built == id:
		_built = 0
	if t.me and why in ["lost", "away"]:
		_note([_pic(t.k), {"text": I18n.text("turret.gone." + why), "cls": "bad"}])
	if page.of == id:
		page.close()
	_tell_shops()
	changed.emit(id)


## Another state: what the player hears and reads of it.
func _turned(t: Turret, was: StringName) -> void:
	var at := t.at() + Vector3.UP
	match t.st:
		&"wreck":
			_sound("heavy_hit_metal", at)
			_sound("collapse", at, 0.25, 0.1, 1.5)
			_effects.particles({"n": 14, "p": at, "dir": Vector3.UP, "cone": 1.4, "speed": [2.0, 6.0], "tile": ZombieEffects.Tile.SPARK, "color": 0xffb050, "alpha": 2.0, "size": 0.02, "life": [0.3, 0.9], "gravity": 1.0, "stretch": 0.05, "additive": true})
			if t.me:
				_feed([_pic(t.k), {"icon": "skull", "cls": "bad"}, {"text": I18n.text("turret.down", {"name": t.called()}), "cls": "bad"}])
				if t.place.distance_to(_world.player.global_position) > OWN:      # he is far away: the place in words
					var sectors := _world.module(&"sectors")
					var s: Variant = sectors.row(sectors.sector_at(t.place)) if sectors else null
					_radio(I18n.text("turret.radio.down", {"name": t.called(), "place": s.name if s else ""}))
		&"hot":
			_sound("smoke_start", at, 1.0, 0.0, 1.5)
		&"empty":
			_sound("dry_fire", at)
			_hungry[t.id] = 0.6
			if t.me and _clock - _radio_at > RADIO:
				_radio_at = _clock
				_radio(I18n.text("turret.radio.empty", {"name": t.called()}))
		&"scan":
			if was == &"building":
				_sound("tur_chirp", at)
				_sound("ar_bolt", at)
				if _built == t.id:
					_built = 0
					stop(false)
			elif was in [&"wreck", &"off", &"empty"]:
				_sound("tur_chirp", at)


## A zombie that this page moves strikes a turret: the blow shows at the contact of its arm, and not after the way to the server and back.
func _own_blow(ev: Dictionary) -> void:
	if ev.t != "zhit" or not is_turret(int(ev.id)) or not all.has(int(ev.id)):
		return
	_blows[int(ev.z)] = _clock
	_struck(all[int(ev.id)], int(ev.z))


func _struck(t: Turret, id: int) -> void:
	t.hurt_at = _clock
	if t.body == null:
		return
	var zombies := _world.module(&"zombies")
	var z: Zombie = zombies.all.get(id) if zombies else null
	t.body.hit(t.at() - z.draw if z else Vector3.ZERO, 1.0 if z and z.boss() else 0.45)
	var at := t.at() + Vector3(0, 0.95, 0)
	var way := (z.draw - t.at()).normalized() if z else Vector3.UP
	at += way * 0.2
	_sound("heavy_hit_metal" if z and z.boss() else "hit_metal", at, 1.0, 0.0, randf_range(0.62, 0.8))
	var fx := _world.module(&"fx")
	if fx and at.distance_to(_effects.ears()) < SMOKE:
		fx.sparks(at, (way + Vector3.UP).normalized(), 7, [2.0, 6.0], 0.02)
	if z and z.boss():
		_effects.quake(at, 0.12)


## The words of a refusal. A quick press can come to the server a little early: no word of it.
func _refused(why: String, g: int) -> void:
	var what: String = _sent.get("what", "")
	_sent = {}
	if g and work.get("g", 0) == g:
		stop(false)
	if g == 0 and what != "friend":
		_built = 0
		var builder := _builder()
		if builder and builder.refuse(StringName(why)):
			return
	if why == "wait" and what == "":
		return
	page.refuse(says(why, what))
	if not page.visible:
		_note([{"text": says(why, what), "cls": "bad"}])
	_sound("shop_no")


static func says(why: String, what := "") -> String:
	var own := "turret.why.%s.%s" % [what, why]
	var key := own if what and I18n.has(own) else "turret.why." + why
	return I18n.text(key if I18n.has(key) else "turret.why.ground")


# ---------------------------------------------------------------- the models and the ground

func load_models() -> void:
	if models or _loading:
		return
	_loading = true
	models = await TurretModels.open(_world)
	for t: Turret in all.values():
		if t.body:
			t.body.queue_free()
			t.body = null
		_dress(t)


func _dress(t: Turret) -> void:
	t.body = TurretBody.new(models, t.k)
	t.body.solid.set_meta("turret", t.id)
	t.body.position = t.at()
	t.body.clicked.connect(func(title: String, level: float, rate: float) -> void:
		_sound(title, t.at() + Vector3.UP, level, 0.0, rate))
	add_child(t.body)
	t.body.paint(t.own)


## On the ground of this page, when that is near the height of the server.
func _stand(t: Turret) -> void:
	var y: float = WorksGround.land(_world, t.place + Vector3.UP * 0.2)[0]
	t.ground = y if not is_nan(y) and absf(y - t.place.y) <= 1.0 else NAN
	if t.body and not _fell.has(t.id):
		t.body.position = t.at()


# ---------------------------------------------------------------- each frame

func _physics_process(delta: float) -> void:
	var zombies := _world.module(&"zombies")      # it starts after this module
	if zombies and zombies.get("brain") and not zombies.brain.says.is_connected(_own_blow):
		zombies.brain.says.connect(_own_blow)
	if not on or all.is_empty() or _net == null or _net.mode != "play" or not _net.alive:
		return
	for hit in eyes.step(delta, all, _net.my_id):
		_net.send({"t": "turfire", "g": hit.x, "z": hit.y})
	warns.step(delta, _net)
	_ram(delta)


func _process(delta: float) -> void:
	if not on:
		return
	_clock += delta
	_keep(delta)
	_work(delta)
	if all.is_empty():
		warns.show(0)
		smoke.clear()
		_show_hud()
		return
	var camera := _world.player.camera if _world.player else null
	if camera == null:
		return
	var eye := camera.global_position
	var zoom := tan(deg_to_rad(camera.fov) / 2.0) / tan(deg_to_rad(36.0))
	var zombies := _world.module(&"zombies")
	var now: float = _net.server_time() if _net else _clock
	for id in all:
		var t := all[id]
		var z: Zombie = zombies.all.get(t.target) if zombies and t.target else null
		var aim: Vector3 = z.draw + TurretEyes.chest(z) if z else Vector3.INF
		if z == null and t.aims:
			var there: Variant = warns.person(t.aims.keys()[0])
			if there != null:
				aim = there
		t.body.step(delta, t, now, aim, eye, zoom)
		if _fell.has(id):
			_fell[id] = maxf(0.0, _fell[id] - delta * 4.0)
			t.body.position = t.at() + Vector3.UP * _fell[id]
			if _fell[id] == 0.0:
				_fell.erase(id)
				_sound("heavy_hit_earth", t.at())
		_breathe(delta, t, eye)
		_halo(delta, t, eye)
		_laser(t, z)
	warns.show(_net.my_id if _net else 0)
	fire.step(delta)
	smoke.step(delta, camera.global_transform)
	_motors(eye)
	_hud_in -= delta
	if _hud_in <= 0.0:
		_hud_in = NEWS
		_show_hud()


## This page has the ground at these turrets: the server selects its keeper from such pages. Also an empty list: it says that this page knows turrets,
## and zombies can hunt one then. A hidden tab has no frames, so it is silent.
func _keep(delta: float) -> void:
	_keep_in -= delta
	if _keep_in > 0.0 or _net == null or _net.mode != "play":
		return
	_keep_in = KEEP
	var list: Array[int] = []
	var territory := _world.module(&"territory")
	for id in all:
		var t := all[id]
		if list.size() < 32 and not t.wreck() and t.place.distance_to(_world.player.position) < KEEP_R and not is_nan(t.ground) and (territory == null or territory.ready_at(t.place.x, t.place.z)):
			list.append(id)
	_net.send({"t": "turkeep", "l": list})


## Smoke of a broken one, of a hot gun, sparks of a wreck, the tone of an empty one.
func _breathe(delta: float, t: Turret, eye: Vector3) -> void:
	if t.st == &"empty":
		_hungry[t.id] = _hungry.get(t.id, 0.0) - delta
		if _hungry[t.id] <= 0.0:
			_hungry[t.id] = HUNGRY
			_sound("tur_low", t.at() + Vector3.UP * 1.3)
	var broken := t.health() < SMOKES or t.wreck()
	if not broken and t.st != &"hot" or t.at().distance_to(eye) > SMOKE:
		return
	_puff[t.id] = _puff.get(t.id, 0.0) - delta
	if _puff[t.id] > 0.0:
		return
	var fx := _world.module(&"fx")
	if t.st == &"hot":
		_puff[t.id] = PUFF
		if fx:
			fx.wisp(t.body.muzzle(), 1.0)
		return
	var worst := clampf(1.0 - t.health() / SMOKES, 0.0, 1.0)
	_puff[t.id] = 0.2 if t.wreck() else lerpf(0.5, 0.25, worst)
	var at := t.at() + Vector3(0, 0.75 if t.wreck() else 1.1, 0)
	smoke.puff(at, 1.0 if t.wreck() else 0.5 * worst)
	if _clock - t.hurt_at < FRESH and randf() < 0.06:
		_sound("spark", at, 0.6)
		if fx:
			fx.sparks(at, Vector3.UP, 6, [1.0, 4.0], 0.016)


## The light round the lamp, from the particles that are there: it is seen from far, most of all at night.
func _halo(delta: float, t: Turret, eye: Vector3) -> void:
	_shine[t.id] = _shine.get(t.id, 0.0) - delta
	if t.body.lit <= 0.0 or _shine[t.id] > 0.0 or t.body.level < 0:
		return
	_shine[t.id] = HALO
	var environment := _world.module(&"environment")
	var dark: float = environment.night if environment else 0.0
	var at := t.body.mark("lamp").origin
	var far := at.distance_to(eye)
	if dark < 0.1 or far > FAR_LAMP:      # by day the lamp alone: the particles would be one more pipeline
		return
	_effects.particles({"p": at + at.direction_to(eye) * 0.04, "tile": GLOW, "color": 0x3cff5a if t.st == &"scan" else 0xff7a1a, "alpha": 0.35 + 0.9 * dark, "size": 0.12 + 0.10 * dark + far * 0.004, "size_jitter": 0.0, "life": [HALO * 1.6, HALO * 1.6], "drag": 0.0, "additive": true})


## The red line of the marksman from the first sight of a target.
func _laser(t: Turret, z: Zombie) -> void:
	if z == null or not t.kind.get("first", false) or t.st != &"scan" or t.body.level < 0:
		return
	var weapons := _world.module(&"weapons")
	if weapons and weapons.get("devices"):
		var from := t.body.mark("laser").origin
		var way := t.body.ahead()
		weapons.devices.show_device(t.id, true, from, from + way * 0.35, way, false)


## The motors that are heard: the nearest that turn.
func _motors(eye: Vector3) -> void:
	var audio := _world.module(&"audio")
	if audio == null:
		return
	var near: Array[Turret] = []
	for t: Turret in all.values():
		if absf(t.body.speed) > 0.12 and t.at().distance_to(eye) < MOTOR:
			near.append(t)
	near.sort_custom(func(a: Turret, b: Turret) -> bool: return a.at().distance_squared_to(eye) < b.at().distance_squared_to(eye))
	near.resize(mini(near.size(), MOTORS))
	for id: int in _loops.keys():
		if not near.any(func(t: Turret) -> bool: return t.id == id):
			_loops[id].stop()
			_loops.erase(id)
			if all.has(id):
				_sound("turret_stop", all[id].at() + Vector3.UP, 0.35, 0.0, 1.5)
	for t in near:
		if not _loops.has(t.id):
			var loop: Object = audio.loop("turret_loop", t.at() + Vector3.UP)
			if loop == null:
				continue
			_loops[t.id] = loop
		var part := clampf(absf(t.body.speed) / deg_to_rad(float(t.kind.turn)), 0.0, 1.0)
		_loops[t.id].move(t.at() + Vector3.UP)
		_loops[t.id].rate(1.15 + 0.5 * part)
		_loops[t.id].gain(0.16 + 0.34 * part)


## A vehicle of this page that drives into one: the server takes its speed.
func _ram(delta: float) -> void:
	for c: int in _cars.keys():
		_cars[c] -= delta
		if _cars[c] <= 0.0:
			_cars.erase(c)
	var vehicles := _world.module(&"vehicles")
	if vehicles == null:
		return
	for v: Object in vehicles.list:
		if v == null or not v.is_mine() or _cars.has(v.c):
			continue
		var before: Vector3 = v.body.was
		if Vector2(before.x, before.z).length() < CAR:
			continue
		for t: Turret in all.values():
			if t.wreck() or t.at().distance_squared_to(v.position) > 36.0:
				continue
			var q: Vector3 = v.body.global_transform.affine_inverse() * (t.at() + Vector3.UP * 0.5)
			var half: Vector3 = v.kind.half
			if absf(q.x) < half.x + 0.45 and absf(q.z - v.kind.box_z) < half.z + 0.45 and before.dot(t.at() - v.position) > 0.0:
				_cars[v.c] = 1.0
				_net.send({"t": "turcar", "g": t.id, "c": v.c, "v": snappedf(Vector2(before.x, before.z).length(), 0.01)})
				break


# ---------------------------------------------------------------- the hands

func _may() -> bool:
	var player := _world.player
	var weapons := _world.module(&"weapons")
	return on and _net != null and _net.mode == "play" and _net.alive and not _net.seated and player.on_foot() and (weapons == null or weapons.alive)


func reaches(t: Turret) -> bool:
	var feet := _world.player.global_position
	return Vector2(t.place.x - feet.x, t.place.z - feet.z).length() <= HAND and absf(t.place.y - feet.y) <= FLOOR


## What the use key does at the turret on the view: a short press opens the menu, a held one fills and repairs.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	_over = 0
	var builder := _builder()
	if not on or all.is_empty() or work or page.visible or builder and builder.mode != WorksBuilder.OFF or not _may():
		return {}
	var way := from.direction_to(to)
	var least := EYE
	for id in all:
		var t := all[id]
		if t.st == &"building" or not reaches(t):
			continue
		var pair := Geometry3D.get_closest_points_between_segments(from, from + way * EYE, t.at() + Vector3.UP * 0.2, t.at() + Vector3.UP * 1.35)
		var d := from.distance_to(pair[0])
		if pair[0].distance_to(pair[1]) < 0.42 and d < least:
			least = d
			_over = id
	if _over == 0:
		return {}
	var t := all[_over]
	var parts := _parts(t)
	var words := parts.filter(func(p: Variant) -> bool: return p is String or p is Dictionary and p.has("text")).map(func(p: Variant) -> String: return p if p is String else p.text)
	# the box that stops the eye is before its middle line
	return {"dist": minf(maxf(0.0, least - BOX), from.distance_to(to)), "parts": parts, "text": " · ".join(words), "use": press.bind(_over)}


## "Broom 1 · 12/40 · 63 % · hold: 187 Ls"
func _parts(t: Turret) -> Array:
	var bill := t.bill(cost)
	if t.wreck():
		return [_pic(t.k, "ban"), t.called(), {"text": I18n.text("turret.hold.wreck", {"price": Shops.price(bill.wreck)})}]
	var out: Array = [_pic(t.k), t.called(), "%d/%d" % [t.n, t.kind.box], "%d %%" % ceili(100.0 * t.health())]
	if t.box > 0 and t.n < int(t.kind.box) and _fights(t):      # what lies there is paid
		out.append(I18n.text("turret.hold.box", {"n": t.box}))
	elif bill.fill + bill.fix > 0:
		out.append(I18n.text("turret.hold", {"price": Shops.price(bill.fill + bill.fix)}))
	return out


func _fights(t: Turret) -> bool:
	var sectors := _world.module(&"sectors")
	var s: Variant = sectors.row(sectors.sector_at(t.place)) if sectors else null
	return s != null and s.st in sectors.FIGHTS


func press(id: int) -> void:
	if not all.has(id):
		return
	var t := all[id]
	var bill := t.bill(cost)
	if not t.wreck() and bill.fill + bill.fix == 0:      # nothing to do for a held key
		page.open(id)
		return
	_press = {"g": id, "t": 0.0}
	if not begin("use", id, {"fill": true, "fix": true}):
		_press = {}


## The hands start: `what` = use, take, turn. The event goes out when the server has counted the time.
func begin(what: String, id: int, args := {}) -> bool:
	var t: Turret = all.get(id)
	if t == null or not _may() or not reaches(t):
		page.refuse(says("far"))
		return false
	if work:
		stop()
	var needs: float = {"use": rules.repair_s if t.wreck() else rules.fill_s, "take": rules.take_s, "turn": rules.turn_s}[what]
	work = {"g": id, "what": what, "s": needs, "t": 0.0, "args": args}
	_net.send({"t": "turhand", "g": id, "on": true})
	if t.body and what == "use" and not t.wreck():
		t.body.open_lid(true)
	_hold()
	return true


## The hands go away. `tell` = the server hears it.
func stop(tell := true) -> void:
	if work:
		var t: Turret = all.get(work.g)
		if tell and _net and not work.get("sent", false):
			_net.send({"t": "turhand", "g": work.g, "on": false})
		if t and t.body and t.hands.is_empty():
			t.body.open_lid(false)
	work = {}
	_press = {}
	var builder := _builder()
	if builder:
		builder.rest_hands()
	page.draw()


## It has the key, the wheel and the hands.
func _builder() -> WorksBuilder:
	var works := _world.module(&"works")
	return works.builder if works else null


## The gun goes down, the hands work.
func _hold() -> void:
	var builder := _builder()
	if builder:
		builder.work_metal()


func _work(delta: float) -> void:
	if _sent:
		_sent.s -= delta
		if _sent.s <= 0.0:
			_sent = {}
	if _built and all.has(_built):
		if not _may():
			_built = 0
			stop(false)
		return
	if work.is_empty():
		return
	var t: Turret = all.get(work.g)
	if t == null or not _may() or not reaches(t):
		stop()
		return
	work.t += delta
	if _press:
		_press.t += delta
		var held: bool = Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)
		if not held:
			var short: bool = _press.t < PRESS
			var id: int = _press.g
			stop()
			if short:
				page.open(id)
			return
	if work.t >= float(work.s) + EARLY and not work.get("sent", false):
		work.sent = true
		_sent = {"what": work.what, "g": work.g, "s": ANSWER}
		match work.what:
			"use":
				_net.send({"t": "turuse", "g": work.g}.merged(work.args))
			"take":
				_net.send({"t": "turtake", "g": work.g})
			"turn":
				_net.send({"t": "turturn", "g": work.g, "yaw": work.args.yaw})
		_sound("ak_mag_in", null, 0.8)
		stop(false)
		return
	var hud := _world.module(&"hud")
	if hud and not page.visible:
		hud.hint(&"use", [&"wait", "%d %%" % int(100.0 * work.t / work.s)], I18n.text("turret.works"))


## 0..1 of the present work of the hands at turret `id`, −1 = none.
func progress(id: int) -> float:
	return clampf(work.t / work.s, 0.0, 1.0) if work.get("g", 0) == id else -1.0


## A friend of the owner is no stranger for his turrets.
func befriend(title: String, yes: bool) -> void:
	_sent = {"what": "friend", "g": 0, "s": ANSWER}
	_net.send({"t": "friend", "name": title, "on": yes})


func set_mode(id: int, mode: String) -> void:
	_sent = {"what": "mode", "g": id, "s": ANSWER}
	_net.send({"t": "turset", "g": id, "mode": mode})


func set_title(id: int, title: String) -> void:
	_net.send({"t": "turset", "g": id, "name": title})


func send_back(id: int) -> void:
	_net.send({"t": "turback", "g": id})


# ---------------------------------------------------------------- for the other modules

## How many turrets of kind `k` lie in the stock.
func stocked(kind: int) -> int:
	return stock.filter(func(row: Array) -> bool: return int(row[0]) == kind).size()


## Turret `id` as the zombies see it, null = it is gone or a wreck.
func prey(id: int) -> ZombieBrain.Prey:
	var t: Turret = all.get(id)
	if t == null or t.wreck():
		return null
	var out := ZombieBrain.Prey.new()
	out.id = id
	out.alive = true
	out.folk = true
	out.thing = true
	out.feet = t.at()
	out.eye = 0.8
	return out


## `at` is on land that the horde has, or that players take back now.
func held(at: Vector3) -> bool:
	var sectors := _world.module(&"sectors")
	var s: Variant = sectors.row(sectors.sector_at(at)) if sectors else null
	return s != null and s.st in ["held", "contested"]


static func is_turret(id: int) -> bool:
	return id >= 59000 and id <= 59255


## The boxes for `Occlusion`: what a house hides is not drawn.
func bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for t: Turret in all.values():
		if t.body:
			out.append(t.body)
	return out


## The own ones on the whole map, those of others in the sector of the player.
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not on or _net == null or _net.mode != "play":
		return out
	var sectors := _world.module(&"sectors")
	var here: String = sectors.sector_at(_world.player.position) if sectors else ""
	for t: Turret in all.values():
		var armed := TurretWarn.hunts(t) and not t.wreck()
		var far := t.place.distance_to(_world.player.position)
		if not t.me and here != "" and sectors.sector_at(t.place) != here and not (armed and far < ARMED):
			continue
		out.append({"kind": "turret" if t.me else "turret_other", "x": t.place.x, "z": t.place.z, "name": t.called(), "icon": _pic(t.k), "yaw": t.yaw,
			"arc": deg_to_rad(float(t.kind.arc)), "range": float(t.kind.range), "sign": "wreck" if t.wreck() else "empty" if t.st == &"empty" else "armed" if armed else "", "note": I18n.text("turret.map.armed") if armed else ""})
	return out


func stats() -> Dictionary:
	return {"on": on, "stock": stock, "loaded": models != null, "work": work, "fired": fire.fired if fire else 0, "loops": _loops.size(),
		"list": all.values().map(func(t: Turret) -> Dictionary: return {"id": t.id, "k": t.k, "own": t.own, "me": t.me, "name": t.title, "p": ZombieBrain.rounded(t.at()), "yaw": t.yaw, "st": String(t.st), "hp": t.hp, "n": t.n, "box": t.box,
			"mode": t.mode, "aims": t.aims.keys(), "target": t.target, "keeper": t.keeper, "kills": t.kills, "turn": snappedf(t.body.turn, 0.001) if t.body else null, "level": t.body.level if t.body else -1})}


# ---------------------------------------------------------------- small helpers

static func _pic(k: int, cls := "") -> Variant:
	var title: String = ["tur_sg", "tur_mg", "tur_mk"][clampi(k, 0, 2)]
	return {"icon": title, "cls": cls} if cls else StringName(title)


func _tell_shops() -> void:
	var rows: Array = []
	for i in kinds.size():
		if kinds[i].get("for_sale", true) and i < cost.kinds.size() and i < 3:
			rows.append({"id": str(cost.kinds[i].item), "price": int(cost.kinds[i].price), "k": i, "max": int(rules.owned)})
	Shops.set_turrets(rows, stock.size() + all.values().filter(func(t: Turret) -> bool: return t.me).size())
	var people := _world.module(&"people")
	if people and people.shop_open():
		people.shop_page.draw()


func _sound(title: String, at: Variant = null, level := 1.0, delay := 0.0, rate := 1.0) -> void:
	_effects.sound(title, at, level, delay, rate)


func _note(parts: Array) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.note(parts)


func _feed(parts: Array) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.feed(parts)


func _radio(words: String) -> void:
	var people := _world.module(&"people")
	if people and people.get("page"):
		people.page.show_line(I18n.text("radio"), words, true)
	_sound("call_radio")


## The own turrets near: only while something is wrong or the sector fights.
func _show_hud() -> void:
	var hud := _world.module(&"hud") if _world else null
	if hud == null or hud.get("turrets") == null:
		return
	var rows: Array[Dictionary] = []
	if on and _may():
		var feet := _world.player.global_position
		for t: Turret in all.values():
			if not t.me or t.st == &"building" or t.place.distance_to(feet) > OWN:
				continue
			var hurt := _clock - t.hurt_at < 6.0
			var low := t.rounds() < LOW
			if not (low or hurt or t.wreck() or t.health() < SMOKES or _fights(t)):
				continue
			var way := t.at() - feet
			rows.append({"k": t.k, "n": t.n, "low": low, "empty": t.st == &"empty", "wreck": t.wreck(), "health": t.health(), "bad": hurt or t.health() < SMOKES,
				"turn": snappedf(wrapf(atan2(-way.x, -way.z) - _world.player.yaw, -PI, PI), 0.12)})
	hud.turrets.show_rows(rows)
