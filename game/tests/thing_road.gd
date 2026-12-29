extends Node3D
## The module `territory` with one tile that has only things of the streets: what stands on the flat ground of a test.

var things := TownThings.new()
var tile: TownTile
var velocity := Vector3.ZERO


func setup(world: World) -> void:
	add_child(things)
	things.setup(world)


func ready_at(_x: float, _z: float, _reach := 0.0) -> bool:
	return true


func water_depth(_at: Vector3) -> float:
	return 0.0


func ground(_x: float, _z: float) -> float:
	return 0.0


## `rows`: part -> [[x, y, z, yaw], …], as in the files of the tiles.
func lay(rows: Dictionary) -> void:
	clear()
	var file := ProjectSettings.globalize_path("res://../build/thing_tile_%d" % OS.get_process_id())
	FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(rows))
	var log: Array = []
	if OS.execute("bun", [ProjectSettings.globalize_path("res://../tools/thing_tile.mjs"), file], log, true) != 0:
		push_error("thing_tile.mjs: %s" % log)
		return
	var pack := Pack.open(FileAccess.get_file_as_bytes(file))
	DirAccess.remove_absolute(file)
	tile = TownTile.new()
	add_child(tile)
	tile.open(pack, "test", Rect2(-128, -128, 256, 256))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	mesh.set_meta("triangles", 12)
	var materials: Dictionary[StringName, ShaderMaterial] = {&"town": ShaderMaterial.new()}
	await tile.draw(materials, func(_part: String) -> Array: return [[&"town", mesh]], func(_what: String) -> void: pass)
	things.add(tile, pack)
	things.restore_state(tile)


func clear() -> void:
	if tile:
		things.remove("test")
		things.fell.clear()
		things.loose.set_server([])
		tile.free()
		tile = null


## A fence across the road at `z`, from x = -`half` to `half`: the panels `panel` of 2.5 m with their posts `post`.
static func fence(panel: String, post: String, z: float, half := 7.5) -> Dictionary:
	var out := {panel: [], post: []}
	var x := -half
	while x < half - 0.1:
		out[panel].append([x, 0.0, z, 0.0])
		out[post].append([x, 0.0, z, 0.0])
		x += 2.5
	out[post].append([half, 0.0, z, 0.0])
	return out
