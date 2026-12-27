extends RefCounted
## The way of a person on foot over the real collision: a search from cell to cell with the body of the player. No jumps.
##
## A cell holds the place in it where the body stands free, at most half a cell beside its middle: so a gap is found that is
## little wider than the body. The feet go up an edge of STEP at most, and up a slope that the player can stand on.

const STEP := 0.2            ## m: the player climbs an edge of 0.20 m and not of 0.21 m (measured with `player.gd`, test_way.gd)
const SLOPE := 0.35          ## the least normal.y of a floor (`floor_max_angle` of the player)
const DROP := 1.0            ## m: nobody jumps deeper for his way
const BODY := 0.302          ## m: he goes through a gap of 0.61 m and not of 0.60 m
const LIFT := 0.3            ## m: from here above the feet the body comes down on the next cell
const LEVEL := 0.1           ## m: heights of one cell that share one answer
const TALL := Player.STAND_H
const BLOCKED := -INF
const HASTE := 1.2           ## a place nearer to the goal comes first: the way is at most so much longer than the best one
const TURN := 1000           ## cells: so many from the start, then so many from the goal …
const ALONE := 2000          ## … but not for a way that is found at once …
const YARD := 40000          ## … and not when the place round the goal is no closed yard
const LOOK := 10000          ## cells: enough to tell how near he comes

var mask: int
var exclude: Array[RID] = []        ## bodies that a person opens: the leaves of closed gates
var size: float                     ## of a cell, m
var bottomless: Array[Vector3] = [] ## places without any ground under them
var asked := 0                      ## cells that the last search opened

var _space: PhysicsDirectSpaceState3D
var _body := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _origin: Vector3
var _seen: Dictionary[int, int] = {}
var _spots := PackedVector3Array()       # of an answer: where the feet stand (y = BLOCKED: nobody can stand there) …
var _edges := PackedFloat32Array()       # … and the height of the edge under them; BLOCKED = a slope
var _spot: Vector3
var _edge: float
var _slack: float                        # how far the body may stand beside the middle of a place
var _sides: Array[Vector2i]              # the cells about 0.3 m beside one
var _yard: Array[Vector3i] = []          # the search back from the goals: cell and answer, not opened yet …
var _yard_seen: Dictionary[int, bool] = {}


func _init(space: PhysicsDirectSpaceState3D, layers: int, cell := 0.3) -> void:
	_space = space
	mask = layers
	size = cell
	_slack = cell / 2.0
	var far := roundi(0.3 / size)
	_sides = [Vector2i(far, 0), Vector2i(-far, 0), Vector2i(0, far), Vector2i(0, -far)]
	var shape := CapsuleShape3D.new()
	shape.radius = BODY
	shape.height = TALL
	_body.shape = shape
	_body.collision_mask = layers
	_ray.collision_mask = layers
	_ray.hit_back_faces = true


## The way from the feet `from` to within `near` m of one of the `goals`, whose heights are those of the sills before them: he must
## be able to step up there. `inside` (a test of a place of the feet) ends the way too, also without any goal. Not farther than `reach` from the start.
## {points: [] = none, near: the nearest place, left: m from it to a goal, low: a goal is over his head by this much, else 0}
func search(from: Vector3, goals: Array[Vector3], near := 0.3, reach := 75.0, inside := Callable()) -> Dictionary:
	_begin(from)
	var first := _answer(0, 0, from.y)
	if _spots[first].y == BLOCKED:
		return {"points": PackedVector3Array(), "near": from, "left": _left(from, goals), "low": 0.0}
	var ids := PackedInt64Array([(0x40000 << 20) | 0x40000])          # the opened places: their cell, answer, cost, the one before
	var of := PackedInt32Array([first])
	var cost := PackedFloat32Array([0.0])
	var before := PackedInt32Array([-1])
	var opened := PackedByteArray([0])
	var best_of: Dictionary[int, int] = {_place(0, 0, _spots[first].y): 0}
	var queue: Array[Array] = [[0]]           # by the length of the way, in steps of half a cell
	var least := _left(from, goals)
	var closest := 0
	var closest_left := least
	var low := 0.0
	var at := 0
	var most := int(reach / size)
	var yard := not goals.is_empty() and not inside.is_valid()
	while at < queue.size():
		if queue[at].is_empty():
			at += 1
			continue
		var n: int = queue[at].pop_back()
		var i := (ids[n] >> 20) - 0x40000
		var k := (ids[n] & 0xFFFFF) - 0x40000
		var feet := _spots[of[n]]
		if best_of[_place(i, k, feet.y)] != n or opened[n]:
			continue
		opened[n] = 1
		asked += 1
		if yard and asked >= ALONE and asked % TURN == 0:
			if asked == ALONE:
				_begin_yard(goals, near)
			if _yard_ends(most) and (low > 0.0 or asked > LOOK):
				break      # nobody comes out of the yard of the goal: the rest of the town need not be searched
			yard = _yard_seen.size() < YARD
		var left := _left(feet, goals)
		if left < closest_left:
			closest_left = left
			closest = n
		if left < near:
			var over := _over(feet, goals, near)
			if over <= STEP + 0.02:
				return {"points": _back(n, of, before), "near": feet, "left": left, "low": 0.0}
			low = over if low == 0.0 else minf(low, over)
		if inside.is_valid() and inside.call(feet):
			return {"points": _back(n, of, before), "near": feet, "left": left, "low": 0.0}
		for a: int in [-1, 0, 1]:
			for b: int in [-1, 0, 1]:
				if (a == 0 and b == 0) or absi(i + a) > most or absi(k + b) > most:
					continue
				var to := _goes(i, k, a, b, feet)
				if to < 0:
					continue
				var on := _spots[to]
				# near walls and edges the way costs more: a person keeps off them
				var tight := false
				for side in _sides:
					var next := _spots[_answer(i + a + side.x, k + b + side.y, on.y)].y
					if next == BLOCKED or absf(next - on.y) > STEP + size:
						tight = true
						break
				var c := cost[n] + size * (sqrt(2.0) if a != 0 and b != 0 else 1.0) * (3.0 if tight else 1.0)
				var place := _place(i + a, k + b, on.y)
				var had: int = best_of.get(place, -1)
				if had >= 0 and (opened[had] or cost[had] <= c):
					continue
				best_of[place] = ids.size()
				var ahead := 0.0 if goals.is_empty() else (_left(on, goals) - least) * HASTE
				var slot := maxi(at, int((c + ahead) / size * 2.0))
				while queue.size() <= slot:
					queue.append([])
				queue[slot].append(ids.size())
				ids.append(((i + a + 0x40000) << 20) | (k + b + 0x40000))
				of.append(to)
				cost.append(c)
				before.append(n)
				opened.append(0)
	return {"points": PackedVector3Array(), "near": _spots[of[closest]], "left": closest_left, "low": low}


## The places at the goals, from where the search goes back.
func _begin_yard(goals: Array[Vector3], near: float) -> void:
	_yard.clear()
	_yard_seen.clear()
	var r := ceili(near / size)
	for g in goals:
		var middle := Vector2i(roundi((g.x - _origin.x) / size), roundi((g.z - _origin.z) / size))
		for a in range(-r, r + 1):
			for b in range(-r, r + 1):
				var n := _answer(middle.x + a, middle.y + b, g.y)
				var on := _spots[n]
				if on.y != BLOCKED and Vector2(on.x - g.x, on.z - g.z).length() < near and g.y - on.y <= STEP + 0.02:
					_add_yard(middle.x + a, middle.y + b, n)


func _add_yard(i: int, k: int, n: int) -> void:
	var place := _place(i, k, _spots[n].y)
	if not _yard_seen.has(place):
		_yard_seen[place] = true
		_yard.append(Vector3i(i, k, n))


## Goes TURN cells on, to all places from where one can come to those that it has. True = there are no more: a closed yard.
func _yard_ends(most: int) -> bool:
	for turn in TURN:
		if _yard.is_empty():
			return true
		var c: Vector3i = _yard.pop_back()
		var feet := _spots[c.z]
		for a: int in [-1, 0, 1]:
			for b: int in [-1, 0, 1]:
				if (a == 0 and b == 0) or absi(c.x + a) > most or absi(c.y + b) > most:
					continue
				# he comes from the same floor or jumps down from a higher one
				for up: float in [0.0, 0.5, DROP]:
					var n := _answer(c.x + a, c.y + b, feet.y + up)
					var on := _spots[n]
					if on.y == BLOCKED or _yard_seen.has(_place(c.x + a, c.y + b, on.y)):
						continue
					var to := _goes(c.x + a, c.y + b, -a, -b, on)
					if to >= 0 and absf(_spots[to].y - feet.y) < 0.1:
						_add_yard(c.x + a, c.y + b, n)
	return false


## One can walk straight from the feet `a` to `b`. Only after a `search` near them.
func straight(a: Vector3, b: Vector3) -> bool:
	return _climbs(a, b)


## Where the feet stand at a place when they come down from `top` at most `deep` m, NAN when the body does not fit there or nothing holds it.
func rest(x: float, z: float, top: float, deep: float) -> float:
	_stand(Vector3(x, top, z))
	if not _space.intersect_shape(_body, 1).is_empty():
		return NAN
	_body.motion = Vector3.DOWN * deep
	var part := _space.cast_motion(_body)
	_body.motion = Vector3.ZERO
	return NAN if part.is_empty() or part[1] >= 1.0 else top - deep * part[0]


func _begin(from: Vector3) -> void:
	_origin = from
	_seen.clear()
	_spots.clear()
	_edges.clear()
	bottomless.clear()
	asked = 0
	_body.exclude = exclude
	_ray.exclude = exclude


func _back(n: int, of: PackedInt32Array, before: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	while n >= 0:
		out.append(_spots[of[n]])
		n = before[n]
	out.reverse()
	return out


static func _left(p: Vector3, goals: Array[Vector3]) -> float:
	var d := INF
	for g in goals:
		d = minf(d, Vector2(p.x - g.x, p.z - g.z).length())
	return d


## How much the lowest goal near the feet is over them.
static func _over(p: Vector3, goals: Array[Vector3], near: float) -> float:
	var up := INF
	for g in goals:
		if Vector2(p.x - g.x, p.z - g.z).length() < near:
			up = minf(up, g.y - p.y)
	return up


## Two floors of one cell are two places when they are half a metre apart.
func _place(i: int, k: int, y: float) -> int:
	return (((i + 0x40000) << 20) | (k + 0x40000)) * 256 + (roundi((y - _origin.y) / 0.5) & 255)


## The answer of the neighbour (a, b) of the cell when the feet can go there, else -1.
func _goes(i: int, k: int, a: int, b: int, feet: Vector3) -> int:
	var to := _step(i + a, k + b, feet)
	if to < 0:
		return -1
	var on := _spots[to]
	# across a corner, and so far that a fence fits between the two places: in small steps
	var far := Vector2(on.x - feet.x, on.z - feet.z).length() > 2.0 * BODY - 0.05
	if (far or (a != 0 and b != 0 and (_step(i + a, k, feet) < 0 or _step(i, k + b, feet) < 0))) and not _climbs(feet, on):
		return -1
	return to


## The answer of the cell when the feet can go there from `feet` in a neighbour cell, else -1.
func _step(i: int, k: int, feet: Vector3) -> int:
	var n := _answer(i, k, feet.y)
	var on := _spots[n]
	if on.y == BLOCKED:
		return -1
	var up := on.y - feet.y
	if up < -DROP:
		return -1
	if up <= 0.02:
		return n
	if _edges[n] == BLOCKED:
		return n if up <= 0.03 + Vector2(on.x - feet.x, on.z - feet.z).length() * sqrt(1.0 / (SLOPE * SLOPE) - 1.0) else -1
	return n if _edges[n] - feet.y <= STEP + 0.005 or (_edges[n] - feet.y < 2.0 * STEP and _climbs(feet, on)) else -1


## The same step in small ones. On a stair the body meets the next edge before it stands on the last one.
func _climbs(feet: Vector3, to: Vector3) -> bool:
	var at := feet
	var good := true
	_slack = 0.04
	var n := ceili(Vector2(to.x - feet.x, to.z - feet.z).length() / 0.04)
	for q in range(1, n + 1):
		_look(lerpf(feet.x, to.x, float(q) / n), lerpf(feet.z, to.z, float(q) / n), at.y + LIFT, at.y)
		if _spot.y == BLOCKED or at.y - _spot.y > DROP or (_spot.y > at.y + 0.005 and _edge != BLOCKED and _edge - at.y > STEP + 0.005):
			good = false
			break
		at = _spot
	_slack = size / 2.0
	return good and absf(at.y - to.y) < 0.1


## Where the body stands in the cell when it comes from the height `y`: a number in `_spots`.
func _answer(i: int, k: int, y: float) -> int:
	var level := ceili((y + LIFT) / LEVEL)
	var key := (((i + 0x40000) << 20) | (k + 0x40000)) * 4096 + (level + 2048)
	var n: int = _seen.get(key, -1)
	if n < 0:
		n = _spots.size()
		_seen[key] = n
		_look(_origin.x + i * size, _origin.z + k * size, level * LEVEL, y)
		_spots.append(_spot)
		_edges.append(_edge)
	return n


## Leaves in `_spot` and `_edge` where the body stands when it comes down at (x, z), about from the height `top`.
func _look(x: float, z: float, top: float, y: float) -> void:
	# under a low beam he has no room for the whole step
	var at := Vector3.INF
	for up: float in [top, y + STEP, y + 0.04]:
		at = _fit(Vector3(x, up, z))
		if at != Vector3.INF:
			break
	if at == Vector3.INF:
		_put(Vector3(x, BLOCKED, z), BLOCKED)
		return
	var deep := LIFT + LEVEL + DROP
	_stand(at)
	_body.motion = Vector3.DOWN * deep
	var part := _space.cast_motion(_body)
	_body.motion = Vector3.ZERO
	if part.is_empty() or part[1] >= 1.0:
		_ray.from = at + Vector3.UP * 0.5
		_ray.to = at + Vector3.DOWN * 60.0
		if _space.intersect_ray(_ray).is_empty():
			bottomless.append(at)
		_put(Vector3(x, BLOCKED, z), BLOCKED)
		return
	at.y -= deep * part[0]
	_stand(at + Vector3.DOWN * deep * (part[1] - part[0] + 0.002))
	var touch := _space.get_rest_info(_body)
	if touch.is_empty() or touch.normal.y > 0.97:
		_put(at, at.y)
		return
	# an edge under the side of the foot, or a slope?
	var normal: Vector3 = touch.normal
	var point: Vector3 = touch.point
	var out := Vector3(-normal.x, 0, -normal.z).normalized() * 0.03
	_ray.from = point + out + Vector3.UP * 0.1
	_ray.to = point + out + Vector3.DOWN * 0.1
	var face := _space.intersect_ray(_ray)
	if not face.is_empty() and absf(face.normal.dot(normal)) > 0.985:
		_put(at if normal.y >= SLOPE else Vector3(x, BLOCKED, z), BLOCKED)
	else:
		# how steep the foot lies on an edge comes from its height: the normal at a sill of 1 cm is that of its side
		_put(at if point.y - at.y < BODY * (1.0 - SLOPE) + 0.01 else Vector3(x, BLOCKED, z), point.y)


func _put(spot: Vector3, edge: float) -> void:
	_spot = spot
	_edge = edge


func _stand(feet: Vector3) -> void:
	_body.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (TALL / 2.0))


## The place in the cell where the body is free: its middle, else beside what it touches there. INF = none.
func _fit(feet: Vector3) -> Vector3:
	var at := feet
	for i in 3:
		_stand(at)
		var touch := _space.get_rest_info(_body)
		if touch.is_empty():
			return at
		if i == 2:
			break
		var away := Vector2(at.x - touch.point.x, at.z - touch.point.z)
		var deep := BODY + 0.002 - away.length()
		# a lintel over the head or a step under the foot does not push him aside: another height
		if absf(touch.normal.y) > 0.3 or away.length() < BODY - size or deep <= 0.0:
			break
		away = away.normalized() * deep
		at += Vector3(away.x, 0, away.y)
		if absf(at.x - feet.x) > _slack or absf(at.z - feet.z) > _slack:
			break
	return Vector3.INF
