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

var watch: FolkWatch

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


func take(ev: Dictionary) -> void:
	watch.take(ev)


func step(_delta: float) -> void:
	watch.step()


func stats() -> Dictionary:
	var out := {}
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec:
			out.get_or_add(n.sec, []).append([n.id, n.name, n.role, n.pose, n.post, n.state])
	return out
