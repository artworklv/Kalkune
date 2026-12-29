class_name GunIcons
extends Node
## Silhouettes of the guns with their modules for the wheel and the inventory (icons.js), drawn once for each build by a
## small viewport of its own: the side of the gun, the muzzle on the right; the charge in a view from above.

const SIZE := Vector2i(300, 124)
const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
varying vec3 at;
void vertex() { at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 n = normalize(cross(dFdx(at), dFdy(at)));
	n *= sign(n.z);
	ALBEDO = vec3(0.42 + 0.58 * max(0.0, dot(n, normalize(vec3(-0.45, 0.75, 0.5)))));
}"

var _models: GunModels
var _ready_made: Dictionary[String, ImageTexture] = {}
var _waiting: Array[Dictionary] = []
var _stage: SubViewport
var _camera := Camera3D.new()
var _material := ShaderMaterial.new()
var _busy := false


func _init(models: GunModels) -> void:
	_models = models
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_material.shader = Shader.new()
	_material.shader.code = CODE
	_stage = SubViewport.new()
	_stage.size = SIZE
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.01
	_camera.far = 10.0
	_camera.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF      # a SubViewport turns it on again
	_stage.add_child(_camera)
	add_child(_stage)


## The picture of gun `w`; it is empty until the viewport drew it (some frames later).
func of(w: int, mods: Array) -> Texture2D:
	# the skin, the rounds and what the side does not show make no new picture
	var key := "%d|%s" % [w, mods.slice(0, Arsenal.MAG + 1)]
	if not _ready_made.has(key):
		var blank := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		_ready_made[key] = ImageTexture.create_from_image(blank)
		_waiting.append({"w": w, "mods": mods.duplicate(), "to": _ready_made[key]})
		if not _busy:
			_work.call_deferred()
	return _ready_made[key]


func _work() -> void:
	if _busy or DisplayServer.get_name() == "headless":
		return
	_busy = true
	while _waiting:
		var job: Dictionary = _waiting.pop_front()
		var node: Node3D = _models.held("charge") if job.w == Arsenal.C4 else _models.fitted(job.w, job.mods).node
		_stage.add_child(node)
		if Arsenal.is_blade(job.w):      # it lies: the point on the right
			node.basis = Basis(Vector3.RIGHT, KatanaView.LEAN - PI / 2.0)
		_frame(node, job.w == Arsenal.C4)
		await get_tree().process_frame              # the camera is at its new place in the next frame
		_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
		while Shaders.waiting() > 0:                 # its first picture is empty until the program is ready
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await Shaders.quiet(get_tree())
		var image := _stage.get_texture().get_image()
		if image and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			job.to.update(image)
		node.queue_free()
		await get_tree().process_frame
	_busy = false


func _frame(node: Node3D, from_above: bool) -> void:
	# the camera at +x sees the muzzle (−z) on its right
	var look := Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
	if from_above:
		look = Basis.from_euler(Vector3(0.55, -0.6, 0), EULER_ORDER_XYZ).inverse()
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		if not m.is_visible_in_tree() or m.has_meta("window"):
			m.visible = false
			continue
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, _material)
		var part := Transform3D(look.inverse(), Vector3.ZERO) * m.global_transform * m.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	var room := Vector2(SIZE) - Vector2(16, 16)
	_camera.size = maxf(box.size.y / room.y, box.size.x / room.x) * SIZE.y
	_camera.transform = Transform3D(look, look * (box.get_center() + Vector3(0, 0, box.size.z / 2.0 + 0.5)))
