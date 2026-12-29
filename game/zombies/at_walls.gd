class_name ZombieWalls
extends RefCounted
## The dead at the sandbag walls (#130): who climbs over, who leaps, who tears it down. The way of the worker says where a wall is worth it;
## who has no such way (it hunts a survivor) does it at the wall that is in its line. The clips and the ways of the root come from
## wall_clips.json (blender/build_walls.py of kalkune-16): the root starts `at` m before the middle line and ends `over` m farther.

const Mode := ZombieKinds.Mode
enum Do { CLIMB, LEAP, TEAR }

const CLIPS: Array[String] = ["WallClimb", "WallVault", "WallTear"]
const LOW := 0.45                 ## m: over a lower stump a body steps …
const BELLY := 0.15               ## … and one that crawls over nothing higher than this
const HALF := 0.8                 ## m: from here on a wall needs the whole time
const SHORT := 0.6                ## … below it this part of it
const MOST := 1.3                 ## m: only who leaps comes over a higher one
const ROOM := 0.8                 ## m of the wall for one who climbs
const FISTS := 0.6                ## m of the wall for one who tears
const FAR := 6.0                  ## m: so far it looks for a free place at the same line
const TEARERS := 3                ## at one piece, as on the server
const SEES := 1.6                 ## m ahead: the wall in the line of who has no way
const FALLS := 0.5                ## the part of the hits in a climb after which it falls back …
const HOLDS := 0.55               ## … in this first part of the climb
const TEAR_S := 1.6               ## s of the clip WallTear, and the blow in it
const TEAR_HIT := 0.5
const NEAR := 0.62                ## m from the middle line: a body that tears

## One zombie at one wall.
class Over:
	extends RefCounted
	var does: Do
	var id: int                   ## of the piece
	var spot: Vector3             ## on its middle line, at the height of the ground before it
	var way: Vector3              ## to the other side
	var s := 0.0                  ## where along the piece
	var land: Vector3
	var t := -1.0                 ## s of the clip; below 0 it still goes to its place
	var length := 1.0
	var lift := 0.0               ## m of this wall over that of the clip
	var waits := 0.0              ## s on the way to the place …
	var most := 2.5               ## … and how long it tries

static var data: Dictionary = (load("res://zombies/wall_clips.json") as JSON).data

var brain: ZombieBrain:           ## weak: the brain has this object
	get: return _brain.get_ref()
	set(to): _brain = weakref(to)
var _brain: WeakRef
var _world: World
var _effects: ZombieEffects


func _init(world: World, effects: ZombieEffects) -> void:
	_world = world
	_effects = effects


func _works() -> Node:
	var works := _world.module(&"works")
	return works if works and not works.pieces.is_empty() else null


## m over the place of the piece: what stands of it.
static func top_of(works: Node, p: Object) -> float:
	return minf(float(works.kind_of(p).height), p.rows * WorksLayout.ROW + WorksLayout.LEVEL) if p.rows else 0.0


## What the worker knows of a piece: [id, m that it is worth, y, top, both ends of each leg].
static func row_of(works: Node, p: Object) -> Array:
	var top := top_of(works, p)
	var share: float = p.health / maxf(1.0, p.sacks * float(works.walls.sack.health))
	var out := [p.id, snappedf(1.0 + 5.0 * share if top > HALF else 0.5 + 2.5 * share, 0.5), snappedf(p.place.y, 0.01), snappedf(top, 0.01)]
	for l: Array in works.kind_of(p).legs:
		for i: int in [0, 2]:
			var at: Vector3 = p.pose() * Vector3(l[i], 0, l[i + 1])
			out.append_array([snappedf(at.x, 0.01), snappedf(at.z, 0.01)])
	return out


## The first standing piece between two places: [piece, the place on its middle line, the way over it], [] = none.
func between(from: Vector3, to: Vector3, step := LOW) -> Array:
	var works := _works()
	if works == null:
		return []
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var best := []
	var least := INF
	for p: Object in works.near((from + to) / 2.0, a.distance_to(b) / 2.0 + 0.1):
		if top_of(works, p) < step or absf(p.place.y - from.y) > 1.2:
			continue
		var pose: Transform3D = p.pose()
		for l: Array in works.kind_of(p).legs:
			var u: Vector3 = pose * Vector3(l[0], 0, l[1])
			var v: Vector3 = pose * Vector3(l[2], 0, l[3])
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, Vector2(u.x, u.z), Vector2(v.x, v.z))
			if hit == null or a.distance_to(hit) > least:
				continue
			least = a.distance_to(hit)
			var line := (v - u).normalized()
			var way := Vector3(-line.z, 0, line.x)
			best = [p, Vector3(hit.x, from.y, hit.y), way if way.dot(to - from) > 0.0 else -way]
	return best


# ---------------------------------------------------------------- the step

## The next place of the way is behind a wall, or one is in the straight line to `to`. True = the wall has it now.
func meets(z: Zombie, h: float, to: Vector3) -> bool:
	var line := z.position.direction_to(Vector3(to.x, z.position.y, to.z))
	var far := minf(SEES, Vector2(to.x - z.position.x, to.z - z.position.z).length())
	var found := between(z.position, z.position + line * far, _step_of(z))
	if found.is_empty():
		return false
	return _begin(z, h, found[0], found[1], found[2])


static func _step_of(z: Zombie) -> float:
	return BELLY if z.crawls() else LOW


func _begin(z: Zombie, h: float, p: Object, spot: Vector3, way: Vector3) -> bool:
	var works := _works()
	if z.k == ZombieKinds.BRUTE:          # his charge goes through it
		if z.special > 14.0 or z.position.distance_to(spot) > 3.0:
			return false
		z.special = 16.0
		brain._ram(z, way, 1.2)
		return true
	if _takes(z, p, spot, way):
		return true
	for at: Array in _beside(z, p, way):       # all places are taken: the next piece
		if _takes(z, at[0], at[1], at[2]):
			return true
	if z.side_time <= 0.0:
		_along(z, way)
	return false


## The other pieces of the same line, the nearest first: [piece, the place on its middle line, the way over it].
func _beside(z: Zombie, p: Object, way: Vector3) -> Array:
	var works := _works()
	var out := []
	for q: Object in works.near(z.position, FAR):
		if q == p or top_of(works, q) < _step_of(z) or absf(q.place.y - z.position.y) > 1.2:
			continue
		for l: Array in works.kind_of(q).legs:
			var u: Vector3 = q.pose() * Vector3(l[0], 0, l[1])
			var v: Vector3 = q.pose() * Vector3(l[2], 0, l[3])
			var line := (v - u).normalized()
			var over := Vector3(-line.z, 0, line.x)
			if over.dot(way) < 0.0:
				over = -over
			var at := Geometry3D.get_closest_point_to_segment(Vector3(z.position.x, u.y, z.position.z), u, v)
			at.y = z.position.y
			if over.dot(way) > 0.6 and over.dot(at - z.position) > 0.0:
				out.append([q, at, over])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1].distance_squared_to(z.position) < b[1].distance_squared_to(z.position))
	return out


## It takes a free place at the piece `p`: over it, or to tear it down.
func _takes(z: Zombie, p: Object, spot: Vector3, way: Vector3) -> bool:
	var top := top_of(_works(), p)
	var o := Over.new()
	o.id = p.id
	o.way = way
	o.does = _choice(z, top)
	if o.does != Do.TEAR:
		if not _place(z, o, p, spot, ROOM) or not _lands(z, o, p, top):
			o.does = Do.TEAR
	if o.does == Do.TEAR:
		if not _place(z, o, p, spot, FISTS):
			return false
		o.length = maxf(z.kind.cd, 0.8)
	o.most = 2.5 + z.position.distance_to(o.spot) / maxf(0.5, z.kind.speed * z.pace)
	z.over = o
	z.attack = {}
	return true


## Somebody can stand on the other side.
func _lands(z: Zombie, o: Over, p: Object, top: float) -> bool:
	var clip: Dictionary = data.clips[CLIPS[o.does]]
	o.length = float(clip.s) * (SHORT if top < HALF else 1.0)
	o.land = o.spot + o.way * (float(clip.over) - float(clip.at))
	o.land.y = brain.floor_at(o.land, 1.0, 2.6)
	o.lift = p.place.y + top - o.spot.y - float(data.top)
	return not is_nan(o.land.y) and brain.free_at(z, o.land)


## Along the wall, to the side where fewer of the others are. Who comes back at once is between two of them: he goes back from the wall first.
func _along(z: Zombie, way: Vector3) -> void:
	var right := way.cross(Vector3.UP)
	var more := 0
	for id in brain.all:
		var other: Zombie = brain.all[id]
		var s := (other.position - z.position).dot(right)
		if other != z and other.position.distance_squared_to(z.position) < 16.0:
			more += int(s > 0.2) - int(s < -0.2)
	z.side = -1.4 if more < 0 or more == 0 and (z.id & 1) == 0 else 1.4      # plus = to the left
	z.side_time = 1.6
	if brain.clock - z.along_at < 3.0:
		z.side *= 1.7
		z.side_time = 1.0
	z.along_at = brain.clock


func _choice(z: Zombie, top: float) -> Do:
	if z.boss() or z.crawls() or z.k == ZombieKinds.FAT or z.lost & ZombieKinds.ARMS == ZombieKinds.ARMS:
		return Do.TEAR
	if z.kind.has("run"):
		return Do.LEAP
	return Do.CLIMB if top <= MOST else Do.TEAR


## A free place on the piece near `spot`: `o.spot`. False = the others have them all.
func _place(z: Zombie, o: Over, p: Object, spot: Vector3, wide: float) -> bool:
	var tears := o.does == Do.TEAR
	var line := Vector3(o.way.z, 0, -o.way.x)
	var taken: Array[float] = []
	var beats := 0
	for id in brain.all:
		var other: Over = brain.all[id].over
		if other == null or other.id != p.id or id == z.id:
			continue
		beats += int(other.does == Do.TEAR)
		taken.append((other.spot - spot).dot(line))
	if tears and beats >= TEARERS:
		return false
	var works := _works()
	for by: float in [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, 1.5, -1.5]:
		if taken.any(func(s: float) -> bool: return absf(s - by) < wide):
			continue
		var at := spot + line * by
		if works.apart_from(p, at) < 0.05:
			o.spot = at
			return true
	return false


## The wall has it: to its place, then the climb, the leap or the blows. False = it is free.
func keeps(z: Zombie, h: float) -> bool:
	var o := z.over
	if o == null:
		return false
	var works := _works()
	var p: Object = works.pieces.get(o.id) if works else null
	if o.t < 0.0:
		if p == null or top_of(works, p) < _step_of(z):
			leave(z)
			return false
		return _go(z, h, o)
	if o.does == Do.TEAR:
		return _tear(z, h, o, p)
	_cross(z, h, o)
	return true


func leave(z: Zombie) -> void:
	z.over = null
	if z.mode == Mode.BASH or z.mode == Mode.AIR:
		brain.set_mode(z, Mode.CRAWL if z.crawls() else Mode.WALK)


## From the middle line to the place where its clip begins.
func _go(z: Zombie, h: float, o: Over) -> bool:
	var back: float = maxf(NEAR, z.kind.r + 0.2) if o.does == Do.TEAR else float(data.clips[CLIPS[o.does]].at)
	var place := o.spot - o.way * back
	var to := Vector3(place.x - z.position.x, 0, place.z - z.position.z)
	o.waits += h
	brain.face(z, z.position + o.way, h, 9.0)
	var turned := absf(wrapf(z.yaw - atan2(-o.way.x, -o.way.z), -PI, PI))
	if (to.length() < 0.10 and turned < 0.25) or (o.waits > o.most - 1.3 and to.length() < 0.45):
		o.t = 0.0
		z.velocity = Vector3.ZERO
		if o.does != Do.TEAR:
			o.spot += Vector3(z.position.x - place.x, 0, z.position.z - place.z)      # it begins where it stands
			o.spot.y = z.position.y
			_effects.sound("cloth", z.position + Vector3.UP, 1.0, 0.0, 0.8)
		return true
	if o.waits > o.most:                 # somebody stands there
		leave(z)
		_along(z, o.way)
		return false
	var speed := maxf(1.0, z.kind.speed * z.pace) if to.length() > 0.4 else 1.2
	z.velocity = to.normalized() * minf(speed, to.length() / h)
	brain.stay(z, h, Mode.CRAWL if z.crawls() else Mode.RUN if z.kind.has("run") else Mode.WALK)
	return true


## m from the start of the clip to the root at its second `t`.
static func root_at(clip: Dictionary, t: float) -> float:
	var f := t * 30.0
	var i := mini(int(f), clip.root.size() - 1)
	return lerpf(clip.root[i], clip.root[mini(i + 1, clip.root.size() - 1)], f - int(f))


func _cross(z: Zombie, h: float, o: Over) -> void:
	var clip: Dictionary = data.clips[CLIPS[o.does]]
	o.t += h
	var k := minf(1.0, o.t / o.length)
	var gone := root_at(clip, k * float(clip.s))
	var start := o.spot - o.way * float(clip.at)
	var at := start + o.way * gone
	at.y = lerpf(o.spot.y, o.land.y, smoothstep(0.45, 0.9, k)) + o.lift * smoothstep(0.15, 0.4, k) * (1.0 - smoothstep(0.65, 0.85, k))
	z.velocity = (at - z.position) / h * Vector3(1, 0, 1)
	z.position = at
	z.yaw = atan2(-o.way.x, -o.way.z)
	brain.set_mode(z, Mode.AIR)
	if k >= 1.0:
		z.over = null
		z.position = Vector3(at.x, o.land.y, at.z)
		z.fall = 0.0
		z.way.clear()
		z.cooldown = maxf(z.cooldown, 0.25)
		brain.set_mode(z, Mode.RUN if z.kind.has("run") else Mode.WALK)


func _tear(z: Zombie, h: float, o: Over, p: Object) -> bool:
	if p == null or top_of(_works(), p) < _step_of(z):
		leave(z)
		return false
	var was := o.t
	o.t += h
	z.velocity = Vector3.ZERO
	brain.face(z, z.position + o.way, h, 5.0)
	brain.stay(z, h, Mode.BASH)
	var hit := _hit_of(z, o.length)
	if fposmod(was, o.length) < hit and fposmod(was, o.length) + h >= hit:
		brain.says.emit({"t": "zwall", "z": z.id, "b": o.id})
	if floorf(o.t / o.length) > floorf(was / o.length):      # after a blow: another way can be open now, or he is in reach
		var free: bool = z.sees and z.position.distance_to(brain._hunt.feet) < z.kind.reach * 0.88
		var could := _choice(z, top_of(_works(), p)) != Do.TEAR      # there was no place to climb: perhaps now
		if free or could or not _leads_here(z, o):
			leave(z)
			return false
	return true


## Its way still goes over this wall.
func _leads_here(z: Zombie, o: Over) -> bool:
	for i in range(0, mini(z.way.size() - 4, 20), 5):
		if z.way[i + 3] <= -2.0:
			return true
	return z.way.is_empty() or z.crawls() or brain._hunt.folk


static func _hit_of(z: Zombie, length: float) -> float:
	if z.body and z.body.has("WallTear"):
		return TEAR_HIT / TEAR_S * length
	return minf(length * 0.8, float(z.body.info(_blow(z)).get("hit", 0.5)) if z.body else 0.5)


## The blow of who has no WallTear: on its belly, or a boss.
static func _blow(z: Zombie) -> String:
	return "CrawlAttack" if z.crawls() else "AttackBoth" if z.body.has("AttackBoth") else "AttackR"


## A hit while it is at a wall. True = nothing else happens: it goes on, or it fell off the wall.
func hurt(z: Zombie, cut: int, loss: float) -> bool:
	var o := z.over
	if o == null or o.t < 0.0 or o.does == Do.TEAR:
		return false
	var k := o.t / o.length
	var legs := cut & ZombieKinds.LEGS != 0
	if not legs and (k > HOLDS or loss < 1.0 or randf() > FALLS):
		return true
	var back := k <= HOLDS
	var clip: Dictionary = data.clips[CLIPS[o.does]]
	var to := o.spot - o.way * float(clip.at) if back else o.land
	z.over = null
	z.hop = {"a": z.position, "b": to, "t": 0.0, "dur": 0.4, "up": 0.12, "hit": true, "falls": true}
	brain.set_mode(z, Mode.AIR)
	return true


# ---------------------------------------------------------------- the clips

## The clip of zombie `z` at a wall in this frame, on all pages. False = it is at none.
func pose(z: Zombie, delta: float, mine: bool) -> bool:
	var body := z.body
	var o := z.over
	if mine:
		if o == null or o.t < 0.0:
			return false
		z.wall_t = o.t
	else:
		if z.mode == Mode.AIR or z.mode == Mode.BASH:
			if z.wall_t < 0.0:
				_look(z)
				z.wall_t = 0.0
			else:
				z.wall_t += delta
		o = z.seen
		if o == null:
			return false
	if o.does == Do.TEAR:
		_pose_blow(z, o)
		return true
	var clip := CLIPS[o.does]
	if not body.has(clip):
		return false
	body.pose(clip, minf(1.0, z.wall_t / o.length) * float(data.clips[clip].s), 0.1)
	return true


## What a zombie of another page does: a wall is before it, or below it when this page saw it late.
func _look(z: Zombie) -> void:
	z.seen = null
	var works := _works()
	if works == null:
		return
	var ahead := Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	var found := between(z.draw - ahead * 0.5, z.draw + ahead * 1.5)
	if found.is_empty():
		return
	var top := top_of(works, found[0])
	var o := Over.new()
	o.id = found[0].id
	o.spot = found[1]
	o.way = found[2]
	o.does = Do.TEAR if z.mode == Mode.BASH else _choice(z, 1.0)
	o.length = maxf(z.kind.cd, 0.8) if o.does == Do.TEAR else float(data.clips[CLIPS[o.does]].s) * (SHORT if top < HALF else 1.0)
	z.seen = o


func _pose_blow(z: Zombie, o: Over) -> void:
	var body := z.body
	var k := fposmod(z.wall_t, o.length)
	if body.has("WallTear") and not z.crawls():
		body.pose("WallTear", k / o.length * TEAR_S, 0.15)
	else:
		var clip := _blow(z)
		var long: float = body.info(clip).get("dur", 1.0)
		if k < long:
			body.pose(clip, k, 0.12)
		else:
			body.stop(0.15)
			body.loop("CrawlIdle" if z.crawls() else "Idle1")
	var turn := int(z.wall_t / o.length) + int(k >= _hit_of(z, o.length))
	if turn != z.blow:
		z.blow = turn
		if turn > 0:
			_effects.sand(o.spot + Vector3(0, 0.8, 0) - o.way * 0.16, -o.way, z.boss() or z.k == ZombieKinds.FAT)
