class_name Occluders
extends Node
## What walls hide is not drawn, in a run without a page: the occlusion culling of the engine, which a web build does not have
## (there core/occlusion.gd asks the page). The bodies of the houses that are drawn and let no light through (`hides` of web/src/site.js)
## are the occluders, with the holes that their collision has. The engine throws rays at them on the processor and leaves a thing out of
## the picture of a camera when its box is behind them. A lamp and the sun still see the thing, so its shadow stays.
## Nothing is hidden while a hole shows that the bodies do not have yet, and `HOLD` s after their last change.
##
## One occluder for each house, and never more than `MOST`: with more than 128 new ones for each thread the engine changes them on its
## threads, and a large one (over 1024 corners) asks for the threads again there and waits for ever (Godot 4.7.2; found with 5318).

const HOLD := 0.3                ## s: the engine builds its tree of the walls beside the game
const MOST := 120                ## occluders

class Wall:
	var occluder: RID
	var instance: RID
	var bodies: Array[int] = []            ## numbers of `Site.solids`
	var shapes: Array[Shape3D] = []        ## the shape of each body whose faces the occluder has now, null = none
	var triangles := 0

var enabled := true
var walls: Dictionary[int, Wall] = {}             ## by the house
var _world: World
var _of: Dictionary[int, int] = {}                ## the wall of a body
var _stale: Dictionary[int, bool] = {}
var _cuts := 0                   ## answers of the cutter whose holes show before their bodies are there
var _hold := 0.0
var _numbers := PackedInt32Array()


static func open(world: World) -> Occluders:
	var node := Occluders.new()
	node.name = "Occluders"
	node._world = world
	world.add_child(node)
	return node


func _ready() -> void:
	var solids := _world.site.solids
	for i in solids.size():
		var body := solids[i].get_parent()
		# not the ground and the yard: a crater and a burrow open them, and their bodies do not follow (destruction.gd, `_apply_soil`)
		if not body.get_meta(&"hides", false) or int(body.get_meta(&"house")) < 0 or body.has_meta(&"ground"):
			continue
		var key := int(body.get_meta(&"house")) % MOST
		if not walls.has(key):
			walls[key] = Wall.new()
		walls[key].bodies.append(i)
		_of[i] = key
		_stale[key] = true
	_build()
	var destruction := _world.module(&"destruction")
	if destruction:
		destruction.solid_cut.connect(update)
		destruction.cutting.connect(func(on: bool) -> void: _cuts += 1 if on else -1)


func _exit_tree() -> void:
	for wall: Wall in walls.values():
		RenderingServer.free_rid(wall.instance)
		RenderingServer.free_rid(wall.occluder)
	walls.clear()
	_show(false)


## The body `index` has other faces now.
func update(index: int) -> void:
	if _of.has(index):
		_stale[_of[index]] = true


## The walls hide things now.
func hides() -> bool:
	return enabled and _cuts == 0 and _hold <= 0.0 and _stale.is_empty()


func _process(delta: float) -> void:
	_hold = maxf(0.0, _hold - delta)
	if _cuts == 0 and not _stale.is_empty():      # once for all bodies of an answer
		_build()
	_show(hides())


## The faces of each house whose bodies changed.
func _build() -> void:
	for key in _stale:
		var wall := walls[key]
		var faces := PackedVector3Array()
		wall.shapes.clear()
		for i in wall.bodies:
			var node := _world.site.solids[i]
			wall.shapes.append(null if node.disabled else node.shape)
			if not node.disabled:
				faces.append_array(node.global_transform * (node.shape as ConcavePolygonShape3D).get_faces())
		if not wall.occluder.is_valid():
			wall.occluder = RenderingServer.occluder_create()
			wall.instance = RenderingServer.instance_create2(wall.occluder, _world.get_world_3d().scenario)
		if _numbers.size() < faces.size():
			var from := _numbers.size()
			_numbers.resize(faces.size())
			for n in range(from, faces.size()):
				_numbers[n] = n
		wall.triangles = faces.size() / 3
		RenderingServer.occluder_set_mesh(wall.occluder, faces, _numbers.slice(0, faces.size()))
	_stale.clear()
	_hold = HOLD


func _show(on: bool) -> void:
	var environment := _world.module(&"environment")
	var view: Viewport = environment.view if environment else get_viewport()      # the picture of the world
	if view.use_occlusion_culling != on:
		view.use_occlusion_culling = on
