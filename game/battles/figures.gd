class_name BattleFigures
extends MultiMeshInstance3D
## The zombies of a battle far away: one flat card for each, all in one draw call.

const MOST := 64

var material := ShaderMaterial.new()
var _drawn := 0


func _init() -> void:
	material.shader = preload("res://battles/figures.gdshader")
	material.set_shader_parameter("walks", preload("res://battles/figures.webp"))
	material.render_priority = 3               # dark before the glow
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	material_override = material
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func begin() -> void:
	_drawn = 0


## `k` selects the looks; `right` = it goes to the right of the view.
func draw(at: Vector3, k: int, t: float, alpha: float, right: bool, fell := 0.0) -> void:
	if _drawn >= MOST or alpha <= 0.0:
		return
	# each one has its own height, step, lean and tone; only the feet are the matter of the server
	var a := fmod(k * 0.618034 + 0.13, 1.0)
	var b := fmod(k * 0.754878 + 0.41, 1.0)
	var c := fmod(k * 0.569840 + 0.77, 1.0)
	var lean := 0.16 * (b - 0.35) + 0.03 * sin(t * (1.1 + a) + 6.0 * c)
	multimesh.set_instance_transform(_drawn, Transform3D(Basis(Vector3((1.0 if right else -1.0) * (0.92 + 0.2 * c), 0, 0), Vector3(0, 0.84 + 0.24 * a, 0), Vector3(0, 0, 0.6 + 0.9 * b)), at))
	multimesh.set_instance_custom_data(_drawn, Color(int(fmod(t * (5.2 + 3.2 * c) + 8.0 * b, 8.0)), int(3.0 * fmod(k * 0.381966 + 0.2, 1.0)), alpha, lerpf(lean, 1.0, fell)))
	_drawn += 1


func finish() -> void:
	multimesh.visible_instance_count = _drawn
	visible = _drawn > 0
