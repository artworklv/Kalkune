class_name FolkLines
extends RefCounted
## The eyes of the survivors without a squad, those of the calls, the quests and the yard. The server has no houses: the page of the player nearest to
## a survivor says two times a second (`fsee` with an empty sector) which zombies he has before his gun. When a wall is in the way, it looks for a
## corner near him, from which he can lean out and fire, and offers it to the server.

const EVERY := 500                 ## ms
const FAR := 75.0                  ## m from the own player
const SIGHT := 34.0                ## m: the server lets him shoot at 32
const ZOMBIES := 4                 ## the nearest ones for one person
const RINGS: Array[float] = [0.5, 1.0, 1.6, 2.3, 3.2, 4.2, 5.2]      ## m: the places round him
const AROUND := 12
const TRIES := 2                   ## places in one frame
const OPEN := 1.5                  ## a place without a cover counts as if it were so much farther away, m
const NEAR_WALL := 2.5             ## m: the cover is no farther ahead than this
const SHOULDER := 0.1              ## m: the gun is at the right shoulder
const BODY := 0.3                  ## m
const AGAIN := 2500                ## ms after a search without a place

## The search for one person.
class Search:
	extends RefCounted
	var z: Zombie
	var from: Vector3
	var next := 0
	var places: Array[Vector3] = []      ## against `from`, the nearest first
	var best := {}                       ## {at, side}
	var cost := INF
	var ends := 0                        ## ms: when it found nothing

var searches: Dictionary[int, Search] = {}

var _world: World
var _folk: Node
var _send: Callable
var _next := 0
var _shape := PhysicsShapeQueryParameters3D.new()


func _init(world: World, folk: Node, send: Callable) -> void:
	_world = world
	_folk = folk
	_send = send
	_shape.shape = CapsuleShape3D.new()
	_shape.shape.radius = BODY
	_shape.shape.height = 1.5
	_shape.collision_mask = FolkWatch.MASK


## The server knows now that this page looks: nobody near it fires without its word.
func hello() -> void:
	searches.clear()
	_send.call({"t": "fsee", "s": "", "l": []})


func clear() -> void:
	searches.clear()


func step() -> void:
	var now := Time.get_ticks_msec()
	if now >= _next:
		_next = now + EVERY
		_report(now)
	for id: int in searches:
		var s := searches[id]
		if s.next < s.places.size() and s.ends == 0:
			_look(s, now)
			break                          # one person in a frame


func _report(now: int) -> void:
	var players := FolkWatch.standing(_world)
	var sees: Array[Array] = []
	var corners: Array[Array] = []
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec or n.state not in ["stand", "shoot", "follow", "wait"] and not _guards(n) or not _mine(n):
			continue
		var near := _zombies(n)
		var beside := n.pose == Survivor.Pose.CORNER or n.pose == Survivor.Pose.LEANS
		if near.is_empty() and not beside:
			searches.erase(id)
			continue
		var side := n.side() if beside else 0
		var list: Array[int] = []
		for z in near:
			if line(_world, n.goal, z, side, players, _hull(n)):
				list.append(z.id)
		sees.append([id, list])
		if list or beside or n.state not in ["stand", "shoot"] or n.goal.distance_to(n.position) > 0.5:
			searches.erase(id)
			continue
		var s: Search = searches.get(id)
		if s == null or s.from.distance_to(n.goal) > 0.3 or s.ends and now > s.ends + AGAIN:
			searches[id] = _search(n, near[0])
		elif s.best and (s.ends or s.next >= s.places.size()):
			var at: Vector3 = s.best.at
			corners.append([id, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), s.best.side])
	if sees:
		_send.call({"t": "fsee", "s": "", "l": sees, "c": corners})


## The guard of a convoy at his window.
static func _guards(n: Survivor) -> bool:
	return n.state == "ride" and n.convoy != "" and n.car.size() == 2 and int(n.car[1]) == 1


## His own car is not before his gun.
func _hull(n: Survivor) -> Array[RID]:
	var vehicles := _world.module(&"vehicles")
	if n.state != "ride" or vehicles == null or n.car.is_empty() or not vehicles.has_vehicle(int(n.car[0])):
		return []
	var body: Chassis = vehicles.list[int(n.car[0])].body
	return [body.get_rid(), body.shell_rid()]


## This page has the player nearest to him.
func _mine(n: Survivor) -> bool:
	var own := _world.player.position.distance_to(n.goal)
	if own > FAR:
		return false
	var players := _world.module(&"players")
	return players == null or players.living().all(func(p: Dictionary) -> bool: return p.feet.distance_to(n.goal) >= own)


func _zombies(n: Survivor) -> Array[Zombie]:
	var out: Array[Zombie] = []
	var zombies := _world.module(&"zombies")
	if zombies:
		for id: int in zombies.all:
			var z: Zombie = zombies.all[id]
			if z.mode not in FolkWatch.ASLEEP and z.draw.distance_to(n.goal) < SIGHT and absf(z.draw.y - n.goal.y) < Survivor.SIGHT_Y:
				out.append(z)
	out.sort_custom(func(a: Zombie, b: Zombie) -> bool: return a.draw.distance_squared_to(n.goal) < b.draw.distance_squared_to(n.goal))
	out.resize(mini(out.size(), ZOMBIES))
	return out


# ---------------------------------------------------------------- the line of a gun

## The gun of a person with the feet at `at`, who leans to `side`, against somebody at `to`.
static func gun(at: Vector3, to: Vector3, side: int) -> Vector3:
	var way := Vector3(to.x - at.x, 0, to.z - at.z).normalized()
	return at + Vector3(-way.z, 0, way.x) * (side * Survivor.LEAN if side else SHOULDER) + Vector3(0, FolkWatch.EYE, 0)


## Nothing is between the gun and the zombie: from the chest along the barrel to its body, and beside the barrel in the first metres.
static func line(world: World, at: Vector3, z: Zombie, side: int, players: Array[Vector4], without: Array[RID] = []) -> bool:
	var to := z.draw + Survivor.chest(z)
	var from := gun(at, to, side)
	if FolkWatch.meets(from, to, players, FolkWatch.FREE):
		return false
	var chest := gun(at, to, 0)
	if side and not is_free(world, chest, from, without):
		return false
	if not is_free(world, from, to, without):
		return false
	var way := from.direction_to(to)
	var beside := way.cross(Vector3.UP).normalized() * 0.07
	var first := way * minf(3.0, from.distance_to(to) - 0.4)
	return first.length() < 0.5 or is_free(world, from + beside, from + beside + first, without) and is_free(world, from - beside, from - beside + first, without)


## Wire stops no round.
static func is_free(world: World, from: Vector3, to: Vector3, without: Array[RID] = []) -> bool:
	return hit(world, from, to, without).is_empty()


static func hit(world: World, from: Vector3, to: Vector3, without: Array[RID] = []) -> Dictionary:
	for i in 4:
		var found := world.ray(from, to, FolkWatch.MASK, without)
		if found.is_empty() or not found.collider.get_meta("see_through", false):
			return found
		from = found.position + from.direction_to(to) * 0.02
	return {}


# ---------------------------------------------------------------- the search for a corner

func _search(n: Survivor, z: Zombie) -> Search:
	var s := Search.new()
	s.z = z
	s.from = n.goal
	s.places.append(Vector3.ZERO)
	for r in RINGS:
		for i in AROUND:
			s.places.append(Vector3(r, 0, 0).rotated(Vector3.UP, TAU * (i + 0.5 * (RINGS.find(r) % 2)) / AROUND))
	return s


func _look(s: Search, now: int) -> void:
	for i in TRIES:
		if s.next >= s.places.size() or s.places[s.next].length() >= s.cost:
			s.ends = now
			return
		var off := s.places[s.next]
		s.next += 1
		var found := place(s.from, off, s.z)
		if found:
			var cost := off.length() + (OPEN if found.side == 0 else 0.0)
			if cost < s.cost:
				s.best = found
				s.cost = cost
	if s.next >= s.places.size():
		s.ends = now


## What a person at `from` has at the place `off` beside him: {at, side}, side −1 or 1 = he leans out of a cover, 0 = he sees the zombie from there; {} = nothing.
func place(from: Vector3, off: Vector3, z: Zombie) -> Dictionary:
	var at := from + off
	if off:
		var floor_ := _world.ray(at + Vector3(0, 1.2, 0), at - Vector3(0, 1.2, 0), Site.LAYER_WORLD)
		if floor_.is_empty() or floor_.normal.y < 0.7:
			return {}
		at.y = floor_.position.y
		_shape.transform.origin = at + Vector3(0, 0.35 + 0.75, 0)
		if _world.get_world_3d().direct_space_state.intersect_shape(_shape, 1):
			return {}
		for h: float in [0.45, 1.2]:             # a straight way there
			if not _world.ray(from + Vector3(0, h, 0), at + Vector3(0, h, 0), FolkWatch.MASK).is_empty():
				return {}
	var to := z.draw + Survivor.chest(z)
	var chest := gun(at, to, 0)
	var cover := hit(_world, chest, to)
	if cover.is_empty():
		return {"at": at, "side": 0} if line(_world, at, z, 0, []) else {}
	if cover.position.distance_to(chest) > NEAR_WALL:
		return {}
	for side: int in [1, -1]:
		if line(_world, at, z, side, []):
			return {"at": at, "side": side}
	return {}
