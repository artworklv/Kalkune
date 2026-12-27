class_name Wounds
extends RefCounted
## The wounds of one body: a picture for each mesh that was hit, in its UV space, which the shader lays over the skin,
## the cloth or the vest. A wound grows for 4 s.

const SIZE := 512
const GROW := 4.0
const MOST := 24
const REACH := 0.35                                     ## m: the hit capsule and the surface differ at most by this
const TILES := {"skin": 14, "cloth": 13, "vest": 15}    ## of fx/decals.png (4 × 4)

class Mark:
	var at: Vector2
	var turn: float
	var kind: String
	var hole: float
	var small: float
	var large: float
	var born: float

class Sheet extends Node2D:
	var marks: Array[Mark] = []
	var decals: Texture2D
	var hole: Texture2D

	func _draw() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		var tile := decals.get_size() / 4.0
		for m in marks:
			var r := lerpf(m.small, m.large, minf(1.0, (now - m.born) / GROW))
			var n: int = TILES[m.kind]
			# the UV space repeats: a wound at an edge goes on at the other one
			for dx in [-SIZE, 0, SIZE]:
				for dy in [-SIZE, 0, SIZE]:
					var at := m.at + Vector2(dx, dy)
					if at.x < -r or at.y < -r or at.x > SIZE + r or at.y > SIZE + r:
						continue
					draw_set_transform(at, m.turn)
					draw_texture_rect_region(decals, Rect2(-r, -r, 2 * r, 2 * r), Rect2(Vector2(n % 4, n / 4) * tile, tile))
					if m.kind != "vest":
						draw_texture_rect(hole, Rect2(-m.hole, -m.hole, 2 * m.hole, 2 * m.hole), false)

class Page:
	var view: SubViewport
	var sheet: Sheet
	var until := 0.0
	var next := 0.0

static var decals: Texture2D
static var _hole: GradientTexture2D
static var _trees: Dictionary[String, TriangleMesh] = {}

var _puppet: Puppet
var _pages: Dictionary[String, Page] = {}


static func load_decals() -> void:
	var image := Image.new()
	if image.load_png_from_buffer(await Files.fetch("models/fx/decals.png")) == OK:
		decals = ImageTexture.create_from_image(image)
	_hole = GradientTexture2D.new()
	_hole.fill = GradientTexture2D.FILL_RADIAL
	_hole.fill_from = Vector2(0.5, 0.5)
	_hole.fill_to = Vector2(1.0, 0.5)
	_hole.gradient = Gradient.new()
	_hole.gradient.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	_hole.gradient.colors = PackedColorArray([Color8(12, 2, 2), Color8(40, 4, 4, 242), Color8(60, 6, 6, 0)])


func _init(puppet: Puppet) -> void:
	_puppet = puppet


## The visible surface on the way of a bullet near the hit `at` on the bone `bone`: {mesh, uv, kind, position, scale} or {}.
## The skin is taken as stiff round that bone: the ray goes into its space at rest.
func surface(bone: int, at: Vector3, way: Vector3) -> Dictionary:
	var sk := _puppet.skeleton
	var into := sk.get_bone_global_rest(bone) * (sk.global_transform * sk.get_bone_global_pose(bone)).affine_inverse()
	var from := into * (at - way * REACH)
	var to := into * (at + way * REACH)
	var best := {}
	for title: String in _puppet.meshes:
		if not _puppet.body.solid.has(title) or not _puppet.meshes[title].visible:
			continue
		var key := _puppet.body.key + title
		if not _trees.has(key):
			_trees[key] = TriangleMesh.new()
			_trees[key].create_from_faces(_puppet.body.solid[title][0])
		var hit := _trees[key].intersect_segment(from, to)
		if hit.is_empty() or (not best.is_empty() and from.distance_squared_to(hit.position) >= from.distance_squared_to(best.rest)):
			continue
		best = {"mesh": title, "face": int(hit.face_index), "rest": hit.position}
	if best.is_empty():
		return {}
	var faces: PackedVector3Array = _puppet.body.solid[best.mesh][0]
	var uvs: PackedVector2Array = _puppet.body.solid[best.mesh][1]
	var i: int = 3 * best.face
	var w := Geometry3D.get_triangle_barycentric_coords(best.rest, faces[i], faces[i + 1], faces[i + 2])
	var area := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length()
	var flat := absf((uvs[i + 1] - uvs[i]).cross(uvs[i + 2] - uvs[i]))
	return {
		"mesh": best.mesh, "uv": uvs[i] * w.x + uvs[i + 1] * w.y + uvs[i + 2] * w.z, "position": into.affine_inverse() * best.rest,
		"kind": "vest" if best.mesh.begins_with("vest") else "skin" if best.mesh.begins_with("body") or best.mesh.begins_with("skin_") else "cloth",
		"scale": sqrt(area / flat) if flat > 1e-12 else 1.0,      # m for the whole width of the picture
	}


## Paints a wound (or a scuff on the vest) at a hit of `surface`.
func add(hit: Dictionary) -> void:
	if decals == null:
		return
	var page := _page(hit.mesh)
	var px: float = SIZE / hit.scale
	var m := Mark.new()
	m.kind = hit.kind
	m.at = Vector2(fposmod(hit.uv.x, 1.0), fposmod(hit.uv.y, 1.0)) * SIZE
	m.turn = randf() * TAU
	m.born = Time.get_ticks_msec() / 1000.0
	m.hole = px * {"skin": 0.01, "vest": 0.03, "cloth": 0.012}[m.kind]
	m.small = px * (0.025 if m.kind == "skin" else 0.03)
	m.large = px * (0.07 if m.kind == "cloth" else 0.03)
	page.sheet.marks.append(m)
	if page.sheet.marks.size() > MOST:
		page.sheet.marks.pop_front()
	page.until = m.born + GROW + 0.5
	page.next = 0.0
	update()


func count() -> int:
	var n := 0
	for title in _pages:
		n += _pages[title].sheet.marks.size()
	return n


func _page(title: String) -> Page:
	if _pages.has(title):
		return _pages[title]
	var page := Page.new()
	page.view = SubViewport.new()
	page.view.size = Vector2i(SIZE, SIZE)
	page.view.transparent_bg = true
	page.view.disable_3d = true
	page.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	page.sheet = Sheet.new()
	page.sheet.decals = decals
	page.sheet.hole = _hole
	page.view.add_child(page.sheet)
	_puppet.add_child(page.view)
	var mesh := _puppet.meshes[title]
	for s in mesh.mesh.get_surface_count():
		var own: ShaderMaterial = _puppet.body.materials[title][s].duplicate()
		own.set_shader_parameter("wounds", page.view.get_texture())
		mesh.set_surface_override_material(s, own)
	_pages[title] = page
	return page


## Paints the growing wounds once in a second.
func update() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for title in _pages:
		var page := _pages[title]
		if page.next <= now and now < page.until + 1.0:
			page.next = now + 1.0
			page.sheet.queue_redraw()
			page.view.render_target_update_mode = SubViewport.UPDATE_ONCE


func clear() -> void:
	for title in _pages:
		for s in _puppet.meshes[title].get_surface_override_material_count():
			_puppet.meshes[title].set_surface_override_material(s, null)
		_pages[title].view.queue_free()
	_pages.clear()
