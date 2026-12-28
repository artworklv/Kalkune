class_name Sacks
extends RefCounted
## The models of the sandbag walls (`sacks.glb`, made by blender/build_sacks.py of kalkune-16): the single sacks in 2 levels and
## each piece as one mesh for the distance, with their 2 materials. `await Sacks.open()` loads the file, which is not in `EARLY`: no
## player waits for it at the start.

const FILE := "models/sacks.glb"
const SHAPES: Array[StringName] = [&"sack_a", &"sack_b", &"sack_c", &"sack_torn"]      ## flat, a tied ear at +x, the end at +x hangs down, half empty
const KINDS: Array[StringName] = [&"straight", &"corner", &"low", &"embrasure"]        ## as `k` of the server (data/prices.json)
const STAGES := 5                 ## whole, torn, half, stump, heap
const NEAR := 12.0                ## m: level 0 below it
const MIDDLE := 40.0              ## m: level 1 and the shadows below it, then the mesh of the whole piece

var near_material: ShaderMaterial
var far_material: ShaderMaterial
var _meshes: Dictionary[StringName, ArrayMesh] = {}


## null after a fault of the download.
static func open(tree: SceneTree) -> Sacks:
	var glb := Glb.open(await Files.fetch(FILE, Files.FLAT))
	if glb == null:
		return null
	await glb.unpack(tree)
	var out := Sacks.new()
	for i in glb.doc.materials.size():
		var made := _dress(glb.material(i))
		if made.resource_name == "sack_far":
			out.far_material = made
			made.set_shader_parameter("droop", 0.0)
			made.set_shader_parameter("dirt_top", 0.24)
		else:
			out.near_material = made
	for node: Dictionary in glb.nodes:
		if node.has("mesh"):
			var mesh := glb.mesh(int(node.mesh))
			mesh.surface_set_material(0, out.far_material if node.name.begins_with("far_") else out.near_material)
			out._meshes[StringName(node.name)] = mesh
	return out


## A sack of SHAPES in level 0 or 1. The bottom middle is its origin, the long side is x.
func sack(shape: int, level: int) -> ArrayMesh:
	return _meshes[StringName("%s_%d" % [SHAPES[shape], level])]


## A whole piece from far: its origin is the middle of its bottom line, its front is -z.
func piece(kind: int, stage: int) -> ArrayMesh:
	return _meshes[StringName("far_%s_%d" % [KINDS[kind], stage])]


static func _dress(from: StandardMaterial3D) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.resource_name = from.resource_name
	out.shader = preload("res://works/sack.gdshader")
	out.set_shader_parameter("albedo_map", from.albedo_texture)
	out.set_shader_parameter("normal_map", from.normal_texture)
	out.set_shader_parameter("packed_map", from.roughness_texture)
	EnvironmentWeather.dress(out, "burlap")
	return out
