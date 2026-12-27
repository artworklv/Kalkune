extends RefCounted
## The world of the bot: the site, the territory with the tiles of its job only, the trunks of the trees, and the real player.
## No server, no window; `_land` and its doors are those of the game.

const Way := preload("res://tests/walk/way.gd")
const Legs := preload("res://tests/walk/legs.gd")
const Trees := preload("res://plants/trees.gd")
const TRUNKS := 90.0         ## m round the player
const PATIENCE := 120000     ## ms for a tile

## The packs of this run: the entry point (tools/walk.mjs) wrote all of them before.
class Packs extends TownFiles:
	var dir: String

	func ask(name: String) -> void:
		_asked[name] = []
		var path := dir.path_join(name)
		var there := FileAccess.file_exists(path)
		# nobody sees the far layer here; an interior that is not in the job stays shut
		_come.call_deferred(name, Pack.open(FileAccess.get_file_as_bytes(path)) if there else null, "" if there or name == "far" else "not in this run")

class Land extends Territory:
	func _init(dir: String) -> void:
		_files = Packs.new()
		_files.dir = dir

	func _start_city() -> void:
		pass

	func only(keys: Array) -> void:
		for key: String in _built.keys():
			if key not in keys:
				_built.erase(key)

var tree: SceneTree
var world := World.new()
var land: Land
var houses: TownHouses
var player := Player.new()
var legs: Legs

var _trees := Trees.new()
var _with_trees: Dictionary[TownTile, bool] = {}


func open(of: SceneTree, dir: String, tiles: Array) -> void:
	tree = of
	tree.root.add_child(world)
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	tree.root.add_child(player)
	camera.make_current()
	player.world = world
	player.active = true
	world.player = player
	world.meta = await Files.json("models/k16_meta.json")
	world.site = Site.new()
	world.add_child(world.site)
	await world.site.build(Pack.open(await Files.fetch("models", Files.SITE)))
	player.site = world.site
	_trees.kinds = Pack.open(await Files.fetch("models", Files.PLANTS)).doc.kinds
	_trees.set_process(false)
	world.add_child(_trees)
	player.collision_mask |= Trees.LAYER_TRUNKS
	land = Land.new(dir)
	land.name = "territory"
	world.modules[&"territory"] = land
	world.add_child(land)
	await land.setup(world)
	land.only(tiles)
	houses = land.houses
	legs = Legs.new(tree, player)
	legs.deepest = func(x: float, z: float) -> float:
		var y := land.ground(x, z)
		return -INF if is_nan(y) else y - 2.5


func close() -> void:
	world.free()
	player.free()
	_with_trees.clear()


## Loads what is round (x, z). False when a tile did not come.
func settle(x: float, z: float) -> bool:
	player.set_physics_process(false)
	player.position = Vector3(x, 0.0 if is_nan(land.ground(x, z)) else land.ground(x, z), z)
	await legs.frames(20)      # the plan of the territory
	var end := Time.get_ticks_msec() + PATIENCE
	while not land.settled() and Time.get_ticks_msec() < end:
		await tree.process_frame
	trunks()
	await legs.frames(2)
	player.set_physics_process(true)
	return land.settled() and (land.in_site(x, z) or land.tiles.has(land.key_at(x, z)))


## The bodies of the trunks round the player: the game has them only a few metres round him, the search looks farther.
func trunks() -> void:
	for tile: TownTile in _with_trees.keys():
		if not is_instance_valid(tile):
			_with_trees.erase(tile)
	for tile: TownTile in land.tiles.values():
		if not _with_trees.has(tile):
			_with_trees[tile] = true
			for o in range(0, tile.trees.size(), 10):
				_trees._record(Array(tile.trees.slice(o, o + 10)))
	var wanted := {}
	for t in _trees.near(player.position.x, player.position.z, TRUNKS):
		wanted[t] = Trees.LAYER_TRUNKS
	_trees.set_bodies(wanted)


## Puts the player there on his feet: on what lies under (x, z), from the height `y` (NAN = the ground). Beside it when a thing
## stands there. False = no place.
func stand(x: float, z: float, y := NAN, turn := 0.0) -> bool:
	var way := finder()
	var floor_y := y
	for side: Vector2 in [Vector2.ZERO, Vector2(0.4, 0), Vector2(-0.4, 0), Vector2(0, 0.4), Vector2(0, -0.4), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		if is_nan(y):
			floor_y = land.ground(x + side.x, z + side.y)
		for up: float in ([0.1, 0.3] if not is_nan(y) else [0.3, 0.6, 1.0, 1.6]):
			var at := way.rest(x + side.x, z + side.y, floor_y + up, 2.0)
			if not is_nan(at):
				await legs.place(Vector3(x + side.x, at + 0.02, z + side.y), turn)
				return true
	return false


## The search over what is there now. `gates` = he opens the closed ones on his way; `no_leaves` = the open ones do not stop him too.
func finder(cell := 0.3, gates := false, no_leaves := false) -> Way:
	var way := Way.new(world.get_world_3d().direct_space_state, player.collision_mask, cell)
	if gates:
		for leaf in leaves(player.position, INF):
			if no_leaves or not land.things.is_open(leaf):
				way.exclude.append(leaf.body.get_rid())
	return way


## The leaves of the gates and wickets that stand within `r` m.
func leaves(at: Vector3, r: float) -> Array[TownThings.Leaf]:
	var out: Array[TownThings.Leaf] = []
	for l: TownThings.Layer in land.things.layers.values():
		for list: Array in l.doors.values():
			for leaf: TownThings.Leaf in list:
				if leaf.body and leaf.body.collision_layer and leaf.hinge.distance_to(at) < r:
					out.append(leaf)
	return out


## The key: looks at the point and does what main.gd does with the thing in front of the eye. Twice, as a person tries again.
func use(at: Vector3, good: Callable) -> bool:
	for i in 2:
		await legs.frames(20)
		await legs.look(at)
		var eye := player.camera.global_position
		land.use(eye, eye - player.camera.global_basis.z * Player.REACH)
		await legs.frames(4)
		if good.call():
			return true
	return false


## What the key would use from these feet when he looks at the point: the body or null.
func meets(feet: Vector3, at: Vector3) -> Object:
	var eye := feet + Vector3.UP * (Player.STAND_H - Player.EYE_DROP)
	var hit := world.ray(eye, eye + (at - eye).normalized() * Player.REACH, Site.LAYER_WORLD | Site.LAYER_DOORS | TownTile.LAYER_THINGS)
	return hit.collider if hit else null


func hint(at: Vector3) -> String:
	await legs.look(at)
	var eye := player.camera.global_position
	var found := land.usable(eye, eye - player.camera.global_basis.z * Player.REACH)
	return String(found.get("kind", "нет")) + (" (грузится)" if found.get("wait", false) else "")
