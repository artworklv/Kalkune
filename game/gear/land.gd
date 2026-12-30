class_name GearLand
extends RefCounted
## What is known of each place of the map, also where no tile is loaded: the ground, the roofs, the waters and the roads of town_meta.json.
## A journey ends on dry ground beside a road, and a shell on the roof.

const SNAP := 60.0                 ## m: a road so near takes the place of a click
const ROADS: Array[String] = ["main", "street", "service", "track"]
const BESIDE := 1.5                ## m from a wall
const RINGS := 8                   ## steps of the search round a bad place, 3 m each

var _world: World
var _town := {}
var _houses: Array[Dictionary] = []     ## {box, ring, top}
var _waters: Array[Dictionary] = []     ## {box, ring}
var _fence := PackedVector2Array()


func _init(world: World, town: Dictionary) -> void:
	_world = world
	_town = town
	for h: Dictionary in town.get("houses", []):
		if not h.get("gone", false) and h.get("p") and h.get("y") is Array:
			_houses.append(_shape(h.p).merged({"top": float(h.y[1])}))
	for w: Dictionary in town.get("water", []):
		for ring: Array in w.rings:
			_waters.append(_shape(ring))
	for p: Array in town.get("fence", []):
		_fence.append(Vector2(p[0], p[1]))


## A ring of the map is in dm.
static func _shape(flat: Array) -> Dictionary:
	var ring := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		ring.append(Vector2(flat[i], flat[i + 1]) / 10.0)
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return {"ring": ring, "box": box}


func _loaded(p: Vector2) -> bool:
	var territory := _world.module(&"territory")
	return territory == null or territory.ready_at(p.x, p.y) and not is_nan(territory.ground(p.x, p.y))


## The ground, NAN where nothing knows it.
func ground(p: Vector2) -> float:
	var territory := _world.module(&"territory")
	var y: float = territory.ground(p.x, p.y) if territory else NAN
	if is_nan(y):
		var battles := _world.module(&"battles")
		y = battles.relief.at(p.x, p.y) if battles and battles.relief else NAN
	return y


## What a thing that falls from the sky hits: a roof, a tree house, the ground.
func top(p: Vector2) -> float:
	if _loaded(p):
		var hit := _world.ray(Vector3(p.x, 250, p.y), Vector3(p.x, -150, p.y), Site.LAYER_WORLD)
		if hit:
			return hit.position.y
	var y := ground(p)
	for h in _houses:
		if h.box.has_point(p) and Geometry2D.is_point_in_polygon(p, h.ring):
			y = maxf(y, h.top) if not is_nan(y) else h.top
	return y


func inside(p: Vector2) -> bool:
	return _fence.is_empty() or Geometry2D.is_point_in_polygon(p, _fence)


func wet(p: Vector2) -> bool:
	var territory := _world.module(&"territory")
	if territory and not is_nan(territory.ground(p.x, p.y)) and territory.water_depth(Vector3(p.x, territory.ground(p.x, p.y), p.y)) > 0.1:
		return true
	var plants := _world.module(&"plants")
	if plants and plants.has_method("water_depth") and not is_nan(ground(p)) and plants.water_depth(Vector3(p.x, ground(p), p.y)) > 0.1:
		return true
	return _waters.any(func(w: Dictionary) -> bool: return w.box.has_point(p) and Geometry2D.is_point_in_polygon(p, w.ring))


## A house stands there, or right beside it.
func built(p: Vector2) -> bool:
	var map := _world.module(&"map")
	if map and map.places and map.places.indoors(Vector3(p.x, ground(p) + 1.0, p.y)):
		return true
	for h in _houses:
		if not h.box.grow(BESIDE).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, h.ring):
			return true
		for i in h.ring.size():
			if Geometry2D.get_closest_point_to_segment(p, h.ring[i], h.ring[(i + 1) % h.ring.size()]).distance_to(p) < BESIDE:
				return true
	return false


func _free(p: Vector2) -> bool:
	if not inside(p) or wet(p) or built(p) or is_nan(ground(p)):
		return false
	if _loaded(p) and top(p) > ground(p) + 1.0:         # a tent, a shed, a car port
		return false
	return true


## Where a journey to `p` ends: {position, yaw, road}, {} = there is no free place near it.
func spot(p: Vector2) -> Dictionary:
	var best := Vector2.INF
	var way := Vector2.UP
	var least := SNAP
	for r: Dictionary in _town.get("roads", []):
		if not r.cls in ROADS:
			continue
		var pts: Array = r.pts
		for i in range(0, pts.size() - 3, 2):
			var a := Vector2(pts[i], pts[i + 1]) / 10.0
			var b := Vector2(pts[i + 2], pts[i + 3]) / 10.0
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := q.distance_to(p)
			if d < least and _free(q):
				least = d
				best = q
				way = a.direction_to(b)
	if best.is_finite():
		return _place(best, atan2(-way.x, -way.y), true)
	for ring in RINGS + 1:
		for i in maxi(1, 6 * ring):
			var q := p + Vector2.from_angle(TAU * i / maxi(1, 6 * ring)) * 3.0 * ring
			if _free(q):
				return _place(q, 0.0, false)
	return {}


func _place(p: Vector2, yaw: float, road: bool) -> Dictionary:
	return {"position": Vector3(p.x, ground(p) + 0.05, p.y), "yaw": yaw, "road": road}
