class_name ShotTrace
extends RefCounted
## What a shot meets: walls, doors, players, zombies, cars, glass. Other modules can be missing.

const SOLID := Site.LAYER_WORLD | Site.LAYER_DOORS | 128
const CARS := 16

var world: World


func _init(game: World) -> void:
	world = game


## The first surface on the way: {position, normal, dist, surface, door, thing, work (a piece of a sandbag wall, −1 = none), node (what a mark moves with, or null), body}, or {}.
## The wire of a fence and the glass in a leaf let a shot through.
func reach(from: Vector3, way: Vector3, length: float, cars := true) -> Dictionary:
	var state := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + way * length, SOLID | (CARS if cars else 0))
	var skipped: Array[RID] = []
	for i in 6:
		q.exclude = skipped
		var hit := state.intersect_ray(q)
		if hit.is_empty():
			return {}
		var body: Object = hit.collider
		var door: int = body.get_meta("door", -1)
		if body.get_meta("see_through", false) or door >= 0 and _open_glass(door, from, from + way * length) or _through_hole(body, from, from + way * length):
			skipped.append(hit.rid)
			continue
		var car: bool = body is CollisionObject3D and (body as CollisionObject3D).collision_layer & CARS
		var normal: Vector3 = hit.normal
		if normal.dot(way) > 0.0:
			normal = -normal
		if normal == Vector3.ZERO:
			normal = -way
		return {"position": hit.position, "normal": normal, "dist": from.distance_to(hit.position), "door": door, "thing": _thing(hit), "work": body.get_meta("work", -1),
			"surface": "metal" if car else _door_surface(door) if door >= 0 else body.get_meta("surface", "plaster"), "node": body if car or door >= 0 or body.has_meta("gate") else null, "body": body}
	return {}


## The number of the fence, the gate, the post or the sign that was hit, −1 = none.
func _thing(hit: Dictionary) -> int:
	var territory := world.module(&"territory")
	return territory.thing_of(hit) if territory and hit.collider is CollisionObject3D and hit.collider.collision_layer & (128 | Site.LAYER_DOORS) and territory.has_method("thing_of") else -1


## The dead beat a hole into the leaf.
func _through_hole(body: Object, from: Vector3, to: Vector3) -> bool:
	var zombies := world.module(&"zombies")
	return zombies != null and zombies.get("doors") != null and zombies.doors.lets_through(body, from, to)


func _open_glass(door: int, from: Vector3, to: Vector3) -> bool:
	var glass := world.module(&"glass")
	return glass != null and glass.has_method("leaf_open") and glass.leaf_open(door, from, to)


## The lids are steel, a leaf is what its largest faces are.
func _door_surface(door: int) -> String:
	if world.site == null or door >= world.site.doors.size():
		return "wood"
	var d := world.site.doors[door]
	return "metal" if d.steel or d.kind == "hatch" else "wood"


## The nearest living player or zombie: {id, part, position, dist, zombie (bool)} or {}.
## `holder` = the player whose laser or lamp it is: his own body does not stop it. `poses` = the answer of `seen` when the bullet left.
func living(from: Vector3, to: Vector3, skip_vehicle := -1, holder := -1, poses: Array[Dictionary] = []) -> Dictionary:
	var best := {}
	if holder >= 0:
		var own := living(from, to, skip_vehicle)
		var start := from
		for i in 8:                              # out of his body, 15 cm at a time
			if not own or own.zombie or int(own.id) != holder:
				break
			start = own.position + from.direction_to(to) * 0.15
			own = living(start, to, skip_vehicle) if start.distance_to(from) < to.distance_to(from) else {}
		if own:
			own.dist = from.distance_to(own.position)
		return own
	for title: StringName in [&"players", &"zombies"]:
		var module := world.module(title)
		if module == null or not module.has_method("hit"):
			continue
		var hit: Dictionary = module.hit(from, to, skip_vehicle) if title == &"players" else module.hit(from, to, poses) if poses else module.hit(from, to)
		if hit.is_empty():
			continue
		hit.dist = from.distance_to(hit.position)
		hit.zombie = title == &"zombies"
		if best.is_empty() or hit.dist < best.dist:
			best = hit
	return best


## The bodies of the zombies near the line of a shot as they are now (ZombieDodges.seen).
func seen(from: Vector3, way: Vector3) -> Array[Dictionary]:
	var zombies := world.module(&"zombies")
	return zombies.dodges.seen(from, way) if zombies and zombies.get("dodges") else ([] as Array[Dictionary])


## The parts of the cars on the way, the nearest first: {dist, car, kind ("pane", "body", "wheel"), pane, part, position,
## normal, armour, node}. The last one stops the bullet or is a panel. The module `vehicles` knows them.
func car_parts(from: Vector3, way: Vector3, length: float, skip := -1) -> Array:
	var vehicles := world.module(&"vehicles")
	return vehicles.ray(from, way, length, skip) if vehicles and vehicles.has_method("ray") else []


## Nothing but air between the points.
func clear(from: Vector3, to: Vector3) -> bool:
	return world.ray(from, to, Site.LAYER_WORLD).is_empty()


## The chest of somebody with the feet at `feet`, as the server measures a blast.
static func chest(feet: Vector3, crouched: bool, prone: bool) -> Vector3:
	return feet + Vector3(0, 0.25 if prone else 0.45 if crouched else 0.9, 0)


## Who is in sight of a blast at `at` (its splinters start at `from`): numbers of players; `own` = the own number.
func victims(at: Vector3, from: Vector3, radius: float, own: int, own_alive: bool) -> Array[int]:
	var out: Array[int] = []
	var players := world.module(&"players")
	if players:
		for p: Dictionary in players.living():
			if exposed(at, from, chest(p.feet, p.crouched, p.prone), radius):
				out.append(int(p.id))
	if own_alive and exposed(at, from, chest(world.player.global_position, world.player.crouched, world.player.prone), radius):
		out.append(own)
	return out


func exposed(at: Vector3, from: Vector3, middle: Vector3, radius: float) -> bool:
	if middle.distance_to(at) >= radius:
		return false
	var way := middle - from
	var length := way.length()
	return length < 0.3 or clear(from, from + way * (length - 0.3) / length)
