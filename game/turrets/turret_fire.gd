class_name TurretFire
extends RefCounted
## The bursts of the turrets (`turshot`): the flash, the streaks, the cases, the hits and the sound of each round. The server decided all of it.

const PKP := 12                   ## numbers of arsenal.json: the flash of a gun of the game
const SVD := 2
const DEAGLE := 6
const BROOM := 102                ## `vehicle_guns` of game/audio/mix.json
const LOOKS: Array[int] = [DEAGLE, PKP, SVD]
const SOUNDS: Array[int] = [BROOM, PKP, SVD]
const NEAR := 220.0               ## m: farther away the fight is light and sound of `battles`
const CASES := 40.0               ## m
const TRACER := 0.07              ## s
const CLEAR := 0.55               ## m between a streak and a player
const MISS := 0.05                ## m for each m of the way
const PAST := 40.0                ## m that a missed round flies on
const BUTT := 0.3                 ## s after a shot the case is heard

## A round on its way out of the gun.
class Round:
	extends RefCounted
	var t: Turret
	var z := 0
	var who := 0                   ## … or a player
	var hit := 0
	var at := 0.0                  ## s of the clock
	var last := Vector3.ZERO       ## where the target was
	var alone := true              ## the first pellet of a shot: it has the flash and the sound

var fired := 0                    ## rounds since the start, for the tests

var _world: World
var _effects: ZombieEffects
var _queue: Array[Round] = []
var _clock := 0.0


func _init(world: World) -> void:
	_world = world
	_effects = ZombieEffects.new(world)


func clear() -> void:
	_queue.clear()


## One burst of `t` at zombie `z`: `h` = 0 a miss, 1 the body, 2 the head, for each round or pellet.
func burst(t: Turret, z: int, h: Array, who := 0) -> void:
	var pellets := maxi(1, int(t.kind.get("pellets", 1)))
	var apart := float(t.kind.get("burst_s", 0.0)) / maxf(1.0, float(t.kind.get("burst", 1)))
	for i in h.size():
		var r := Round.new()
		r.t = t
		r.z = z
		r.who = who
		r.hit = int(h[i])
		r.at = _clock + int(i / pellets) * apart
		r.alone = i % pellets == 0
		r.last = _target(z, t, who)
		_queue.append(r)


func step(delta: float) -> void:
	_clock += delta
	while _queue and _queue[0].at <= _clock:
		_shoot(_queue.pop_front())


func _target(z: int, t: Turret, who := 0) -> Vector3:
	if who:
		var there: Variant = _person(who)
		if there != null:
			return there
	var zombies := _world.module(&"zombies")
	var it: Zombie = zombies.all.get(z) if zombies else null
	if it:
		return it.draw
	return t.at() + Basis(Vector3.UP, t.body.turn if t.body else t.yaw) * Vector3(0, 0, -minf(12.0, float(t.kind.range)))


## The middle of a player, null = he is not there.
func _person(who: int) -> Variant:
	var turrets := _world.module(&"turrets")
	return turrets.warns.person(who) if turrets else null


func _shoot(r: Round) -> void:
	fired += 1
	var t := r.t
	var zombies := _world.module(&"zombies")
	var z: Zombie = zombies.all.get(r.z) if zombies else null
	if z:
		r.last = z.draw
	var from := t.body.muzzle() if t.body else t.at() + Vector3(0, 1.3, 0)
	var there: Variant = _person(r.who) if r.who else null
	if there != null:
		r.last = there
	var middle: Vector3 = r.last + (TurretEyes.chest(z) if z else Vector3.ZERO if r.who else Vector3(0, 1.1, 0))
	var to := middle
	if r.hit == 2 and z:
		to = r.last + TurretEyes.head(z)
	elif r.hit == 0:
		var wide := MISS * from.distance_to(middle)
		to = middle + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.8), randf_range(-1, 1)).normalized() * clampf(wide, 0.45, 2.0)
		to += from.direction_to(to) * PAST
	elif int(t.kind.get("pellets", 1)) > 1:
		to += Vector3(randf_range(-0.2, 0.2), randf_range(-0.35, 0.3), randf_range(-0.2, 0.2))
	var way := from.direction_to(to)
	var far := from.distance_to(_effects.ears())
	if r.alone:
		_bang(t, from, way, far)
	if far > NEAR:
		var battles := _world.module(&"battles")
		if battles and r.alone:
			battles.far_shot(from, middle)
		return
	var net := _world.module(&"net")
	if r.who and net and r.who == net.my_id:
		_at_me(r, from, way, middle)
		return
	var end := to
	if r.hit == 0:
		var hit := _world.ray(from + way * 0.7, to)
		if hit:
			end = hit.position
			var fx := _world.module(&"fx")
			if fx and far < 120.0:
				fx.impact(hit.position, hit.normal, hit.surface, LOOKS[t.k], way, null)
	else:
		_effects.blood(to, way, 0.2 if int(t.kind.get("pellets", 1)) > 1 else 0.35)
		if r.alone:
			_thud(to)
	var weapons := _world.module(&"weapons")
	if weapons and weapons.get("shots") and (r.who or not FolkWatch.meets(from, end, FolkWatch.standing(_world), CLEAR)):
		weapons.shots.streak(from + way * 0.4, end, r.alone and t.k == 1, TRACER)


## A round at the own player: the crack at the ears when it misses, a streak that ends before the eye. The server tells the wound (`hurt`).
func _at_me(r: Round, from: Vector3, way: Vector3, middle: Vector3) -> void:
	var weapons := _world.module(&"weapons")
	if weapons and weapons.get("shots"):
		weapons.shots.streak(from + way * 0.4, from + way * maxf(0.5, from.distance_to(middle) - CLEAR), r.alone and r.t.k == 1, TRACER)
	var audio := _world.module(&"audio")
	if audio and r.hit == 0:
		audio.flyby(from, way, from.distance_to(middle) + 5.0, 700.0, from, 1.0)


func _thud(at: Vector3) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.impact("flesh", at)


func _bang(t: Turret, from: Vector3, way: Vector3, far: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.shot(SOUNDS[t.k], from)
	if t.body:
		t.body.kick()
		# the flash comes out of the barrel; it is on its way to the target, or the head was late
		if t.body.ahead().dot(way) > 0.9:
			way = t.body.ahead()
	var fx := _world.module(&"fx")
	if fx == null or far > NEAR:
		return
	fx.flash(from + way * 0.25, Guns.id(LOOKS[t.k]), 1.0, [from])
	fx.muzzle(from, way, LOOKS[t.k])
	if far > CASES or t.body == null:
		return
	var out := t.body.mark("case")
	fx.particles({"n": 2 if t.k == 0 else 1, "p": out.origin, "dir": (out.basis.x + Vector3.UP * 0.5).normalized(), "cone": 0.35, "speed": [1.6, 2.8], "tile": ZombieEffects.Tile.CHIP,
		"color": 0x9a2a1c if t.k == 0 else 0xc89a40, "size": 0.05 if t.k == 0 else 0.032, "life": [1.4, 2.2], "gravity": 1.0, "drag": 0.2, "spin": 18.0, "floor": t.at().y + 0.02, "hold": true})
	if audio and far < 25.0 and (t.k != 1 or fired % 2 == 0):
		audio.play("shell", t.at(), 0.7, BUTT + randf() * 0.15, null, 0.8 if t.k == 0 else 1.0)
