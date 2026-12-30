extends Node3D
## The trees of the site and of the tiles of the territory (trees.js of the old game). Near the eye a tree has bark and cards
## with pictures of twigs, from 40 to 48 m it changes to one card with a picture of the whole tree. The far cards lie in chunks
## for good and cast the shadows; the list of the near trees is made again when the camera moved or turned a little.

const CELL := 8.0                         ## m: the grid of the trunks
const CHUNK := 128.0
const REACH := 48.0                       ## m: the end of the near trees (SWAP_CLOSE of leaf.gdshaderinc)
const SAWS := 8                           ## cuts that bark.gdshader knows at one time
const RINGS := 24                         ## at most so many of `ring_at` for each kind
const LEVEL_0 := 18.0                     ## m: from here fewer cards and a simpler bark
const MOVED := 1.5                        ## m: a new near list
const TURNED := 0.985                     ## the cosine of 10 degrees
const SIGHT_TURNED := 0.9988              ## of 2.8 degrees: down a magnifying sight the list is made again earlier …
const SIGHT_MORE := 0.055                 ## rad: … and has the trees so far beside its field
const SCOPE_ZOOM := 2.0
const TICK := 0.5
const LOOK := 500
const TRUNK_H := 3.0                      ## m: the part of a trunk that stops a player
const LAYER_TRUNKS := 256                 ## the trunks round the player
const LAYER_STOPS := 512                  ## those that stop a vehicle, and the logs that lie
const LIFT := Vector2(1.2, 1.05)          ## the cards, the pictures: lighter against the shadows of SSAO
const TONES := {"spruce": 0.86, "pine": 0.76, "pinelet": 0.80}
const CONIFERS: Array[String] = ["spruce", "pine", "pinelet"]
const X0 := -4352.0                       ## the cells of the numbers (thingKinds.js)
const Z0 := -2304.0

class Plant:
	var id: int                           ## the cell of 12.5 cm of its place, as on the server
	var kind: int
	var at: Vector3                       ## the foot; `foot` = its height before a crater
	var foot: float
	var yaw: float
	var scale: float
	var lean: Vector2                     ## m to the side for each metre up
	var width: float
	var height: float
	var h: float                          ## m
	var r: float                          ## m, the trunk
	var hash: float
	var fall := Vector4(0, 0, 0, 1)       ## the turn (rad) towards x and z, the height where it begins, the length of the bow
	var down := false
	var shown := true
	var burnt := 0.0                      ## 0..1: its leaves are gone and its bark is char
	var chunk: MultiMesh
	var slot: int
	var near: MultiMesh
	var near_slot: int

	func pose() -> Transform3D:
		var c := cos(yaw)
		var s := sin(yaw)
		return Transform3D(Vector3(c * width, 0, -s * width) * scale, Vector3(lean.x, 1.0, lean.y) * height * scale, Vector3(s * width, 0, c * width) * scale, at)

	func custom() -> Color:
		return Color(minf(hash, 0.999) + floorf(burnt * 8.0), scale if shown else 0.0, height, kind)

	func turn() -> Color:
		return Color(fall.x, fall.y, fall.z, fall.w)

	## The trunk `y` m over the foot, of a tree that stands or leans.
	func over(y: float) -> Vector3:
		var full := Vector2(fall.x, fall.y).length()
		var out := at + Vector3(lean.x * y, y, lean.y * y)
		if full < 1e-4 or y <= fall.z:
			return out
		var s := maxf(0.0, y - fall.z - 0.5 * fall.w) * tan(minf(full, 1.3)) / full      # the bow ends about in its middle
		return out + Vector3(fall.x * s, 0, fall.y * s)

	## The point of the trunk that is `y` m along it from the foot (`bent` of leaf.gdshaderinc).
	func point(y: float) -> Vector3:
		var full := Vector2(fall.x, fall.y).length()
		var l := lean * y
		if full < 1e-4 or y <= fall.z:
			return at + Vector3(l.x, y, l.y)
		var d := Vector2(fall.x, fall.y) / full
		var length := maxf(fall.w, 0.01)
		var k := full / length
		var a := minf(full, (y - fall.z) * k)
		var rest := maxf(y - fall.z - length, 0.0)
		var q := l.dot(d)
		var along := (1.0 - cos(a)) / k + rest * sin(a) + q * (cos(a) - 1.0)
		return at + Vector3(l.x + d.x * along, fall.z + sin(a) / k + rest * cos(a) - q * sin(a), l.y + d.y * along)

var kinds: Array = []
var by_id: Dictionary[int, Plant] = {}
var volume := true                        ## the option `trees3d`
var _coming: Dictionary[String, Array] = {}      ## sets whose records are not all there
var on_set := Callable()                  ## tree_fall.gd: the trees of a tile are there

var _world: World
var _grid: Dictionary[Vector2i, Array] = {}
var _sets: Dictionary[String, Dictionary] = {}
var _near: Array = []                     # of each kind: 2 levels of MultiMesh
var _picked: Array[Plant] = []
var _quad: ArrayMesh
var _far := ShaderMaterial.new()
var _materials: Array[ShaderMaterial] = []
var _eye := Vector3.INF
var _way := Vector3.ZERO
var _field := 0.0
var _sight := 0.0
var _vehicle := Vector2.ZERO              # the height and the distance in the view of the vehicle that the camera looks at, 0 = none
var _bark: Dictionary[Vector2i, Vector3] = {}
var _outlines: Dictionary[Vector2i, PackedVector2Array] = {}
var _rings: Dictionary[int, PackedFloat32Array] = {}      ## kind -> the heights of `ring_at`, in the mesh
var _bark_shader: Shader = load("res://plants/bark.gdshader")
var _saw_tree := PackedVector4Array()
var _saw_cut := PackedVector4Array()
var _wait := 0.0
var _look: Array[Plant] = []            ## the trees whose ground is looked at next: it can be a crater, or whole again
var _bodies: Dictionary[Plant, StaticBody3D] = {}
var _bodies_wait := 0.0


## The pictures come with half of their size: the whole ones take their place before he meets others, one in a frame.
func _sharpen(glb: Glb) -> void:
	await Files.turn(&"trees")
	var pack := Pack.open(await Files.fetch("models/trees.glb", Files.SHARP))
	for entry: Dictionary in pack.doc.images if pack else []:
		await get_tree().process_frame
		glb.set_picture(int(entry.image), pack.image(entry))
	Files.over(&"trees")


func setup(world: World, pack: Pack) -> void:
	_world = world
	kinds = pack.doc.kinds
	var glb := Glb.open(await Files.fetch("models/trees.glb", Files.FLAT))
	var maps: Dictionary[String, Texture2D] = {}
	await glb.unpack(get_tree())
	for i in glb.doc.materials.size():
		var m := glb.material(i)
		maps[m.resource_name] = m.albedo_texture
		maps[m.resource_name + "_n"] = m.normal_texture
	if Files.waits:
		_sharpen(glb)
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	var trans := PackedFloat32Array()
	var b := PackedFloat32Array()
	var foot := PackedFloat32Array()
	var tone := PackedFloat32Array()
	for k: Dictionary in kinds:
		h.append(k.h)
		r.append(k.r)
		b.append(k.b)
		foot.append(k.foot)
		trans.append(0.3 if CONIFERS.has(k.name) else 1.0)
		tone.append(TONES.get(k.name, 0.92))
	_far.shader = load("res://plants/impostor.gdshader")
	_far.set_shader_parameter("pictures", maps.k16_tree_impostor)
	_far.set_shader_parameter("reliefs", maps.k16_tree_impostor_n)
	_far.set_shader_parameter("kind_b", b)
	_far.set_shader_parameter("kind_foot", foot)
	_far.set_shader_parameter("kind_tone", tone)
	_materials.append(_far)
	var card: Shader = load("res://plants/card.gdshader")
	for i in kinds.size():
		var k: Dictionary = kinds[i]
		var leaves := ShaderMaterial.new()
		leaves.shader = card
		leaves.set_shader_parameter("leaves", maps.k16_tree_leaf)
		leaves.set_shader_parameter("kind", i)
		leaves.set_shader_parameter("hang", 1.0 if k.name == "willow" else 0.0)
		var wood := ShaderMaterial.new()
		wood.shader = _bark_shader
		wood.set_shader_parameter("bark", maps.k16_tree_bark)
		wood.set_shader_parameter("bark_n", maps.k16_tree_bark_n)
		wood.set_shader_parameter("kind", i)
		wood.set_shader_parameter("trunk", k.trunk)
		wood.set_shader_parameter("tint", Vector3(k.tint[0], k.tint[1], k.tint[2]))
		_materials.append_array([leaves, wood])
		var levels: Array[MultiMesh] = []
		for level in 2:
			levels.append(_multi(_model(pack, k, level, wood, leaves), 0, false))
		_near.append(levels)
	for m in _materials:
		m.set_shader_parameter("kind_h", h)
		m.set_shader_parameter("kind_r", r)
		m.set_shader_parameter("kind_trans", trans)
	_quad = ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4])
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_quad.surface_set_material(0, _far)
	var chunks: Dictionary[Vector2i, Array] = {}
	for row: Array in pack.doc.list:
		var t := _record(row)
		_enter(t)
		var c := Vector2i((Vector2(t.at.x, t.at.z) / CHUNK).floor())
		if not chunks.has(c):
			chunks[c] = []
		chunks[c].append(t)
	for list: Array in chunks.values():
		_chunk(list)


## A crater is there (the trees round it are looked at), or the ground is whole again (all of them).
func ground_changed(at := Vector3.INF, radius := 0.0) -> void:
	if not at.is_finite():
		_look.assign(by_id.values())
		return
	var reach := radius + CELL
	for i in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
		for k in range(floori((at.z - reach) / CELL), floori((at.z + reach) / CELL) + 1):
			_look.append_array(_grid.get(Vector2i(i, k), []))


## The bark and the cards of a kind as 2 surfaces of one mesh.
func _model(pack: Pack, k: Dictionary, level: int, wood: ShaderMaterial, leaves: ShaderMaterial) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var b: Dictionary = k.bark[level]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(b.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(b.nor)
	a[Mesh.ARRAY_CUSTOM0] = pack.floats(b.a)
	a[Mesh.ARRAY_CUSTOM1] = pack.floats(b.dir)
	a[Mesh.ARRAY_INDEX] = pack.ints(b.idx)
	var wide := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, wide << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.surface_set_material(0, wood)
	var c: Dictionary = k.cards[level]
	var e := []
	e.resize(Mesh.ARRAY_MAX)
	e[Mesh.ARRAY_VERTEX] = pack.vec3(c.pos)
	e[Mesh.ARRAY_NORMAL] = pack.vec3(c.nor)
	e[Mesh.ARRAY_CUSTOM0] = pack.floats(c.a)
	e[Mesh.ARRAY_CUSTOM1] = pack.floats(c.u)
	e[Mesh.ARRAY_CUSTOM2] = pack.floats(c.v)
	e[Mesh.ARRAY_INDEX] = pack.ints(c.idx)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e, [], {}, wide << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	mesh.surface_set_material(1, leaves)
	return mesh


func _multi(mesh: Mesh, count: int, shadows: bool) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.layers = 1 << 17                 # not in the light of the real lamps
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	multi.set_meta("node", node)
	return multi


## One mesh with the far pictures of `list`; it casts the shadows.
func _chunk(list: Array) -> MultiMesh:
	var multi := _multi(_quad, list.size(), true)
	var box := AABB(list[0].at, Vector3.ZERO)
	for i in list.size():
		var t: Plant = list[i]
		t.chunk = multi
		t.slot = i
		_write(t)
		box = box.expand(t.at).expand(t.at + Vector3(0, t.h, 0))
	multi.custom_aabb = box.grow(25.0)
	return multi


func _write(t: Plant) -> void:
	t.chunk.set_instance_transform(t.slot, t.pose())
	t.chunk.set_instance_color(t.slot, t.turn())
	t.chunk.set_instance_custom_data(t.slot, t.custom())


static func number(x: float, z: float) -> int:
	return floori((x - X0) * 8.0) * 65536 + floori((z - Z0) * 8.0)


## A row: kind, x, y, z, yaw, scale and maybe lean x, lean z, width, height.
func _record(row: Array) -> Plant:
	var t := Plant.new()
	t.kind = int(row[0])
	t.at = Vector3(row[1], row[2], row[3])
	t.foot = t.at.y
	t.id = number(row[1], row[3])
	t.yaw = row[4]
	t.scale = row[5]
	t.lean = Vector2(row[6], row[7]) if row.size() > 7 else Vector2.ZERO
	t.width = row[8] if row.size() > 8 else 1.0
	t.height = row[9] if row.size() > 9 else 1.0
	t.h = kinds[t.kind].h * t.scale * t.height
	t.r = kinds[t.kind].trunk * t.scale * t.width
	var a: float = sin(row[1] * 12.9898 + row[3] * 78.233) * 43758.5453
	t.hash = a - floorf(a)
	return t


## From now on the game finds it.
func _enter(t: Plant) -> void:
	var cell := Vector2i(floori(t.at.x / CELL), floori(t.at.z / CELL))
	if not _grid.has(cell):
		_grid[cell] = []
	_grid[cell].append(t)
	by_id[t.id] = t


## The trees of a tile of the territory: rows of 10 numbers one after the other, or each row in its array.
## `pause` = the work of more frames: the trees are there all at one time, after the last one.
func add_set(key: String, rows: Variant, pause := Callable()) -> void:
	remove_set(key)
	if rows.is_empty():
		return
	var list: Array[Plant] = []
	if rows is Array and rows[0] is Array:
		for row: Array in rows:
			list.append(_record(row))
	else:
		var flat := Array(rows)
		_coming[key] = list
		for i in range(0, flat.size(), 10):
			list.append(_record(flat.slice(i, i + 10)))
			if pause.is_valid() and i % 400 == 390:
				await pause.call("trees")
				if not is_same(_coming.get(key), list):
					return
		_coming.erase(key)
	for t in list:
		_enter(t)
	_sets[key] = {"multi": _chunk(list), "trees": list}
	_look.append_array(list)
	_eye = Vector3.INF
	if on_set.is_valid():
		on_set.call(list)


func remove_set(key: String) -> void:
	_coming.erase(key)
	if not _sets.has(key):
		return
	var gone: Dictionary = _sets[key]
	_sets.erase(key)
	(gone.multi as MultiMesh).get_meta("node").queue_free()
	gone.multi.remove_meta("node")
	for t: Plant in gone.trees:
		var cell := Vector2i(floori(t.at.x / CELL), floori(t.at.z / CELL))
		if _grid.has(cell):
			_grid[cell].erase(t)
			if _grid[cell].is_empty():
				_grid.erase(cell)
		if by_id.get(t.id) == t:
			by_id.erase(t.id)
		_drop_body(t)
	_eye = Vector3.INF


## The trees that stand within `reach` m of (x, z).
func near(x: float, z: float, reach: float) -> Array[Plant]:
	var out: Array[Plant] = []
	var at := Vector2(x, z)
	for i in range(floori((x - reach) / CELL), floori((x + reach) / CELL) + 1):
		for k in range(floori((z - reach) / CELL), floori((z + reach) / CELL) + 1):
			for t: Plant in _grid.get(Vector2i(i, k), []):
				if t.shown and at.distance_squared_to(Vector2(t.at.x, t.at.z)) < reach * reach:
					out.append(t)
	return out


## Plant `t` turns by the vector (x, z) (rad), above y0 (m) over the length `length` (m).
func bend(t: Plant, x: float, z: float, y0: float, length: float) -> void:
	t.fall = Vector4(x, z, y0, length)
	t.chunk.set_instance_color(t.slot, t.turn())
	if t.near:
		t.near.set_instance_color(t.near_slot, t.turn())


## The fire took the part `part` of the leaves of `t`.
func burn(t: Plant, part: float) -> void:
	if floorf(t.burnt * 8.0) == floorf(part * 8.0):
		return
	t.burnt = part
	t.chunk.set_instance_custom_data(t.slot, t.custom())
	if t.near:
		t.near.set_instance_custom_data(t.near_slot, t.custom())


func look_at_ground(t: Plant) -> void:
	_look.append(t)


## The mesh of a trunk has a ring at each metre only, so a cut would draw it out thin from one to the next. The kind gets rings of its own
## where this tree is cut: `y` m and `y` + `gap` m over its foot.
func ring_at(t: Plant, y: float, gap: float) -> void:
	for h: float in [y, y + gap]:
		var at := snappedf(h / (t.scale * t.height), 0.0001)
		var done: PackedFloat32Array = _rings.get_or_add(t.kind, PackedFloat32Array())
		if done.size() >= RINGS or done.has(at):
			continue
		done.append(at)
		_rings[t.kind] = done
		for level: MultiMesh in _near[t.kind]:
			level.mesh = _split(level.mesh, at)


## The same mesh with new corners where the plane at the height `at` goes through the bark.
func _split(mesh: ArrayMesh, at: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var wide := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		a[Mesh.ARRAY_TANGENT] = null      # (it says that there are some)
		if s == 0:
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var c0: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
			var c1: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var added: Dictionary[Vector2i, int] = {}
			for i in range(0, index.size(), 3):
				var up := int(v[index[i]].y > at) + int(v[index[i + 1]].y > at) + int(v[index[i + 2]].y > at)
				if up == 0 or up == 3:
					continue
				var k := 0
				while (v[index[i + k]].y > at) != (up == 1):      # the corner that is alone on its side
					k += 1
				var p := index[i + k]
				var q := index[i + (k + 1) % 3]
				var r := index[i + (k + 2) % 3]
				var mid: Array[int] = []
				for e: int in [q, r]:
					var key := Vector2i(mini(p, e), maxi(p, e))
					if not added.has(key):
						var f := (at - v[key.x].y) / (v[key.y].y - v[key.x].y)
						added[key] = v.size()
						var corner := v[key.x].lerp(v[key.y], f)
						corner.y = at
						v.append(corner)
						n.append(n[key.x].lerp(n[key.y], f).normalized())
						for j in 4:
							c0.append(lerpf(c0[key.x * 4 + j], c0[key.y * 4 + j], f))
							c1.append(lerpf(c1[key.x * 4 + j], c1[key.y * 4 + j], f))
					mid.append(added[key])
				index[i] = p
				index[i + 1] = mid[0]
				index[i + 2] = mid[1]
				index.append_array([mid[0], q, r, mid[0], r, mid[1]])
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = n
			a[Mesh.ARRAY_CUSTOM0] = c0
			a[Mesh.ARRAY_CUSTOM1] = c1
			a[Mesh.ARRAY_INDEX] = index
		var format := wide << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | (wide << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT if s > 0 else 0)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, format)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## The bark leaves out the cuts of the saws at the nearest trees: {t, y, bark, d (rad), gap (m)}.
func saw_cuts(list: Array[Dictionary]) -> void:
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t.at.distance_squared_to(_eye) < b.t.at.distance_squared_to(_eye))
	var tree := PackedVector4Array()
	var cut := PackedVector4Array()
	for c in list.slice(0, SAWS):
		var t: Plant = c.t
		tree.append(Vector4(t.at.x, t.at.z, c.y, c.bark.y))
		cut.append(Vector4(c.bark.x + t.lean.x * c.y, c.bark.z + t.lean.y * c.y, c.d, c.gap))
	tree.resize(SAWS)
	cut.resize(SAWS)
	if tree == _saw_tree and cut == _saw_cut:
		return
	_saw_tree = tree
	_saw_cut = cut
	for m in _materials:
		if m.shader == _bark_shader:
			m.set_shader_parameter("saw_n", mini(list.size(), SAWS))
			m.set_shader_parameter("saw_tree", tree)
			m.set_shader_parameter("saw_cut", cut)


## The bark of round parts of trunks: a drum of the length and the radius `unit` along x, in the format of the trees, so it needs no pipeline of its own.
func bark_parts(kind: int, count: int, unit: float) -> MultiMesh:
	var wood: Material = (_near[kind][0].mesh as ArrayMesh).surface_get_material(0)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var index := PackedInt32Array()
	for k in 2:
		for i in 13:
			var out := Vector3(0, cos(TAU * i / 12.0), sin(TAU * i / 12.0))
			v.append(Vector3((k - 0.5) * unit, out.y * unit, out.z * unit))
			n.append(out)
			c0.append_array([i / 12.0, k * 0.45, 0.0, 1.0])
			c1.append_array([1.0, 0.0, 0.0, 0.0])
			if k and i:
				index.append_array([i - 1, i, 12 + i, i, 13 + i, 12 + i])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_CUSTOM1] = c1
	a[Mesh.ARRAY_INDEX] = index
	var wide := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, wide << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.surface_set_material(0, wood)
	var multi := _multi(mesh, count, false)
	multi.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	multi.visible_instance_count = 0
	return multi


## The trunk that is seen, `y` m over the foot of an upright tree: x, z = how far its middle is from the straight line, y = its radius. The meshes are
## crooked. It reads the mesh, so only for a cut.
func bark_at(t: Plant, y: float) -> Vector3:
	var key := Vector2i(t.id, roundi(y * 20.0))
	if _bark.has(key):
		return _bark[key]
	var a := (_near[t.kind][0].mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var at := y / (t.scale * t.height)
	var rings: Array[Rect2] = []           # the outlines at this height: the trunk is the widest, the others are boughs
	var of: Dictionary[Vector2i, int] = {}
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var side := PackedVector2Array()   # where the plane cuts this triangle
		for k in 3:
			var p := v[index[i + k]]
			var q := v[index[i + (k + 1) % 3]]
			if (p.y < at) != (q.y < at):
				var c := p.lerp(q, (at - p.y) / (q.y - p.y))
				side.append(Vector2(c.x, c.z))
		if side.size() < 2:
			continue
		var ends: Array[Vector2i] = [Vector2i((side[0] * 2000.0).round()), Vector2i((side[1] * 2000.0).round())]
		var n: int = of.get(ends[0], of.get(ends[1], -1))
		if n < 0:
			n = rings.size()
			rings.append(Rect2(side[0], Vector2.ZERO))
		rings[n] = rings[n].expand(side[0]).expand(side[1])
		for e in ends:
			var other: int = of.get(e, n)
			if other != n:                     # two parts of one outline meet
				rings[n] = rings[n].merge(rings[other])
				rings[other] = Rect2()
				for at_: Vector2i in of:
					if of[at_] == other:
						of[at_] = n
			of[e] = n
	var trunk := Rect2()
	var it := -1
	for n in rings.size():
		var r := rings[n]
		if r.get_center().length() < 6.0 * kinds[t.kind].trunk and r.size.x + r.size.y > trunk.size.x + trunk.size.y:
			trunk = r
			it = n
	if not trunk.has_area():
		return Vector3(0, t.r * (1.0 - 0.8 * y / t.h), 0)
	var middle := trunk.get_center()
	var wide := 0.25 * (trunk.size.x + trunk.size.y)
	var b := t.pose().basis
	var world := b.x * middle.x + b.z * middle.y
	_bark[key] = Vector3(world.x, wide * t.scale * t.width, world.z)
	var edge: Array[Vector2] = []
	for p: Vector2i in of:
		if of[p] == it:
			edge.append(Vector2(p) / 2000.0)
	edge.sort_custom(func(p: Vector2, q: Vector2) -> bool: return (p - middle).angle() < (q - middle).angle())
	var out := PackedVector2Array()
	for p in edge:
		var at_ := b.x * p.x + b.z * p.y
		out.append(Vector2(at_.x, at_.z))
	_outlines[key] = out
	return _bark[key]


## The corners of the trunk there, m from its straight line, round it.
func outline(t: Plant, y: float) -> PackedVector2Array:
	bark_at(t, y)
	return _outlines.get(Vector2i(t.id, roundi(y * 20.0)), PackedVector2Array())


func crown(t: Plant) -> Vector2:           ## the radius, the height of its middle
	return Vector2(kinds[t.kind].r * t.scale * t.width, kinds[t.kind].y * t.scale * t.height)


func conifer(t: Plant) -> bool:
	return CONIFERS.has(kinds[t.kind].name)


## The trunks that the way goes through, the nearest first: [{t, s (m along it), y (m over the foot), r}].
func through(from: Vector3, to: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var length := from.distance_to(to)
	var d := (to - from) / maxf(length, 1e-6)
	var flat := d.x * d.x + d.z * d.z
	if flat < 1e-4:
		return out
	var way := Vector2(d.x, d.z) / sqrt(flat)
	# cell by cell along the way: a bullet of 300 m would take each tree of a park
	var seen: Dictionary[Vector2i, bool] = {}
	var steps := ceili(length * sqrt(flat) / CELL) + 1
	for n in steps + 1:
		var p := Vector2(from.x, from.z) + way * minf(n * CELL, length * sqrt(flat))
		var c := Vector2i((p / CELL).floor())
		for i in range(-1, 2):
			for k in range(-1, 2):
				var cell := c + Vector2i(i, k)
				if seen.has(cell):
					continue
				seen[cell] = true
				for t: Plant in _grid.get(cell, []):
					if t.shown and not t.down:
						_cross(t, from, d, flat, length, out)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	return out


func _cross(t: Plant, from: Vector3, d: Vector3, flat: float, length: float, out: Array[Dictionary]) -> void:
	var s := ((t.at.x - from.x) * d.x + (t.at.z - from.z) * d.z) / flat
	var y := from.y + d.y * s - t.at.y
	if y > 0.0 and (t.lean != Vector2.ZERO or t.fall.x != 0.0 or t.fall.y != 0.0):      # it leans: once more, at the height of the hit
		var p := t.over(y)
		s = ((p.x - from.x) * d.x + (p.z - from.z) * d.z) / flat
		y = from.y + d.y * s - t.at.y
	if s < 0.0 or s > length or y < 0.0 or y > 0.75 * t.h:
		return
	var at := t.over(y)
	var r := maxf(0.015, t.r * (1.0 - 0.8 * y / t.h))
	if Vector2(from.x + d.x * s - at.x, from.z + d.z * s - at.z).length() < r:
		out.append({"t": t, "s": s, "y": y, "r": r})


# ---------------------------------------------------------------- the near trees
## Down a magnifying sight the trees in its field are near up to twice the distance: `field` = half its angle (rad), 0 = none.
func set_sight(field: float) -> void:
	_sight = tan(1.1 * field) if field > 0.0 else 0.0


## The camera looks at the own vehicle from outside: the crowns before it open. `middle` = its height and its distance in the view.
func set_vehicle(middle: Vector2) -> void:
	if middle.distance_squared_to(_vehicle) > 1e-4 or (middle.y > 0.0) != (_vehicle.y > 0.0):
		_vehicle = middle
		_tell_view()


func _tell_view() -> void:
	RenderingServer.global_shader_parameter_set("plant_view", Vector4(_sight, 0.0 if volume else 1.0, _vehicle.x, _vehicle.y))


func set_ao(on: bool) -> void:
	_far.set_shader_parameter("lift", LIFT.y if on else 1.0)
	for m in _materials:
		if m != _far:
			m.set_shader_parameter("lift", LIFT.x if on else 1.0)


func set_volume(on: bool) -> void:
	volume = on
	_eye = Vector3.INF


func _process(delta: float) -> void:
	if _near.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		if _look_for_craters():
			_wait = TICK
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var way := -camera.global_basis.z
	if eye.distance_squared_to(_eye) < MOVED * MOVED and way.dot(_way) > (SIGHT_TURNED if _sight > 0.0 else TURNED) and _field == camera.fov + _sight:
		return
	_eye = eye
	_way = way
	_field = camera.fov + _sight
	_tell_view()
	_place(eye, way, camera)


func _place(eye: Vector3, way: Vector3, camera: Camera3D) -> void:
	for t in _picked:
		t.near = null
	_picked.clear()
	var lists: Array = []
	for i in kinds.size():
		lists.append([[], []])
	if volume:
		var size := get_viewport().get_visible_rect().size
		# the cone round the picture, and what a turn of 10 degrees adds
		var half := atan(tan(deg_to_rad(camera.fov) / 2.0) * Vector2(size.x / size.y, 1.0).length()) + 0.18
		var reach := REACH + MOVED
		var field := tan(atan(_sight) + SIGHT_MORE) if _sight > 0.0 else 0.0
		for t in near(eye.x, eye.z, (reach + 6.0) * (SCOPE_ZOOM if _sight > 0.0 else 1.0)):
			var mid := t.point(0.5 * t.h) - eye
			var d := mid.length()
			var along := mid.dot(way)
			var ball := 0.6 * t.h + 1.0 + 0.5 * t.h * t.lean.length()
			var seen := d
			if _sight > 0.0:
				var room: float = along * field + MOVED + kinds[t.kind].r * t.scale * t.width + 0.5 * t.h * t.lean.length()
				if along > 0.0 and d * d - along * along < room * room:
					seen = d / SCOPE_ZOOM
			if seen >= reach or (d > ball and acos(clampf(along / d, -1.0, 1.0)) > half + asin(minf(1.0, ball / d))):
				continue
			lists[t.kind][0 if seen < LEVEL_0 + MOVED else 1].append(t)
	for i in kinds.size():
		for level in 2:
			var list: Array = lists[i][level]
			var multi: MultiMesh = _near[i][level]
			if multi.instance_count < list.size():
				multi.instance_count = maxi(32, nearest_po2(list.size()))
				multi.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
			multi.visible_instance_count = list.size()
			(multi.get_meta("node") as Node3D).visible = not list.is_empty()
			for n in list.size():
				var t: Plant = list[n]
				t.near = multi
				t.near_slot = n
				_picked.append(t)
				multi.set_instance_transform(n, t.pose())
				multi.set_instance_color(n, t.turn())
				multi.set_instance_custom_data(n, t.custom())


## A tree in a crater is gone until the ground is new; a tree that lies stays, with its foot in the crater.
## A look at all trees takes 15 ms on a Mac: `LOOK` us in a frame, true = none is left.
func _look_for_craters() -> bool:
	var ground := _world.module(&"destruction")
	if ground == null:
		return true
	var end := Time.get_ticks_usec() + LOOK
	while not _look.is_empty():
		if Time.get_ticks_usec() > end:
			return false
		var t: Plant = _look.pop_back()
		if by_id.get(t.id) != t:
			continue
		var hole: bool = ground.dug(t.at.x, t.at.z)
		if not hole and t.shown and t.at.y == t.foot:
			continue
		t.shown = not hole or t.down
		t.at.y = ground.surface(t.at.x, t.at.z) if hole and t.down else t.foot
		_write(t)
		if not t.shown:
			_drop_body(t)
		_eye = Vector3.INF
	return true


# ---------------------------------------------------------------- the trunks in the physics
## `wanted`: tree -> its layers. The bodies of all others go.
func set_bodies(wanted: Dictionary) -> void:
	for t: Plant in _bodies.keys():
		if not wanted.has(t):
			_drop_body(t)
	for t: Plant in wanted:
		if not _bodies.has(t):
			_add_body(t, wanted[t])
			continue
		_bodies[t].collision_layer = wanted[t]
		if _bodies[t].get_meta("fall") != t.fall and not _place_body(t):
			_drop_body(t)


func _drop_body(t: Plant) -> void:
	if _bodies.has(t):
		_bodies[t].queue_free()
		_bodies.erase(t)


func _add_body(t: Plant, layers: int) -> void:
	var node := CollisionShape3D.new()
	node.shape = CylinderShape3D.new()
	var body := StaticBody3D.new()
	body.collision_layer = layers
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	body.add_child(node)
	_bodies[t] = body
	if not _place_body(t):
		_bodies.erase(t)
		body.free()
		return
	add_child(body)


## The body follows its trunk; false = nothing of it stands out. A tree that sways keeps its body: a new one for each move would
## let the vehicle at it sink into the trunk.
func _place_body(t: Plant) -> bool:
	var from := t.over(0.0)
	var to := t.over(TRUNK_H)
	if t.down:                            # a log: only its top stands out of the ground
		var line: Array = _log(t)
		if line.is_empty():
			return false
		from = line[0]
		to = line[1]
	var body: StaticBody3D = _bodies[t]
	var shape: CylinderShape3D = (body.get_child(0) as CollisionShape3D).shape
	shape.radius = t.r
	shape.height = from.distance_to(to) + (0.0 if t.down else 0.2)
	body.transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))), (from + to) / 2.0)
	body.set_meta("fall", t.fall)
	return true


func _log(t: Plant) -> Array:
	var turn := Vector2(t.fall.x, t.fall.y)
	if 2.0 * t.r < 0.12 or turn.length() < 1.1:
		return []
	var d := turn.normalized()
	var a := t.at + Vector3(d.x, 0, d.y) * 0.5
	var b := t.at + Vector3(d.x, 0, d.y) * 0.55 * t.h
	var up := 0.14 - t.r
	return [Vector3(a.x, floor_at(a) + up, a.z), Vector3(b.x, floor_at(b) + up, b.z)]


## The height of the ground under `p` (6 m over it to 8 m below it).
func floor_at(p: Vector3) -> float:
	var hit := _world.ray(p + Vector3.UP * 6.0, p + Vector3.DOWN * 8.0, Site.LAYER_WORLD)
	return hit.position.y if hit else p.y
