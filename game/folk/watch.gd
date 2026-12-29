class_name FolkWatch
extends RefCounted
## The eyes of the squads (#132). The server has no houses: it asks the page of the player nearest to a squad (`fwatch`) which zombies each
## person sees, and this page answers (`fsee`) two times a second. Without an answer a squad stays hidden and does not shoot.

const EVERY := 500                 ## ms between two reports
const FAR := 60.0                  ## m
const ZOMBIES := 6                 ## the nearest ones of a report
const RAYS := 12                    ## in one frame, for all squads
const EYE := 1.42                  ## m over the feet: the barrel of a gun at the shoulder
const OWN_WALL := 1.6              ## m: over a wall this near he leans and shoots
const FREE := 0.6                  ## m between a player and a line of fire …
const PLAYERS := 25.0              ## … in its first part, m
const MASK := Site.LAYER_WORLD | Site.LAYER_DOORS | Chassis.LAYER
const ASLEEP: Array[int] = [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.DEAD]

## The report of one squad on its way.
class Look:
	extends RefCounted
	var sec: String
	var next := 0                  ## ms: the next report starts
	var pairs: Array[Array] = []   ## [Survivor, Zombie] without a ray yet
	var sees: Dictionary[int, Array] = {}
	var aside: Dictionary[int, Array] = {}      ## survivor -> [those whom he sees when he leans to the left, … to the right]

var looks: Dictionary[String, Look] = {}
var rays := 0                      ## of the last frame, for the tests

var _world: World
var _squads: Squads
var _send: Callable
var _own: Dictionary[int, Array] = {}      ## survivor -> the bodies of the walls before him
var _turn := 0


func _init(world: World, squads: Squads, send: Callable) -> void:
	_world = world
	_squads = squads
	_send = send


func take(ev: Dictionary) -> void:
	if ev.t == "fwatch":
		if ev.on:
			var l := Look.new()
			l.sec = ev.sec
			looks[l.sec] = l
		else:
			looks.erase(str(ev.sec))


func clear() -> void:
	looks.clear()
	_own.clear()


func step() -> void:
	rays = 0
	if looks.is_empty():
		return
	var players := standing(_world)
	var now := Time.get_ticks_msec()
	var list := looks.values()
	for i in list.size():                  # two squads take turns
		var l: Look = list[(i + _turn) % list.size()]
		if l.pairs.is_empty() and now >= l.next:
			l.next = now + EVERY
			_begin(l)
		while l.pairs and rays < RAYS:
			var pair: Array = l.pairs.pop_back()
			var n: Survivor = pair[0]
			var z: Zombie = pair[1]
			if FolkLines.line(_world, n.position, z, 0, players, own(n)):
				l.sees[n.id].append(z.id)
			elif not FolkLines.is_free(_world, FolkLines.gun(n.position, z.draw, 0), z.draw + Survivor.chest(z), own(n)):      # not for a player in the way
				for i_ in 2:
					if FolkLines.line(_world, n.position, z, [-1, 1][i_], players, own(n)):
						l.aside[n.id][i_].append(z.id)
						break
			rays += 3
			if l.pairs.is_empty():
				_tell(l)
	_turn += 1


func _begin(l: Look) -> void:
	l.sees.clear()
	l.aside.clear()
	var people := _squads.of(l.sec).filter(func(n: Survivor) -> bool: return n.state != "down")
	var zombies := _near(people)
	for n: Survivor in people:
		l.sees[n.id] = []
		l.aside[n.id] = [[], []]
		_own[n.id] = _walls(n)
	# from the back: the nearest one comes first in the answer
	for i in range(zombies.size() - 1, -1, -1):
		for n: Survivor in people:
			if zombies[i].draw.distance_to(n.position) <= FAR:
				l.pairs.append([n, zombies[i]])
	if l.pairs.is_empty():
		_tell(l)


func _tell(l: Look) -> void:
	var out: Array[Array] = []
	var corners: Array[Array] = []
	for id in l.sees:
		if l.sees[id]:
			out.append([id, l.sees[id]])
			continue
		var i := 1 if l.aside[id][1].size() >= l.aside[id][0].size() else 0
		if l.aside[id][i]:                 # only round the edge of something
			out.append([id, l.aside[id][i]])
			corners.append([id, 0.0, 0.0, 0.0, [-1, 1][i]])
	_send.call({"t": "fsee", "s": l.sec, "l": out, "c": corners})


## The zombies nearest to the squad, those that sleep not among them.
func _near(people: Array) -> Array[Zombie]:
	var out: Array[Zombie] = []
	var zombies := _world.module(&"zombies")
	if zombies == null or people.is_empty():
		return out
	var middle := Vector3.ZERO
	for n: Survivor in people:
		middle += n.position / people.size()
	for id: int in zombies.all:
		var z: Zombie = zombies.all[id]
		if z.mode not in ASLEEP and z.draw.distance_to(middle) <= FAR + 5.0:
			out.append(z)
	out.sort_custom(func(a: Zombie, b: Zombie) -> bool: return a.draw.distance_squared_to(middle) < b.draw.distance_squared_to(middle))
	out.resize(mini(out.size(), ZOMBIES))
	return out


## The walls over which he leans his gun.
func own(n: Survivor) -> Array[RID]:
	return _own.get(n.id, [] as Array[RID])


func _walls(n: Survivor) -> Array[RID]:
	var out: Array[RID] = []
	var works := _world.module(&"works")
	if works:
		for p: Object in works.near(n.position, OWN_WALL):
			if p.body:
				out.append(p.body.get_rid())
	return out


## The living players who are not in a vehicle: their feet, w = how high they are.
static func standing(world: World) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var net := world.module(&"net")
	if net and net.mode == "play" and net.alive and not net.seated:
		var p := world.player
		out.append(Vector4(p.position.x, p.position.y, p.position.z, 0.5 if p.prone else 1.2 if p.crouched else 1.8))
	var players := world.module(&"players")
	if players:
		for d: Dictionary in players.living():
			if d.seat.is_empty():
				out.append(Vector4(d.feet.x, d.feet.y, d.feet.z, 0.5 if d.prone else 1.2 if d.crouched else 1.8))
	return out


## A player is nearer than `radius` to the first part of the line.
static func meets(from: Vector3, to: Vector3, players: Array[Vector4], radius: float) -> bool:
	var end := from + (to - from).limit_length(PLAYERS)
	for p in players:
		var feet := Vector3(p.x, p.y, p.z)
		var pair := Geometry3D.get_closest_points_between_segments(from, end, feet, feet + Vector3(0, p.w, 0))
		if pair[0].distance_squared_to(pair[1]) < radius * radius:
			return true
	return false
