class_name TurretModels
extends RefCounted
## The models of the turrets (`turrets.glb`, made by blender/build_turrets.py of kalkune-16). They have the shader and the vertex form of the guns,
## so a turret needs no render pipeline of its own. The file is not in `EARLY`: no player waits for it at the start.

const FILE := "models/turrets.glb"
const GUNS: Array[String] = ["broom", "mg", "mk"]
const OF_GAME: Dictionary[String, String] = {"mg": "w_pkp", "mk": "w_svd"}      ## these guns have the texture of the gun of the game

var _guns: GunModels
var _paint: Dictionary[String, Material] = {}


## null after a fault of the download.
static func open(world: World) -> TurretModels:
	var weapons := world.module(&"weapons")
	var out := TurretModels.new()
	out._guns = weapons.models if weapons else GunModels.new()
	if not out._guns.has("tur_base") and not out._guns.add_file("turrets", await Files.fetch(FILE, Files.FLAT)):
		return null
	for title: String in OF_GAME:
		var gun: Node3D = out._guns.model(OF_GAME[title])
		if gun:
			var body := GunModels.part(gun, "body") as MeshInstance3D
			out._paint[title] = body.get_surface_override_material(0)
			gun.free()
	return out


## The part `title` at its pivot, with its empties.
func part(title: String) -> MeshInstance3D:
	var out := _guns.model(title) as MeshInstance3D
	out.position = pivot(out)
	for gun in OF_GAME:
		if title.begins_with("tur_gun_" + gun) and _paint.has(gun):
			out.set_surface_override_material(0, _paint[gun])
	return out


static func pivot(node: Node) -> Vector3:
	var at: Array = node.get_meta("at", [0, 0, 0])
	return Vector3(at[0], at[1], at[2])


## The dome of the lamp with a material of its own.
func lamp() -> MeshInstance3D:
	var out := part("tur_lamp")
	out.set_surface_override_material(0, _plain(out, 0.35))
	return out


## The material of `from` without its pictures.
static func _plain(from: MeshInstance3D, rough: float) -> ShaderMaterial:
	var out: ShaderMaterial = from.get_surface_override_material(0).duplicate()
	for map: String in ["albedo_map", "orm_map", "normal_map"]:
		out.set_shader_parameter(map, null)
	out.set_shader_parameter("metal", 0.0)
	out.set_shader_parameter("rough", rough)
	return out


## The strip with the name of the owner on the box: the shader of the guns with a picture of the text.
func strip() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var from := part("tur_lamp")
	out.mesh = _sheet()
	out.set_surface_override_material(0, _plain(from, 0.8))
	from.free()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## A sheet of 164 × 36 mm that looks to −x, in the vertex form of the guns.
static func _sheet() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var h := Vector2(0.082, 0.018)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, h.y, -h.x), Vector3(0, h.y, h.x), Vector3(0, -h.y, h.x), Vector3(0, -h.y, -h.x)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.LEFT, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


## The triangles of the far turret `k` with its head at `turn`, for the plan of a new one.
func corners(k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for title: String in ["far_base", "far_" + GUNS[k]]:
		var node := _guns.model(title) as MeshInstance3D
		var a := node.mesh.surface_get_arrays(0)
		var up := Vector3.ZERO if title == "far_base" else HEAD
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(a[Mesh.ARRAY_VERTEX][i] + up)
		node.free()
	return out

const HEAD := Vector3(0, 0.89, 0)      ## the turntable over the ground
const AXIS := Vector3(0, 0.365, 0)     ## the pitch over the turntable
const BORE := 0.045
