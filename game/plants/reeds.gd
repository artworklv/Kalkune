extends Node3D
## The reeds round the lake (reeds.js of the old game): the plants come with the tiles of the territory. Their pictures are
## painted once, when the first plants come. One MultiMesh for all tiles, its list is put together again from squares
## of 16 m when the camera moved 6 m (a walk over each clump took 22 ms on a Mac at the lake).

const FAR := 230.0
const STEP := 6.0
const RINGS: Array[float] = [25.0, 70.0, FAR + STEP]
const CELL := 16.0
const ROW := 5                ## numbers of a plant in the file of the tile
const WIDE := 20              ## numbers of a clump in the MultiMesh
const PART := 500.0           ## us of a frame for the reeds of a new tile
const TEXELS := Vector2i(512, 1024)       ## of one picture

var total := 0
var enabled := true

var _doc: Dictionary
var _pack: Pack
var _multi := MultiMesh.new()
var _node := MultiMeshInstance3D.new()
var _material := ShaderMaterial.new()
var _beds: Dictionary[String, Bed] = {}
var _waits: Array[String] = []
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


## `rows`: x, y, z, height, kind of each plant, one after the other. Without `at_once` they come in the next frames, a part in each.
func add(key: String, rows: PackedFloat32Array, at_once := true) -> void:
	remove(key)
	if rows.is_empty():
		return
	if not _painted:
		_paint()
	var bed := Bed.new()
	bed.rows = rows
	total += rows.size() / ROW
	_beds[key] = bed
	if at_once:
		bed.make(INF)
		_dirty = true
	else:
		_waits.append(key)


func remove(key: String) -> void:
	if _beds.has(key):
		total -= _beds[key].rows.size() / ROW
		_beds.erase(key)
		_waits.erase(key)
		_dirty = true


func set_enabled(on: bool) -> void:
	enabled = on
	_node.visible = on


func _process(_delta: float) -> void:
	if not enabled or (total == 0 and not _dirty):
		return
	if not _waits.is_empty() and _beds[_waits[0]].make(PART):
		_waits.remove_at(0)
		_dirty = true
	var camera := get_viewport().get_camera_3d()
	if camera and (_dirty or camera.global_position.distance_to(_at) > STEP):
		_at = camera.global_position
		_dirty = false
		_send(near(_at))


## The numbers of the clumps in the cells in the range round `eye`, the near cells first: the early depth test.
func near(eye: Vector3) -> PackedFloat32Array:
	var rings: Array[Array] = [[], [], []]
	for bed: Bed in _beds.values():
		if not bed.ready:
			continue
		for cell: Vector2i in bed.cells:
			var d := Vector2(maxf(absf((cell.x + 0.5) * CELL - eye.x) - 0.5 * CELL, 0.0), maxf(absf((cell.y + 0.5) * CELL - eye.z) - 0.5 * CELL, 0.0)).length()
			if d < RINGS[2]:
				rings[0 if d < RINGS[0] else 1 if d < RINGS[1] else 2].append(bed.cells[cell])
	var out := PackedFloat32Array()
	for ring in rings:
		for part: PackedFloat32Array in ring:
			out.append_array(part)
	return out


func _send(list: PackedFloat32Array) -> void:
	var n := list.size() / WIDE
	if _multi.instance_count < n:
		_multi.instance_count = ceili(n / 1024.0) * 1024
	if n > 0:
		list.resize(_multi.instance_count * WIDE)
		_multi.buffer = list
	_multi.visible_instance_count = n
	_node.visible = n > 0


## The reeds of one tile in squares, each with the numbers that the MultiMesh takes: a move of the camera only puts them together.
class Bed:
	var rows: PackedFloat32Array
	var cells: Dictionary[Vector2i, PackedFloat32Array] = {}
	var ready := false
	var _next := 0

	## Works for `time` us; true = all of them are there.
	func make(time: float) -> bool:
		var end := Time.get_ticks_usec() + time
		while _next < rows.size():
			var x := rows[_next]
			var z := rows[_next + 2]
			var h := rows[_next + 3]
			var kind := int(rows[_next + 4])
			_next += ROW
			var s := fmod(absf(sin(x * 12.9898 + z * 78.233) * 43758.5453), 1.0)
			var picture := kind * 2 + (0 if s < 0.5 else 1)
			var w := (1.0 if picture >= 4 else 0.75) + 0.45 * h
			var turn := s * TAU
			var c := cos(turn) * w
			var e := sin(turn) * w
			# the transform by lines, the colour (white), the picture and the tone
			cells.get_or_add(Vector2i(floori(x / CELL), floori(z / CELL)), PackedFloat32Array()).append_array(PackedFloat32Array([
				c, 0.0, e, x, 0.0, h * 1.06, 0.0, rows[_next - 4] - 0.03, -e, 0.0, c, z,
				1.0, 1.0, 1.0, 1.0, picture, 0.82 + 0.36 * fmod(turn * 7.3, 1.0), 0.0, 0.0]))
			if Time.get_ticks_usec() > end:
				break
		ready = _next >= rows.size()
		return ready
