class_name TurretEyes
extends RefCounted
## The eyes of the turrets whose keeper is this page (#140): the server has no walls, so this page looks with rays and says `turfire` for the best
## target that a turret sees, 5 times in a second. The server turns the head, rolls the dice and refuses what is wrong.
##
## The rules are those of `turret_choice` of the server. What it counts as a fault (too far, out of the arc, smoke, asleep) this page tests with a margin.

const EVERY := 0.2                ## s between two looks of a turret
const TRIES := 3                  ## targets that a look tries, the best first
const MARGIN := 0.5               ## m nearer than the range
const ARC := deg_to_rad(1.0)
const LIES := 0.22                ## m
const WAIT := 1.0                 ## s for a friend in the line …
const SHUN := 2.0                 ## … then this target does not count
const MASK := Site.LAYER_WORLD | Site.LAYER_DOORS | Chassis.LAYER
const DEFAULTS := {"height": 1.3, "same": 2, "least": 0.8, "line": 0.6, "smoke": 4.6, "bank": 15.0, "weather": [1, 1, 1, 1, 0.8, 0.5, 0.8], "night": [21, 6], "dark": 0.75,
	"target": {"same": 0.8, "near": 0.5, "near_r": 4, "boss": 1.5, "fat": 2, "fat_r": 4.5, "first": 0.2}}

var rays := 0                     ## of the last step, for the tests
var rules := DEFAULTS

var _world: World
var _next: Dictionary[int, float] = {}
var _friend: Dictionary[int, float] = {}         ## turret -> since when a friend is in its line
var _shun: Dictionary[int, Vector2] = {}         ## turret -> (zombie, until)
var _query := PhysicsRayQueryParameters3D.new()
var _clock := 0.0


func _init(world: World) -> void:
	_world = world
	_query.collision_mask = MASK


func clear() -> void:
	_next.clear()
	_friend.clear()
	_shun.clear()


## In a step of the physics. Gives [turret, zombie] for each turret that sees one now.
func step(delta: float, all: Dictionary[int, Turret], me: int) -> Array[Vector2i]:
	_clock += delta
	rays = 0
	var out: Array[Vector2i] = []
	for id in all:
		var t := all[id]
		if t.keeper != me or not t.watches() or _clock < _next.get(id, 0.0):
			continue
		_next[id] = _clock + EVERY
		var z := look(t, all)
		if z:
			out.append(Vector2i(id, z.id))
	return out


## The best zombie that turret `t` sees, null = none.
func look(t: Turret, all: Dictionary[int, Turret]) -> Zombie:
	var zombies := _world.module(&"zombies")
	if zombies == null:
		return null
	var list: Array[Array] = []
	for id: int in zombies.all:
		var value := value_of(t, zombies.all[id], all)
		if is_finite(value):
			list.append([value, zombies.all[id]])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row: Array in list.slice(0, TRIES):
		var z: Zombie = row[1]
		if not sees(t, z):
			continue
		if _friend_between(muzzle(t), z.draw + chest(z)):
			if not _friend.has(t.id):
				_friend[t.id] = _clock
			elif _clock - _friend[t.id] > WAIT:
				_friend.erase(t.id)
				_shun[t.id] = Vector2(z.id, _clock + SHUN)
			return null
		_friend.erase(t.id)
		return z
	return null


func muzzle(t: Turret) -> Vector3:
	return t.at() + Vector3.UP * float(rules.height)


## The s to the contact with the factors of the rules, INF = no target.
func value_of(t: Turret, z: Zombie, all: Dictionary[int, Turret]) -> float:
	var calm := z.idles() and z.act != ZombieKinds.Act.NONE      # a resident that hunts nobody (its mode is HIDDEN, or DEAD while it lies there): only a turret on held land fires at it (#222)
	if calm and not (rules.target.has("calm") and _turrets_held(t)):
		return INF
	if not calm and (z.mode in FolkWatch.ASLEEP or z.deep and not z.woke) or z.mode == ZombieKinds.Mode.RISE or z.climb and not z.climb.is_out():
		return INF
	var shun: Vector2 = _shun.get(t.id, Vector2.ZERO)
	if int(shun.x) == z.id and _clock < shun.y:
		return INF
	var from := muzzle(t)
	var d := from.distance_to(z.draw)
	if d < maxf(float(t.kind.least), float(rules.least)) + 0.1 or d > range_of(t, z.draw) - MARGIN:
		return INF
	var way := z.draw - t.at()
	if absf(wrapf(atan2(-way.x, -way.z) - t.yaw, -PI, PI)) > deg_to_rad(float(t.kind.arc) / 2.0) - ARC:
		return INF
	if not z.boss() and _others(t, z, all) >= int(rules.same) or _smoke_between(from, z.draw):
		return INF
	var w: Dictionary = rules.target
	var first: bool = z.boss() or z.k == ZombieKinds.SCREAMER
	var out := d / maxf(0.3, float(z.kind.speed) * z.pace)
	if t.target == z.id:
		out *= float(w.same)
	if z.target == t.id or d < float(w.near_r):
		out *= float(w.near)
	if t.kind.get("first", false):
		if first:
			out *= float(w.first)
	elif z.boss():
		out *= float(w.boss)
	if calm:
		out *= float(w.calm)
	if z.k == ZombieKinds.FAT and _friends().any(func(f: Vector4) -> bool: return Vector3(f.x, f.y, f.z).distance_to(z.draw) < float(w.fat_r)):
		out *= float(w.fat)
	return out


## The middle and the head of a zombie as a target; one that lies there and sleeps is low.
static func chest(z: Zombie) -> Vector3:
	return Vector3(0, LIES, 0) if z.mode == ZombieKinds.Mode.DEAD else Survivor.chest(z)


static func head(z: Zombie) -> Vector3:
	return Vector3(0, LIES, 0) if z.mode == ZombieKinds.Mode.DEAD else Survivor.head(z)


func _turrets_held(t: Turret) -> bool:
	var turrets := _world.module(&"turrets")
	return turrets != null and turrets.held(t.place)


## How far it sees toward `to` in this weather.
func range_of(t: Turret, to: Vector3) -> float:
	var out := float(t.kind.range)
	var environment := _world.module(&"environment")
	if environment:
		var i: int = environment.WEATHERS.find_custom(func(w: Dictionary) -> bool: return w.id == environment.weather)
		out *= float(rules.weather[clampi(i, 0, rules.weather.size() - 1)])
		if environment.hour >= float(rules.night[0]) or environment.hour < float(rules.night[1]):
			out *= float(rules.dark)
	var ambush := _world.module(&"ambush")
	if ambush:
		for b: Object in ambush.all.values():      # its bank of fog
			if Geometry3D.get_closest_point_to_segment(b.at, muzzle(t), to).distance_to(b.at) < b.radius:
				out = minf(out, float(rules.bank))
	return out


func _others(t: Turret, z: Zombie, all: Dictionary[int, Turret]) -> int:
	var n := 0
	for id in all:
		n += int(id != t.id and all[id].target == z.id)
	return n


func _smoke_between(from: Vector3, to: Vector3) -> bool:
	var fire := _world.module(&"fire")
	if fire and fire.smokes(from, to):
		return true
	var weapons := _world.module(&"weapons")
	var grenades: Object = weapons.get("grenades") if weapons else null
	if grenades == null:
		return false
	for c: Dictionary in grenades.clouds:
		if Geometry3D.get_closest_point_to_segment(c.p, from, to).distance_to(c.p) < float(rules.smoke) + 0.3:
			return true
	return false


## The living players on their feet and the survivors: feet, w = how high they are.
func _friends() -> Array[Vector4]:
	var out := FolkWatch.standing(_world)
	var folk := _world.module(&"folk")
	if folk:
		for n: Survivor in folk.all.values():
			if n.state not in ["dead", "ride"]:
				out.append(Vector4(n.position.x, n.position.y, n.position.z, 0.5 if n.state == "down" else 1.8))
	return out


func _friend_between(from: Vector3, to: Vector3) -> bool:
	for f in _friends():
		var feet := Vector3(f.x, f.y, f.z)
		var pair := Geometry3D.get_closest_points_between_segments(from, to, feet, feet + Vector3(0, f.w, 0))
		if pair[0].distance_to(pair[1]) < float(rules.line):
			return true
	return false


## The chest, else the head: walls, shut doors, sandbags, vehicles and the ground hide it; wire does not.
func sees(t: Turret, z: Zombie) -> bool:
	var from := muzzle(t)
	return _free(t, from, z.draw + chest(z)) or _free(t, from, z.draw + head(z))


func _free(t: Turret, from: Vector3, to: Vector3) -> bool:
	_query.to = to
	_query.exclude = [t.body.solid.get_rid()] if t.body else []
	for i in 3:
		_query.from = from
		rays += 1
		var hit := _world.get_world_3d().direct_space_state.intersect_ray(_query)
		if hit.is_empty():
			return true
		if not hit.collider.get_meta("see_through", false):
			return false
		from = hit.position + from.direction_to(to) * 0.02
	return false
