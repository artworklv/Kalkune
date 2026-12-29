class_name TurretSmoke
extends MultiMeshInstance3D
## The smoke of hurt and broken turrets. It stays for hours, so it must cost no render pipeline: the puffs have the shader and the vertex form of the
## bullet marks (`FxMarks`), which each frame draws. The atlas (tools/turret_smoke.py) has the life of a puff in 16 tiles, because a mark has no alpha
## of its own.

const MOST := 72
const TILES := 16
const RISE := 0.62                ## m/s
const WIND := Vector2(0.16, 0.07)

class Puff:
	extends RefCounted
	var at: Vector3
	var v: Vector3
	var age := 0.0
	var life := 2.0
	var from := 0.1
	var to := 0.8
	var turn := 0.0
	var spin := 0.0

var puffs: Array[Puff] = []


func _init() -> void:
	name = "Smoke"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://fx/mark.gdshader")
	material.set_shader_parameter("albedo_map", preload("res://turrets/smoke.webp"))
	material.set_shader_parameter("tiled", true)
	material.set_shader_parameter("rough", 1.0)
	material.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	visible = false


## `heavy` = 0..1: a wreck, or a turret that still works.
func puff(at: Vector3, heavy: float) -> void:
	if puffs.size() >= MOST:
		puffs.pop_front()
	var p := Puff.new()
	p.at = at + Vector3(randf_range(-0.07, 0.07), 0, randf_range(-0.07, 0.07))
	p.v = Vector3(WIND.x + randf_range(-0.07, 0.07), RISE * randf_range(0.85, 1.15), WIND.y + randf_range(-0.07, 0.07))
	p.life = randf_range(1.7, 2.6) * lerpf(0.8, 1.2, heavy)
	p.from = lerpf(0.12, 0.22, heavy)
	p.to = lerpf(0.55, 1.05, heavy) * randf_range(0.85, 1.15)
	p.turn = randf() * TAU
	p.spin = randf_range(-0.5, 0.5)
	puffs.append(p)
	visible = true


func clear() -> void:
	puffs.clear()
	visible = false


func step(delta: float, view: Transform3D) -> void:
	if puffs.is_empty():
		if visible:
			visible = false
		return
	for i in range(puffs.size() - 1, -1, -1):
		var p := puffs[i]
		p.age += delta
		if p.age >= p.life:
			puffs.remove_at(i)
			continue
		p.at += p.v * delta
		p.turn += p.spin * delta
	for i in puffs.size():
		var p := puffs[i]
		var part := p.age / p.life
		var side := lerpf(p.from, p.to, sqrt(part))
		var x := view.basis.x * cos(p.turn) + view.basis.y * sin(p.turn)
		var y := view.basis.y * cos(p.turn) - view.basis.x * sin(p.turn)
		# the square is flat, so its third axis is free: it is the normal, and the light comes from above
		multimesh.set_instance_transform(i, Transform3D(x * side, y * side, (view.basis.z * 0.5 + Vector3.UP).normalized(), p.at))
		multimesh.set_instance_custom_data(i, Color(mini(TILES - 1, int(part * TILES)), 0, 0, 0))
	multimesh.visible_instance_count = puffs.size()
