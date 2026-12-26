extends Node3D
## The reeds round the lake (reeds.js of the old game): the plants come with the tiles of the territory. Their pictures are
## painted once, when the first plants come. One MultiMesh for all tiles, its list is made again when the camera moved 6 m.

const FAR := 230.0
const STEP := 6.0
const RINGS: Array[float] = [0.0, 25.0, 70.0, FAR + STEP]
const TEXELS := Vector2i(512, 1024)       ## of one picture

var total := 0
var enabled := true

var _doc: Dictionary
var _pack: Pack
var _multi := MultiMesh.new()
var _node := MultiMeshInstance3D.new()
var _material := ShaderMaterial.new()
var _tiles: Dictionary[String, Array] = {}
var _at := Vector3.INF
var _dirty := false
var _painted := false


func setup(pack: Pack) -> void:
	_pack = pack
	_doc = pack.doc.reeds
	var c: Dictionary = _doc.clump
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(c.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(c.nor)
	a[Mesh.ARRAY_TEX_UV] = pack.vec2(c.uv)
	a[Mesh.ARRAY_COLOR] = pack.colors(c.col)
	a[Mesh.ARRAY_INDEX] = pack.ints(c.idx)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_material.shader = load("res://plants/reed.gdshader")
	mesh.surface_set_material(0, _material)
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true              # without them Compatibility multiplies the colours of the mesh by 0
	_multi.use_custom_data = true
	_multi.mesh = mesh
	_multi.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_node.multimesh = _multi
	_node.layers = 1 << 17
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_node)


## The 6 pictures (3 kinds, 2 of each) as one texture: colour over black, with the cover in the alpha. Each is painted at twice
## its size: Compatibility has no MSAA in 2D.
func _paint() -> void:
	_painted = true
	var n: int = _doc.pictures.size()
	var all := Image.create_empty(TEXELS.x * n, TEXELS.y, false, Image.FORMAT_RGBA8)
	var view := SubViewport.new()
	view.size = TEXELS * 2
	view.transparent_bg = true
	view.disable_3d = true
	var node := MeshInstance2D.new()
	node.scale = Vector2(2.0 * TEXELS.x / float(_doc.wide), -2.0 * TEXELS.y / 1.06)
	node.position = Vector2(TEXELS.x, 2.0 * TEXELS.y)
	view.add_child(node)
	add_child(view)
	for i in n:
		var p: Dictionary = _doc.pictures[i]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _pack.vec3(p.pos)
		a[Mesh.ARRAY_COLOR] = _pack.colors(p.col)
		a[Mesh.ARRAY_INDEX] = _pack.ints(p.idx)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		node.mesh = mesh
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if image == null:                 # no screen (tests)
			return
		image.resize(TEXELS.x, TEXELS.y, Image.INTERPOLATE_BILINEAR)
		image.convert(Image.FORMAT_RGBA8)
		all.blit_rect(image, Rect2i(Vector2i.ZERO, TEXELS), Vector2i(i * TEXELS.x, 0))
	view.queue_free()
	all.generate_mipmaps()
	_material.set_shader_parameter("atlas", ImageTexture.create_from_image(all))


## `rows`: x, y, z, height, kind of each plant, one after the other.
func add(key: String, rows: PackedFloat32Array) -> void:
	remove(key)
	if rows.is_empty():
		return
	if not _painted:
		_paint()
	var list: Array = []
	for k in range(0, rows.size(), 5):
		var s := fmod(absf(sin(rows[k] * 12.9898 + rows[k + 2] * 78.233) * 43758.5453), 1.0)
		var picture := int(rows[k + 4]) * 2 + (0 if s < 0.5 else 1)
		var h := rows[k + 3]
		var w := (1.0 if picture >= 4 else 0.75) + 0.45 * h
		var turn := s * TAU
		var place := Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(w, h * 1.06, w)), Vector3(rows[k], rows[k + 1] - 0.03, rows[k + 2]))
		list.append([place, Color(picture, 0.82 + 0.36 * fmod(turn * 7.3, 1.0), 0, 0)])
	_tiles[key] = list
	total += list.size()
	_dirty = true


func remove(key: String) -> void:
	if _tiles.has(key):
		total -= _tiles[key].size()
		_tiles.erase(key)
		_dirty = true


func set_enabled(on: bool) -> void:
	enabled = on
	_node.visible = on


func _process(_delta: float) -> void:
	if not enabled or (total == 0 and not _dirty):
		return
	var camera := get_viewport().get_camera_3d()
	if camera and (_dirty or camera.global_position.distance_to(_at) > STEP):
		_sort(camera.global_position)


## The clumps in the range round the camera, the near ones first: the early depth test.
func _sort(eye: Vector3) -> void:
	_at = eye
	_dirty = false
	if _multi.instance_count < total:
		_multi.instance_count = ceili(total / 1024.0) * 1024
	var n := 0
	for i in 3:
		var from := RINGS[i] * RINGS[i]
		var to := RINGS[i + 1] * RINGS[i + 1]
		for list: Array in _tiles.values():
			for r: Array in list:
				var o: Vector3 = r[0].origin
				var d := (o.x - eye.x) ** 2 + (o.z - eye.z) ** 2
				if d >= from and d < to:
					_multi.set_instance_transform(n, r[0])
					_multi.set_instance_color(n, Color.WHITE)
					_multi.set_instance_custom_data(n, r[1])
					n += 1
	_multi.visible_instance_count = n
	_node.visible = n > 0
