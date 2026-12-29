class_name FireWood
extends RefCounted
## What burns and does not walk (issue #260): trees, the walls of the wooden houses, fences and doors. The server owns the times
## and the spread along a wall in squares of 1 m. This page draws them, and tells the server where no wall is: at a window, past a
## corner, in a hole of a rocket.

const TREE_S := 22.0                ## a tree burns so long; the fire is in the crown after CLIMB_S
const CLIMB_S := 4.0
const BLACK_S := 7.5                ## then its lowest leaves go black, 9 s later the highest ones
const CHAR_S := 300.0
const LOOK_S := 0.8                 ## s between two looks at a square
const SEES := 60.0                  ## m: from here this page knows the walls
const COLUMNS := 12
const SMOKE_R := 1.32
const SMOKE_S := 6.0
const CROWN_GAP := 3.0              ## m between two crowns
const CROWN_R := 12.0
const HEAD := 1.9                   ## m: the fire of a crown is one flame this large

class Burning:
	var id := 0
	var until := 0.0
	var plant: Object               ## Trees.Plant, null = its tile is not there
	var blazes: Array[FireModule.Blaze] = []
	var leaves := 0.0

class Square:
	var id := 0
	var house := -1
	var blaze: FireModule.Blaze
	var normal := Vector3.ZERO
	var until := 0.0
	var look_at := 0.0
	var known := false              ## a wall is there

static var _wooden: Dictionary[int, bool] = {}

var trees: Dictionary[int, Burning] = {}
var squares: Dictionary[int, Square] = {}
var charred: Dictionary[int, float] = {}      ## burnt trees and the moment

var _world: World
var _fire: FireModule
var _now := 0.0
var _columns: Array[Dictionary] = []          ## {id, p, top, until, next}
var _fade_in := 0.0


func _init(world: World, fire: FireModule) -> void:
	_world = world
	_fire = fire
	if _wooden.is_empty():
		for id: float in JSON.parse_string(FileAccess.get_file_as_string("res://fire/wood.json")):
			_wooden[int(id)] = true


static func is_wooden(house: int) -> bool:
	return _wooden.has(house)


func quiet() -> bool:
	return trees.is_empty() and squares.is_empty() and _columns.is_empty() and charred.is_empty()


func clear() -> void:
	for id in charred.keys() + trees.keys():
		_burn_tree(id, 0.0)
	charred.clear()
	trees.clear()
	squares.clear()
	_columns.clear()


func _trees() -> Node:
	var plants := _world.module(&"plants")
	return plants.trees if plants and plants.get("trees") else null


# ---------------------------------------------------------------- the own stream

## For the report: the tree with the crown beside it, or the face of wood where the stream ends.
func meets(eye: Vector3, end: Dictionary) -> Dictionary:
	if end.has("tree"):
		var t: Object = end.tree
		var out := {"tr": t.id}
		var next := _next_crown(t)
		if next >= 0:
			out.nt = next
		return out
	if end.get("surface", "") == "" or absf(end.normal.y) > 0.4:
		return {}
	var territory := _world.module(&"territory")
	var p: Vector3 = end.p
	var house: int = territory.aim_house(p + end.normal * 0.3, p - end.normal * 0.3) if territory and territory.has_method("aim_house") else -1
	if is_wooden(house) or house < 0 and end.surface == "wood":
		return {"w": [house, snappedf(atan2(end.normal.z, end.normal.x), 0.01)]}
	return {}


## The crown with the wind beside that of `t`, −1 = none.
func _next_crown(t: Object) -> int:
	var all := _trees()
	var environment := _world.module(&"environment")
	var wind: Vector3 = environment.wind if environment else Vector3(0.8, 0.35, 0.6)
	var best := -1
	var most := -INF
	for other: Object in all.near(t.at.x, t.at.z, CROWN_R):
		var way := Vector2(other.at.x - t.at.x, other.at.z - t.at.z)
		if other.id == t.id or other.down or way.length() - all.crown(t).x - all.crown(other).x > CROWN_GAP:
			continue
		var k := way.normalized().dot(Vector2(wind.x, wind.z)) - 0.05 * way.length()
		if k > most:
			most = k
			best = other.id
	return best


# ---------------------------------------------------------------- the news

func take(ev: Dictionary) -> void:
	_now = Time.get_ticks_msec() / 1000.0
	for row: Array in ev.get("r", []):
		var b := Burning.new()
		b.id = int(row[0])
		b.until = _now + row[1]
		trees[b.id] = b
		_column("t%d" % b.id)
	for row: Array in ev.get("w", []):
		var s := Square.new()
		s.id = int(row[0])
		s.normal = Vector3(cos(row[4]), 0, sin(row[4]))
		s.until = _now + row[5]
		s.house = int(row[6])
		s.blaze = _fire._blaze(s.id, 0.0, 0.5)
		s.blaze.at = Vector3(row[1], row[2], row[3])
		s.blaze.normal = s.normal
		s.blaze.size = 1.25
		s.blaze.until = s.until
		squares[s.id] = s
		if s.house >= 0:
			_column("h%d" % s.house)
	for id: Variant in ev.get("wo", []):
		squares.erase(int(id))
	for row: Array in ev.get("k", []):
		_soot(Vector3(row[0], row[1], row[2]), Vector3(cos(row[3]), 0, sin(row[3])))
	for row: Array in ev.get("kt", []):
		charred[int(row[0])] = _now - row[1]


func _column(id: String) -> void:
	if not _columns.any(func(c: Dictionary) -> bool: return c.id == id) and _columns.size() < 4 * COLUMNS:
		_columns.append({"id": id, "p": Vector3.INF, "until": INF, "next": 0.0})


func _soot(at: Vector3, normal: Vector3) -> void:
	var fx := _world.module(&"fx")
	if fx and fx.get("soot"):
		fx.soot.add(at + Vector3(0, randf_range(-0.2, 0.2), 0), normal, randf_range(1.9, 2.3))


# ---------------------------------------------------------------- the frame

## All flames of the wood as fires of the module.
func blazes() -> Array:
	var out: Array[FireModule.Blaze] = []
	for s: Square in squares.values():
		if s.known:
			out.append(s.blaze)
	for b: Burning in trees.values():
		out.append_array(b.blazes)
	return out


func smokes(from: Vector3, to: Vector3) -> bool:
	for c in _columns:
		if c.p != Vector3.INF:
			var p := Vector2(c.p.x, c.p.z)
			if Geometry2D.get_closest_point_to_segment(p, Vector2(from.x, from.z), Vector2(to.x, to.z)).distance_to(p) < SMOKE_R:
				return true
	return false


func step(delta: float, now: float, eye: Vector3, fx: Node) -> void:
	_now = now
	for id: int in trees.keys():
		_step_tree(trees[id], delta, eye, fx)
	var gone: Array[int] = []
	for id: int in squares.keys():
		var s := squares[id]
		if s.until <= now:
			squares.erase(id)
			if s.known:
				_soot(s.blaze.at, s.normal)
		elif now >= s.look_at and s.blaze.at.distance_to(eye) < SEES:
			s.look_at = now + LOOK_S
			_look(s, gone)
	if gone:
		var weapons := _world.module(&"weapons")
		if weapons:
			weapons.tell({"t": "wgone", "i": gone})
	_smoke(eye, fx)
	# the char of a tree fades with the time, and a tile that comes back shows it again
	_fade_in -= delta
	if _fade_in <= 0.0:
		_fade_in = 0.5
		for id: int in charred.keys():
			var age := now - charred[id]
			_burn_tree(id, 0.0 if age >= CHAR_S else clampf((CHAR_S - age) / 60.0, 0.0, 1.0))
			if age >= CHAR_S:
				charred.erase(id)


func _burn_tree(id: int, part: float) -> void:
	var all := _trees()
	var t: Object = all.by_id.get(id) if all else null
	if t:
		all.burn(t, part)


## The face behind the square, on the ground of this page. Without one the server lets it go out.
func _look(s: Square, gone: Array[int]) -> void:
	var territory := _world.module(&"territory")
	if territory and not territory.ready_at(s.blaze.at.x, s.blaze.at.z, s.blaze.at.y):
		return
	var hit := _world.ray(s.blaze.at + s.normal * 0.6, s.blaze.at - s.normal * 0.6, Site.LAYER_WORLD | Site.LAYER_DOORS | 128)
	if hit and absf(hit.normal.y) < 0.5 and hit.normal.dot(s.normal) > 0.5 and hit.surface != "tile":
		s.blaze.at = hit.position
		if not s.known:
			s.known = true
			_soot(s.blaze.at, s.normal)
	else:
		squares.erase(s.id)
		gone.append(s.id)


func _step_tree(b: Burning, delta: float, eye: Vector3, fx: Node) -> void:
	if b.until <= _now:
		trees.erase(b.id)
		charred[b.id] = _now
		return
	var all := _trees()
	b.plant = all.by_id.get(b.id) if all else null
	if b.plant == null:
		b.blazes.clear()
		return
	var t: Object = b.plant
	var age := TREE_S - (b.until - _now)
	var crown: Vector2 = all.crown(t)
	var far: float = t.at.distance_to(eye)
	# the fire climbs the trunk, then the whole crown burns; its places move with a tree that falls
	var parts := 9 if far < FireModule.NEAR else 4
	var front := clampf((age - CLIMB_S) / 12.0, 0.0, 1.0)      # it goes up through the crown
	if b.blazes.size() != parts:
		b.blazes.clear()
		for i in parts:
			b.blazes.append(_fire._blaze(b.id * 8 + i, 0.0, 0.4))
			b.blazes[i].hangs = true
	var top := clampf(age / CLIMB_S, 0.05, 1.0)
	var fades := clampf((b.until - _now) / 6.0, 0.15, 1.0)
	for i in parts:
		var z := b.blazes[i]
		z.until = b.until
		if i < 2 or age < CLIMB_S:
			z.at = t.point(crown.y * top * (i + 0.5) / (2 if age >= CLIMB_S else parts))
			z.wide = 0.25 + t.r
			z.size = 1.0
		else:
			var turn: float = TAU * (i * 0.618 + t.hash)
			var out: float = crown.x * (0.35 + 0.4 * fmod(i * 0.37, 1.0))
			z.at = t.point(crown.y + crown.x * (0.35 * sin(turn * 1.7) + lerpf(-0.5, 0.5, front))) + Vector3(cos(turn), 0, sin(turn)) * out
			z.wide = crown.x * 0.45
			z.size = HEAD * fades
	if age > BLACK_S:
		all.burn(t, clampf((age - BLACK_S) / 9.0, 0.0, 1.0))
	if age > CLIMB_S * 0.7:
		b.leaves -= delta
		if fx and b.leaves <= 0.0 and far < 70.0 and age < 16.0:      # burning leaves fall
			b.leaves = 0.12
			fx.embers(t.point(crown.y) + Vector3(randfn(0, 0.4), 0, randfn(0, 0.4)) * crown.x, 2)
			fx.particles({"n": 1, "p": t.point(crown.y), "jitter": 0.7 * crown.x, "spread": 0.6, "tile": 4, "color": 0x1c1512, "size": 0.05, "life": [2.0, 4.0], "gravity": 0.12, "drag": 1.8, "spin": 5.0, "hold": true})


## The black columns: the nearest ones, one cloud of them each 0.5 s.
func _smoke(eye: Vector3, fx: Node) -> void:
	for i in range(_columns.size() - 1, -1, -1):
		var c := _columns[i]
		var at := Vector3.INF
		if c.id[0] == "t":
			var b: Burning = trees.get(int(c.id.substr(1)))
			if b:
				at = b.plant.at + Vector3(0, b.plant.h * 0.8, 0) if b.plant and TREE_S - (b.until - _now) > CLIMB_S else Vector3.INF
				c.until = INF
			elif c.until == INF:
				c.until = _now + SMOKE_S
		else:
			var house := int(c.id.substr(1))
			var there := false
			for s: Square in squares.values():
				if s.house == house:
					there = true
					if s.known and (at == Vector3.INF or s.blaze.at.y > at.y):
						at = s.blaze.at + s.normal * 0.4 + Vector3(0, 0.8, 0)
			if there:
				c.until = INF
			elif c.until == INF:
				c.until = _now + SMOKE_S
		if at != Vector3.INF:
			c.p = at
		if _now >= c.until:
			_columns.remove_at(i)
	if fx == null:
		return
	var shown := _columns.filter(func(c: Dictionary) -> bool: return c.p != Vector3.INF and c.until == INF)
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.p.distance_squared_to(eye) < b.p.distance_squared_to(eye))
	for c: Dictionary in shown.slice(0, COLUMNS):
		if _now >= c.next and c.p.distance_to(eye) < 600.0:
			c.next = _now + 0.5
			fx.smoke(c.p + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)), Vector3(0.9, randf_range(1.8, 2.6), 0.6), SMOKE_S, 1.6, 5.5, Color(0.012, 0.010, 0.009), 0.55)
