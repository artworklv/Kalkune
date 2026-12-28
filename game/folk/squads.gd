class_name Squads
extends Node
## The squads of the strongpoints (#95): up to four people with names in each free sector. Their bodies are survivors (folk.gd) with a
## sector; here is what belongs to a whole squad. The server decides all of it.

class Point:
	extends RefCounted
	var crate: Vector3
	var yaw := 0.0                 ## of the front
	var side := 1.0                ## the side of the crate that new people do not use

	## A place in the frame of the strongpoint: x to the right, z to the back, from the crate.
	func at(x: float, z: float) -> Vector3:
		return crate + Basis(Vector3.UP, yaw) * Vector3(x * side, 0, z)

static var data: Dictionary = (load("res://folk/strongpoints.json") as JSON).data      ## tools/squad_data.mjs
static var points: Dictionary[String, Point] = {}

const SHOWS := 120.0               ## m to a strongpoint: from here on it has its cart
const NEWS := 250.0                ## m
const STUCK := 1.0                 ## s that a body cannot go on, then the server hears it
const AGAIN := 3.0                 ## s before the next word about him; until then he goes on
const AHEAD := 0.7                 ## m
const WAYS := Site.LAYER_WORLD | Site.LAYER_DOORS | Chassis.LAYER

## What a worker did in the last frame.
class Work:
	extends RefCounted
	var pose := Survivor.Pose.STANDS
	var t := 0.0
	var stuck := 0.0
	var look_in := 0.0
	var blocked := false

var watch: FolkWatch
var stores: Dictionary[String, SquadStore] = {}

var _work: Dictionary[int, Work] = {}

var _world: World
var _folk: Node3D
var _net: Node


static func _static_init() -> void:
	for id: String in data.sectors:
		var d: Dictionary = data.sectors[id]
		var p := Point.new()
		p.crate = Vector3(d.crate[0], d.crate[1], d.crate[2])
		p.yaw = d.yaw
		p.side = d.side
		points[id] = p


func setup(world: World, folk: Node3D) -> void:
	_world = world
	_folk = folk
	_net = world.module(&"net")
	watch = FolkWatch.new(world, self, _say)


## The people of a sector who have a place on this page, the dead not among them.
func of(sec: String) -> Array[Survivor]:
	var out: Array[Survivor] = []
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec == sec and n.state != "dead":
			out.append(n)
	return out


func _say(ev: Dictionary) -> void:
	if _net:
		_net.send(ev)


func clear() -> void:
	watch.clear()
	_work.clear()
	for sec: String in stores.keys():
		_close(sec)


func take(ev: Dictionary) -> void:
	watch.take(ev)


func step(delta: float) -> void:
	watch.step()
	_step_stores()
	for sec in stores:
		var store := stores[sec]
		store.hands.clear()
		for n in of(sec):
			_step_worker(n, store, delta)
		store.step()


func _hud() -> Node:
	return _world.module(&"hud")


## The name of a sector in the language of the player.
func name_of(sec: String) -> String:
	var sectors := _world.module(&"sectors")
	var row: Sectors.Sector = sectors.row(sec) if sectors else null
	return row.name if row else sec


## The line of news about a dead person, for those who fight there.
func fell(n: Survivor) -> void:
	if _hud() and n.position.distance_to(_world.player.position) < NEWS:
		_hud().feed([&"skull", n.name, name_of(n.sec)])


# ---------------------------------------------------------------- the work at the wall

## A strongpoint near the player with a squad has its cart. The sacks of the walls load with the first wall.
func _step_stores() -> void:
	var eye := _world.player.position
	var works := _world.module(&"works")
	for sec in points:
		var far := points[sec].crate.distance_to(eye)
		if stores.has(sec):
			if far > SHOWS + 20.0 or of(sec).is_empty():
				_close(sec)
		elif far < SHOWS and works and works.sacks() and not of(sec).is_empty():
			var store := SquadStore.new(points[sec])
			add_child(store)
			store.build(_world, works.sacks())
			stores[sec] = store


func _close(sec: String) -> void:
	stores[sec].queue_free()
	stores.erase(sec)


func _sound(title: String, at: Vector3, level := 0.6) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level, 0.0, null, 0.85)


func _step_worker(n: Survivor, store: SquadStore, delta: float) -> void:
	var w: Work = _work.get_or_add(n.id, Work.new())
	n.held -= delta
	var was := w.pose
	var before := w.t
	w.t += delta
	if n.pose != was:
		w.pose = n.pose
		w.t = 0.0
		if was == Survivor.Pose.CARRIES and n.pose != Survivor.Pose.BUILDS:
			store.drop(_world, n.position + Basis(Vector3.UP, n.goal_yaw) * Vector3(0.1, 0, -0.45), n.goal_yaw)
			_sound("land", n.position)
		elif n.pose == Survivor.Pose.BUILDS:
			n.high = _height_for(n)
	elif n.pose == Survivor.Pose.CARRIES and before < Survivor.GRIPS and w.t >= Survivor.GRIPS:
		_sound("cloth", n.position, 0.7)
	elif n.pose == Survivor.Pose.BUILDS:
		if before < CoverClips.PUT_DOWN and w.t >= CoverClips.PUT_DOWN:
			_sound("land", n.position)
		for pat: float in [1.3, 1.7]:
			if before < pat and w.t >= pat:
				_sound("step_grass", n.position, 0.5)
	if n.has_sack():
		store.hands.append(n.actor.skeleton.global_transform * n.actor.between_palms())
	_look_ahead(n, w, delta)


## The sack goes on top of what stands there now.
func _height_for(n: Survivor) -> int:
	var works := _world.module(&"works")
	var ahead := n.position + Basis(Vector3.UP, n.goal_yaw) * Vector3(0, 0, -0.55)
	var best := 0
	if works:
		for p: Object in works.near(ahead, 0.6):
			var top: float = float(works.kind_of(p).height) * clampf(p.health / maxf(1.0, p.sacks * float(works.walls.sack.health)), 0.0, 1.0) if p.health > 0.0 else 0.0
			for i in CoverClips.PUTS.size():
				if absf(top - CoverClips.PUTS[i]) < absf(top - CoverClips.PUTS[best]):
					best = i
			break
	return best


## The server knows no houses and no wrecks. His body stops before what this page sees, and after some time the server gives him another way.
func _look_ahead(n: Survivor, w: Work, delta: float) -> void:
	var way := n.way()
	if n.actor == null or n.state == "down" or way.length() < 0.15 or n.held < 0.0 and w.stuck < 0.0:
		w.stuck = minf(0.0, w.stuck + delta)
		n.held = minf(n.held, 0.0)
		return
	w.look_in -= delta
	if w.look_in <= 0.0:
		w.look_in = 0.15
		var from := n.position + Vector3(0, 0.9, 0)
		var hit := _world.ray(from, from + way.normalized() * AHEAD, WAYS)
		w.blocked = not hit.is_empty() and not _own_piece(hit.collider)
	if not w.blocked:
		w.stuck = 0.0
		n.held = 0.0
		return
	n.held = 0.3
	w.stuck += delta
	if w.stuck >= STUCK:
		_say({"t": "fstuck", "f": n.id})
		w.stuck = -AGAIN
		w.blocked = false
		n.held = 0.0


## A wall of the squads: the server leads round it.
func _own_piece(body: Object) -> bool:
	var works := _world.module(&"works")
	var p: Object = works.pieces.get(body.get_meta("work", 0)) if works else null
	return p != null and p.own == 2


func stats() -> Dictionary:
	var out := {}
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec:
			out.get_or_add(n.sec, []).append([n.id, n.name, n.role, n.pose, n.post, n.state])
	return out
