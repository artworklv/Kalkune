class_name FireModule
extends Node3D
## What burns (issue #260): the streams of the flamethrowers, the patches on the ground, burning zombies, players and vehicles.
## The server owns the fuel, the times and the damage (`jet`, `burn`, src/game/fire.rs); this page shows them and tells
## what the own stream meets. All flames are the fire book of `fx`, all light goes through `lamps`: no material of its own.

const SPEED := 30.0                ## m/s of the fuel; its fall and its way with the wind at 12 m, m: as on the server
const FULL := 12.0
const FALL := 0.65
const WIND := 0.8
const REACH: Array[float] = [12.0, 8.0]          ## the narrow and the wide nozzle
const RADIUS: Array[float] = [0.7, 1.1]
const BRACED := 0.4                ## m: the radius when the gun is braced
const VALVE := 0.15                ## s from the trigger to the fuel
const DOWN := 3.0                  ## m that fuel runs down a wall
const LEGS := 4                    ## pieces of the curved way
const MOST := 24                   ## bodies in one report
const NEAR := 45.0                 ## m: full flames; farther away fewer and larger ones
const FAR := 160.0
const DETAILED := 32               ## the nearest fires have full flames
const LIGHTS := 4
const BRAKE := 4.0                 ## 1/s: the air takes the speed of the burning lumps
const FX_GROUND := 17              ## Burn.GROUND and Burn.TALL of fx
const FX_TALL := 18
const LIGHT_APART := 5.0
const LIGHT_FAR := 70.0
const LOOPS := 4
const LOOP_FAR := 55.0
const CORPSE_S := 3.0
const CHAR_S := 3.0
const BEAT_S := 1.5
const BEAT_R := 1.5
const BEAT_MOVE := 0.4
const W := 14                      ## the number of the gun
## The voices are sounds that the game has, with another speed: the flight of a rocket is the roar of a stream, the smoke grenade its hiss,
## the burning car all other fires. [the sound, its speed, its level]
const ROAR: Array = ["rocket_fly_loop", 1.6, 0.4]
const HISS: Array = ["smoke_loop", 1.35, 1.6]
const CRACKLE: Array = ["car_fire_loop", 0.85, 0.7]
const CATCH_FAR := 40.0            ## m: something near catches fire with a whoosh
## s that a zombie loses its head, by its kind; the others go on.
const PANIC: Dictionary[int, float] = {0: 0.8, 1: 0.6, 4: 0.8, 5: 0.6, 6: 1.0}

class Blaze:
	var id := 0
	var at := Vector3.ZERO         ## the feet of the flames
	var tall := 0.0                ## m of a body, 0 = a patch
	var wide := 0.5
	var until := 0.0
	var next := 0.0
	var smoke := 0.0
	var size := 1.0                ## of a flame
	var normal := Vector3.ZERO     ## it burns on a wall
	var hangs := false             ## it burns in the air: a branch, a trunk
	var far := 0.0                 ## m to the eye
	var was := Vector3.ZERO        ## `at` at its last flame, and when: its speed
	var was_t := 0.0
	var body: Object               ## Zombie, RemotePlayer, Vehicle, null = it does not move

class Stream:
	var id := 0
	var own := false
	var from := 0.0
	var muzzle := Vector3.ZERO
	var way := Vector3.FORWARD
	var reach := 12.0
	var radius := 0.7
	var stop := 12.0               ## m to the first solid thing
	var normal := Vector3.ZERO     ## … and its face, ZERO = none
	var look_in := 0.0
	var due := 0.0
	var splash := 0.0
	var smoke := 0.0
	var lit := false               ## the fuel burns: it was heard

var wood: FireWood                 ## the trees, the wooden walls, the fences
var patches: Dictionary[int, Blaze] = {}
var zombies_: Dictionary[int, Blaze] = {}
var people: Dictionary[int, Blaze] = {}
var cars: Dictionary[int, Blaze] = {}
var corpses: Array[Blaze] = []
var streams: Dictionary[int, Stream] = {}

var _world: World
var _now := 0.0
var _lights: Array = []
var _loops: Array[Dictionary] = []
var _lights_in := 0.0
var _beat := {}                    ## {id, t, at}: the own hands beat out flames


func setup(world: World) -> void:
	_world = world
	_now = Time.get_ticks_msec() / 1000.0
	wood = FireWood.new(world, self)
	var net := world.module(&"net")
	if net:
		net.event.connect(take)
	var weapons := world.module(&"weapons")
	if weapons:
		weapons.set(&"fire", self)
	var zombies := world.module(&"zombies")
	if zombies and zombies.get("brain"):
		zombies.brain.fire = self


func warm_up() -> void:
	pass          # its flames are those of `fx`


# ---------------------------------------------------------------- the news

func take(ev: Dictionary) -> void:
	_now = Time.get_ticks_msec() / 1000.0
	match ev.t:
		"welcome":
			clear()
			if ev.get("fires"):
				_burn(ev.fires)
			for id: Variant in ev.get("jets", []):
				_other(int(id), true)
		"jet":
			_other(int(ev.id), ev.on)
		"burn":
			_burn(ev)
		"zdie":
			_died(ev)
		"left", "kill":
			_other(int(ev.id), false)
			people.erase(int(ev.id))
		"rebuild":
			corpses.clear()
			wood.clear()


func clear() -> void:
	for all: Dictionary in [patches, zombies_, people, cars, streams]:
		all.clear()
	corpses.clear()
	if wood:
		wood.clear()


func _burn(ev: Dictionary) -> void:
	wood.take(ev)
	for row: Array in ev.get("p", []):
		var id := int(row[0])
		var b: Blaze = patches.get(id)
		if b == null:
			b = _blaze(id, 0.0, 0.5)
			b.at = Vector3(row[1], row[2], row[3])
			patches[id] = b
			var fx := _world.module(&"fx")
			if fx and fx.get("soot"):
				fx.soot.add(b.at + Vector3(0, 0.01, 0), Vector3.UP, randf_range(0.6, 0.8))
		b.until = _now + row[4]
	for id: Variant in ev.get("off", []):
		patches.erase(int(id))
	var zombies := _world.module(&"zombies")
	for row: Array in ev.get("z", []):
		var id := int(row[0])
		if row[1] <= 0.0:
			zombies_.erase(id)
			continue
		var z: Zombie = zombies.all.get(id) if zombies else null
		var b: Blaze = zombies_.get(id)
		if b == null:
			b = _blaze(id, z.height() if z else 1.7, 0.3)
			zombies_[id] = b
			if z:
				b.at = z.draw
				_ignites(z, row[2])
				if row[2] >= 0.0 and row[2] < 0.5 and b.at.distance_to(_eye()) < CATCH_FAR:
					_sound("rocket_launch", b.at + Vector3.UP, 0.16, 1.4)
		b.body = z
		b.until = _now + row[1]
	for row: Array in ev.get("b", []):
		_on(people, int(row[0]), row[1], 1.6, 0.28)
	for row: Array in ev.get("c", []):
		_on(cars, int(row[0]), row[1], 0.9, 0.9)


func _on(list: Dictionary, id: int, left: float, tall: float, wide: float) -> void:
	if left <= 0.0:
		list.erase(id)
		return
	if not list.has(id):
		list[id] = _blaze(id, tall, wide)
	list[id].until = _now + left


func _blaze(id: int, tall: float, wide: float) -> Blaze:
	var b := Blaze.new()
	b.id = id
	b.tall = tall
	b.wide = wide
	b.next = _now + randf() * 0.1
	b.smoke = _now + randf() * 0.6
	return b


## The fire caught it `age` s ago (−1 = it kept its head). All pages know the same moment, so a new owner goes on with it.
func _ignites(z: Zombie, age: float) -> void:
	if age >= 0.0 and PANIC.has(z.k) and not z.crawls():
		z.panic_until = maxf(z.panic_until, _now + PANIC[z.k] - age)
	if age >= 0.0 and age < 0.5 and z.draw.distance_to(_eye()) < 60.0:
		_sound(z.kind.get("hurt", "z_hurt"), z.draw + Vector3(0, z.height() * 0.8, 0), 1.0)


func _died(ev: Dictionary) -> void:
	var id := int(ev.z)
	var had: Blaze = zombies_.get(id)
	zombies_.erase(id)
	if had == null and int(ev.w) != W:
		return
	var zombies := _world.module(&"zombies")
	var z: Zombie = had.body if had and had.body else zombies.all.get(id) if zombies else null
	if z and z.k == ZombieKinds.FAT:
		_fat_burst((had.at if had else z.draw) + Vector3(0, z.height() * 0.5, 0))
	if ev.get("gib", false):
		return
	var b := _blaze(id, 0.0, 0.55)
	b.at = Vector3(ev.p[0], ev.p[1], ev.p[2]) if had == null else had.at
	b.until = _now + CORPSE_S
	corpses.append(b)


## The fat of a burning body bursts into flames. `horde.burst` throws the body itself.
func _fat_burst(at: Vector3) -> void:
	var fx := _world.module(&"fx")
	if fx == null or fx.marks == null or at.distance_to(_eye()) > FAR:
		return
	for i in 16:
		var way := Vector3(randfn(0, 1), absf(randfn(0, 1)) * 0.8 + 0.2, randfn(0, 1)).normalized()
		fx.roll(at + way * 0.2, way * randf_range(3.0, 8.0), randf_range(0.7, 1.3), 0.6, randf_range(1.6, 2.8), 2.5, -1.0)
	fx.glow(at, 0.5, 4.0)
	fx.embers(at, 24)
	fx.drops(at, Vector3(0, 3.5, 0), 14)
	for i in 3:
		fx.roll(at + Vector3(randf() - 0.5, 0.6 + 0.4 * i, randf() - 0.5), Vector3(0.3, 1.6, 0.1), randf_range(1.8, 2.8), 1.2, 3.4, 0.4, -0.3, 0.8, 0.5)
	_sound("rocket_launch", at, 0.8, 0.7)
	var lamps := _world.module(&"lamps")
	if lamps:
		lamps.flash(at, "frag", 0.3)


func _other(id: int, on: bool) -> void:
	if not on:
		streams.erase(id)
	elif not streams.has(id):
		var s := Stream.new()
		s.id = id
		s.from = _now
		streams[id] = s


# ---------------------------------------------------------------- the own stream

## The own valve opens or closes.
func valve(on: bool, wide: bool) -> void:
	streams.erase(-1)
	if on:
		var s := Stream.new()
		s.id = -1
		s.own = true
		s.from = _now
		s.reach = REACH[int(wide)]
		s.radius = RADIUS[int(wide)]
		s.stop = s.reach
		streams[-1] = s


## The own stream in this frame: where it starts and goes; `braced` 0..1 = the gun is at the eye.
func aim(muzzle: Vector3, way: Vector3, braced: float) -> void:
	var s: Stream = streams.get(-1)
	if s:
		s.muzzle = muzzle
		s.way = way
		if s.reach == REACH[0]:
			s.radius = lerpf(RADIUS[0], BRACED, braced)


## What the own stream from `eye` along `way` meets now, for the server: {p, y, z, hit, c}.
func report(eye: Vector3, way: Vector3) -> Dictionary:
	var s: Stream = streams.get(-1)
	if s == null or _now - s.from < VALVE:
		return {}
	var reach := minf(s.reach, (_now - s.from - VALVE) * SPEED + 0.5)
	var end := follow(eye, way, reach)
	s.stop = end.s
	s.normal = end.normal
	var out := {"p": Combat.point(end.p)}
	var under := end.p as Vector3 + (end.normal as Vector3) * 0.25
	var floor_ := _world.ray(under + Vector3(0, 0.2, 0), under - Vector3(0, DOWN, 0), Site.LAYER_WORLD)
	var territory := _world.module(&"territory")
	# fuel that still flies lands nowhere: else the first drops burn at the own feet
	if floor_ and (end.normal != Vector3.ZERO or reach >= s.reach) and not (territory and territory.water_depth(floor_.position) > 0.05):
		out.y = snappedf(floor_.position.y, 0.01)
	if end.car >= 0:
		out.c = end.car
		out.erase("y")
	else:
		out.merge(wood.meets(eye, end))
	var z: Array[int] = []
	var zombies := _world.module(&"zombies")
	if zombies:
		for one: Zombie in zombies.all.values():
			if z.size() < MOST and _meets(eye, way, one.draw, 0.4 if one.crawls() else one.height(), 0.35, end.s, s.radius):
				z.append(one.id)
	if z:
		out.z = z
	var hit: Array[int] = []
	var players := _world.module(&"players")
	if players:
		for p: Dictionary in players.living():
			if _meets(eye, way, p.feet, 0.5 if p.prone else 1.1 if p.crouched else 1.7, 0.3, end.s, s.radius):
				hit.append(int(p.id))
	if hit:
		out.hit = hit
	return out


## The place of the fuel `s` m along the way.
func path(from: Vector3, way: Vector3, s: float) -> Vector3:
	var k := s / FULL
	var environment := _world.module(&"environment")
	var wind: Vector3 = environment.wind if environment else Vector3.ZERO
	return from + way * s + (Vector3(wind.x, 0, wind.z).limit_length(1.0) * WIND * wind.y - Vector3(0, FALL, 0)) * k * k


## The way of the fuel to the first solid thing: {p, s, normal, car}. Whole glass stops it, an open door and a broken pane do not.
func follow(from: Vector3, way: Vector3, reach: float) -> Dictionary:
	var trace: ShotTrace = _world.module(&"weapons").trace if _world.module(&"weapons") else ShotTrace.new(_world)
	var glass := _world.module(&"glass")
	var territory := _world.module(&"territory")
	var plants := _world.module(&"plants")
	var a := from
	for i in LEGS:
		var s0 := reach * i / LEGS
		var s1 := reach * (i + 1) / LEGS
		var b := path(from, way, s1)
		var dir := a.direction_to(b)
		var hit := trace.reach(a, dir, a.distance_to(b))
		var pane: Dictionary = glass.first_pane(a, b) if glass else {}
		if pane and (hit.is_empty() or a.distance_to(pane.position) < hit.dist):
			return {"p": pane.position, "s": s0 + a.distance_to(pane.position), "normal": -dir, "car": -1}
		var trunks: Array = plants.trees.through(a, b) if plants and plants.get("trees") else []
		if trunks and (hit.is_empty() or trunks[0].s < hit.dist):
			var t: Dictionary = trunks[0]
			return {"p": a + dir * t.s, "s": s0 + t.s, "normal": -dir, "car": -1, "tree": t.t}
		if hit:
			if hit.surface == "metal" and hit.node:
				var car := _car_of(hit.node)
				if car >= 0:
					return {"p": hit.position, "s": s0 + hit.dist, "normal": hit.normal, "car": car}
			return {"p": hit.position, "s": s0 + hit.dist, "normal": hit.normal, "car": -1, "surface": hit.surface}
		if territory and territory.has_method("glass_between") and territory.glass_between(a, b):
			return {"p": a, "s": s0, "normal": -dir, "car": -1}
		a = b
		s0 = s1
	return {"p": a, "s": reach, "normal": Vector3.ZERO, "car": -1}


func _car_of(node: Node) -> int:
	while node and not node is Vehicle:
		node = node.get_parent()
	var vehicles := _world.module(&"vehicles")
	return vehicles.list.find(node) if node and vehicles else -1


## A body with the feet at `feet` is in the stream before its end `stop`, and nothing solid is between.
func _meets(eye: Vector3, way: Vector3, feet: Vector3, tall: float, wide: float, stop: float, radius: float) -> bool:
	var middle := feet + Vector3(0, tall / 2.0, 0)
	var s := (middle - eye).dot(way)
	if s < 0.2 or s > stop + wide + 0.2:
		return false
	var c := path(eye, way, s)
	var near := Vector3(feet.x, clampf(c.y, feet.y, feet.y + tall), feet.z)
	return c.distance_to(near) < radius * s / FULL + wide and _world.ray(eye, near + (eye - near).limit_length(wide), Site.LAYER_WORLD).is_empty()


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	_now = Time.get_ticks_msec() / 1000.0
	if patches.is_empty() and zombies_.is_empty() and people.is_empty() and cars.is_empty() and streams.is_empty() and corpses.is_empty() and wood.quiet() and _lights.is_empty() and _loops.is_empty():
		return
	var eye := _eye()
	var fx := _world.module(&"fx")
	wood.step(delta, _now, eye, fx)
	var all := _all_fires(eye)
	for i in all.size():
		_flames(fx, all[i], i < DETAILED)
	for s: Stream in streams.values():
		_flow(fx, s, eye, minf(delta, 0.1))
	_lights_in -= delta
	if _lights_in <= 0.0:
		_lights_in = 0.12
		_shine(all, eye)
	_beat_out(delta)


## A column of black smoke is on the line (`smoke_between` of the server).
func smokes(from: Vector3, to: Vector3) -> bool:
	return wood != null and wood.smokes(from, to)


func _eye() -> Vector3:
	return _world.player.camera.global_position


## Everything that burns, the nearest first; what is over goes.
func _all_fires(eye: Vector3) -> Array[Blaze]:
	var out: Array[Blaze] = []
	for list: Dictionary in [patches, zombies_, people, cars]:
		for id: int in list.keys():
			if list[id].until <= _now:
				list.erase(id)
	corpses = corpses.filter(func(b: Blaze) -> bool: return b.until > _now)
	var zombies := _world.module(&"zombies")
	for id: int in zombies_.keys():
		var b := zombies_[id]
		var z: Zombie = zombies.all.get(id) if zombies else null
		if z == null:
			continue
		if b.body == null:
			b.tall = z.height()
			b.body = z
		b.at = z.draw + z.aside
		if z.body:              # its cloth and its skin go black: the coat of earth of the bodies is as dark as char
			z.body.soil = minf(1.0, maxf(z.body.soil, 0.25) + get_process_delta_time() / CHAR_S)
	var players := _world.module(&"players")
	var net := _world.module(&"net")
	for id: int in people:
		if net and id == net.my_id:
			people[id].at = _world.player.global_position
			people[id].body = _world.player
		elif players and players.list.has(id):
			people[id].at = players.list[id].position
	var vehicles := _world.module(&"vehicles")
	for c: int in cars:
		if vehicles and vehicles.has_vehicle(c):
			var v: Vehicle = vehicles.list[c]
			cars[c].at = v.position + v.basis.y * 0.55
			cars[c].wide = 1.6 if v.kind.armour else 0.9
	for list: Array in [patches.values(), zombies_.values(), people.values(), cars.values(), corpses, wood.blazes()]:
		for b: Blaze in list:
			b.far = b.at.distance_to(eye)
			if b.far < FAR:
				out.append(b)
	out.sort_custom(func(a: Blaze, b: Blaze) -> bool: return a.far < b.far)
	return out


func _flames(fx: Node, b: Blaze, full: bool) -> void:
	if fx == null or fx.marks == null or _now < b.next:
		return
	full = full and b.far < NEAR
	var dying := clampf((b.until - _now) / 1.6, 0.3, 1.0)
	var spot := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * b.wide
	if b.normal != Vector3.ZERO:          # the flames climb along the boards
		b.next = _now + (0.2 if full else 0.6)
		var at := b.at + b.normal.cross(Vector3.UP) * spot.x * 1.2 + b.normal * 0.14 + Vector3(0, spot.y * 0.6 - 0.55, 0)
		fx.flame(at, Vector3(0, randf_range(0.3, 0.8), 0), randf_range(0.8, 1.3) * (1.0 if full else 1.5), randf_range(1.5, 2.6) * b.size * dying, FX_TALL)
	elif b.hangs:
		b.next = _now + (0.22 if full else 0.6)
		var out := (_eye() - b.at).normalized() * b.wide * randf_range(0.5, 1.7)      # out of the leaves: they hide what burns inside
		fx.flame(b.at + out + Vector3(spot.x, randf_range(-0.9, 0.1), spot.y), Vector3(0, randf_range(0.4, 1.0), 0), randf_range(0.8, 1.3) * (1.0 if full else 1.5), randf_range(1.6, 2.4) * maxf(b.size, 0.7) * dying, FX_TALL)
	elif b.tall > 0.0:                    # the fuel sticks to the body: the flames stay behind when it moves
		b.next = _now + (0.1 if full else 0.35)
		var own: bool = b.body == _world.player
		var up := b.tall * (randf() * 0.3 if own else 0.2 + 0.6 * sqrt(randf()))      # his own: not before the eye; else most on the chest and the arms
		var moves := (b.at - b.was) / maxf(_now - b.was_t, 0.02) if _now - b.was_t < 0.6 else Vector3.ZERO
		b.was = b.at
		b.was_t = _now
		var front := Vector3.ZERO if own or randf() < 0.3 else (_eye() - b.at).slide(Vector3.UP).normalized() * (b.wide + 0.1)      # he is in the fire, not before it
		var wide := (randf_range(0.6, 1.0) if own else randf_range(0.7, 1.35)) * maxf(1.0, b.wide * 1.2) * dying
		fx.flame(b.at + front + Vector3(spot.x, up - 0.25, spot.y), moves.limit_length(5.0) * 0.45 + Vector3(0, randf_range(0.2, 0.7), 0), randf_range(0.45, 0.8) * (1.0 if full else 1.6), wide * (1.0 if full else 1.3), FX_TALL if randf() < 0.7 else FX_GROUND)
	else:
		b.next = _now + (0.2 if full else 0.7) * randf_range(0.8, 1.2)
		spot *= 1.35
		if full and randf() < 0.6:        # the fuel itself glows on the ground
			fx.roll(b.at + Vector3(spot.y, 0.06, spot.x), Vector3(0, 0.15, 0), randf_range(0.5, 0.9), 0.45, 0.6, 0.0, 0.0, 1.0, 0.0)
		fx.flame(b.at + Vector3(spot.x, -0.14, spot.y), Vector3.ZERO, randf_range(0.9, 1.5) * (1.0 if full else 1.7), randf_range(0.8, 1.9) * b.size * dying * (1.0 if full else 1.25), FX_GROUND if randf() < 0.85 else FX_TALL)
	if randf() < (0.35 if full else 0.15):
		fx.glow(b.at + Vector3(0, 0.4 + b.tall * 0.4, 0), 0.6, 2.2 * dying)
	if full and randf() < 0.3:
		fx.embers(b.at + Vector3(spot.x, 0.4 + b.tall * 0.6, spot.y), 1)
	if _now >= b.smoke:                   # black, and it comes off right over the flames
		b.smoke = _now + (0.55 if full else 1.6) * randf_range(0.8, 1.3)
		fx.roll(b.at + Vector3(spot.x, 0.7 + b.tall * 0.8, spot.y), Vector3(0.35, randf_range(1.0, 1.7), 0.15), randf_range(1.6, 2.6), 0.7, randf_range(1.9, 2.8), 0.3, -0.3, 0.7, randf_range(0.5, 0.6), 0.9 * dying)


## The liquid is a thin white line; round it the fire rolls, brakes in the air and goes black.
func _flow(fx: Node, s: Stream, eye: Vector3, dt: float) -> void:
	if fx == null or fx.marks == null:
		return
	if not s.own:
		_aim_other(s, dt)
	var t := _now - s.from
	var far := s.muzzle.distance_to(eye)
	if far > FAR:
		return
	if t < VALVE:              # the pilot flares
		if s.due == 0.0:
			s.due = 0.01
			_sound("smoke_start", s.muzzle, 0.35, 1.8)
		fx.fuel(s.muzzle, s.muzzle + s.way * (0.15 + 0.4 * t / VALVE), 0.6)
		return
	if not s.lit:
		s.lit = true
		_sound("rocket_launch", s.muzzle, 0.3, 1.1)
	var near := far < NEAR
	var stop := minf(s.stop, s.reach)
	var there := minf(stop, (t - VALVE) * SPEED)
	var parts := 4 if near else 2
	for i in parts:
		var k := 1.0 - float(i) / parts
		var wave := 0.03 * there * (1.0 - k)
		fx.fuel(path(s.muzzle, s.way, there * i / parts), path(s.muzzle, s.way, there * (i + 1) / parts) + Vector3(randfn(0, wave), randfn(0, wave), randfn(0, wave)), k)
	# a lump gets to the end in the time of the fuel, then it hangs there and burns out
	var time := maxf(stop / SPEED, 0.12)
	var part := 1.0 - exp(-BRAKE * time)
	var sag := path(s.muzzle, s.way, stop) - (s.muzzle + s.way * stop)      # gravity and wind at the end
	var fall := -sag.y / (time / BRAKE - part / (BRAKE * BRAKE))
	s.due += dt * (120.0 if near else 34.0)
	while s.due >= 1.0:
		s.due -= 1.0
		var reach := stop * randf_range(0.6, 1.0)
		var side := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).limit_length(1.7) * s.radius * 0.35
		var v := (s.way * reach + Vector3(sag.x, 0, sag.z) + side) * BRAKE / part
		# born on the way that it flew in this frame: else a slow frame makes balls with gaps
		var ahead := randf() * dt
		fx.roll(s.muzzle + s.way * 0.25 + v * (1.0 - exp(-BRAKE * ahead)) / BRAKE, v * exp(-BRAKE * ahead), time * randf_range(1.3, 2.0) + 0.12, 0.35 + 3.0 * ahead, (0.9 + 3.0 * s.radius * stop / FULL) * randf_range(0.65, 1.25), BRAKE, fall, 1.0, minf(0.3, ahead * 0.8) + randf() * 0.16, 1.0, 0.03)
	# the smoke rolls off the outer half at once
	s.smoke += dt * (16.0 if near else 6.0)
	while s.smoke >= 1.0:
		s.smoke -= 1.0
		var at := path(s.muzzle, s.way, there * randf_range(0.45, 1.0)) + Vector3(randfn(0, 0.2), 0.35, randfn(0, 0.2))
		fx.roll(at, s.way * randf_range(0.5, 2.5) + Vector3(0.4, randf_range(1.6, 2.8), 0.2), randf_range(1.6, 2.8), 0.9, randf_range(2.4, 3.8), 0.6, -0.4, 0.8, randf_range(0.42, 0.56), 1.0)
	if near and randf() < dt * 14.0:
		fx.drops(path(s.muzzle, s.way, there * randf_range(0.3, 0.95)), s.way * randf_range(4.0, 11.0), 1)
	if s.normal == Vector3.ZERO or t - VALVE < stop / SPEED:
		return
	# it splashes over the face and burns there
	s.splash += dt * (22.0 if near else 8.0)
	var end := path(s.muzzle, s.way, stop)
	while s.splash >= 1.0:
		s.splash -= 1.0
		var out := s.normal * randf_range(0.4, 1.6) + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).slide(s.normal) * 2.6
		fx.roll(end + s.normal * 0.15, out, randf_range(0.5, 1.0), 0.4, randf_range(1.1, 2.0), 2.2, -1.5, 1.0, 0.1)
		if near and randf() < 0.35:
			fx.drops(end + s.normal * 0.15, out * 1.5 + s.normal * 1.5, 2)


## The stream of another player: his muzzle and his look say where to.
func _aim_other(s: Stream, dt: float) -> void:
	var players := _world.module(&"players")
	var p: RemotePlayer = players.list.get(s.id) if players else null
	if p == null:
		return
	var wide: int = 1 if p.mods_of(W)[Arsenal.MUZZLE] else 0
	s.reach = REACH[wide]
	s.radius = RADIUS[wide]
	s.muzzle = players.muzzle(s.id)
	s.way = p.actor.muzzle_way() if p.actor else Vector3(-sin(p.yaw) * cos(p.pitch), sin(p.pitch), -cos(p.yaw) * cos(p.pitch))
	s.look_in -= dt
	if s.look_in <= 0.0:
		s.look_in = 0.1
		var end := follow(s.muzzle, s.way, s.reach)
		s.stop = end.s
		s.normal = end.normal


# ---------------------------------------------------------------- light and sound

## The nearest fires that stand apart have a light and a voice.
func _shine(all: Array[Blaze], eye: Vector3) -> void:
	var at: Array[Vector3] = []
	var voices: Array[Array] = []
	for s: Stream in streams.values():
		if s.muzzle.distance_to(eye) < LIGHT_FAR and at.size() < 2 and _now - s.from > VALVE:
			at.append(path(s.muzzle, s.way, minf(s.stop, s.reach) * 0.6) + Vector3(0, 0.4, 0))
			voices.append([s.muzzle, ROAR])
			voices.append([s.muzzle, HISS])
	for b in all:
		if at.size() >= LIGHTS or b.far > LIGHT_FAR:
			break
		var place := b.at + Vector3(0, 0.7 + b.tall * 0.4, 0)
		if at.all(func(p: Vector3) -> bool: return p.distance_to(place) > LIGHT_APART):
			at.append(place)
			if b.far < LOOP_FAR:
				voices.append([place, CRACKLE])
	var lamps := _world.module(&"lamps")
	while _lights.size() > at.size():
		_lights.pop_back().end()
	for i in at.size():
		if i < _lights.size():
			_lights[i].position = _lights[i].position.lerp(at[i], 0.5) if _lights[i].position.distance_to(at[i]) < 3.0 else at[i]
		elif lamps:
			var light: Object = lamps.flash(at[i], "flame")
			if light:
				_lights.append(light)
	_speak(voices.slice(0, LOOPS))


## `voices`: [place, one of the voices]. A loop that goes on keeps its sound: a new stream does not start the other fires again.
func _speak(voices: Array[Array]) -> void:
	var audio := _world.module(&"audio")
	var kept: Array[Dictionary] = []
	for row in voices:
		var at := _loops.find_custom(func(l: Dictionary) -> bool: return l.title == row[1][0])
		var one: Dictionary = _loops.pop_at(at) if at >= 0 else {}
		if one.is_empty():
			var voice: Object = audio.loop(row[1][0], row[0]) if audio else null
			if voice == null:
				continue
			one = {"title": row[1][0], "voice": voice}
			voice.rate(row[1][1])
			voice.gain(row[1][2])
		one.voice.move(row[0])
		kept.append(one)
	for old in _loops:
		old.voice.stop()
	_loops = kept


func _sound(title: String, at: Vector3, level: float, rate := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level, 0.0, null, rate)


# ---------------------------------------------------------------- beat out the flames

## The key for the use, held for 1.5 s while he stands still, beats out the flames on himself or on a friend beside him.
func _beat_out(delta: float) -> void:
	var net := _world.module(&"net")
	var me: int = net.my_id if net else 0
	var feet := _world.player.global_position
	var who := -1
	if people.has(me):
		who = me
	else:
		for id: int in people:
			if people[id].at.distance_to(feet) < BEAT_R:
				who = id
	var weapons := _world.module(&"weapons")
	if who < 0 or weapons == null or not weapons.alive:
		if _beat:
			weapons.tell({"t": "beat", "id": _beat.id, "on": false})
			_beat = {}
		return
	if not Input.is_action_pressed("use"):
		if _beat:
			weapons.tell({"t": "beat", "id": _beat.id, "on": false})
			_beat = {}
		elif Engine.get_process_frames() % 30 == 0:
			weapons.note([{"key": &"use"}, {"icon": "flame", "cls": "ban"}], I18n.text("fire.out"))
		return
	if _beat.is_empty() or _beat.id != who or _beat.at.distance_to(feet) > BEAT_MOVE:
		_beat = {"id": who, "t": 0.0, "at": feet}
		weapons.tell({"t": "beat", "id": who, "on": true})
		weapons._act("Use")
	_beat.t += delta
	if int(_beat.t / 0.4) != int((_beat.t - delta) / 0.4):
		_sound("z_limb", feet + Vector3(0, 1, 0), 0.35)
