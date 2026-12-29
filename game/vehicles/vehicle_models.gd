class_name VehicleModels
extends RefCounted
## The models of the vehicles: car.glb and btr.glb as meshes with levels of detail, and their materials. A part of the car has
## its vertices in the frame of the car, because its dents are there; its node turns about the hinge.

const DOORS: Array[String] = ["door_FL", "door_FR", "door_RL", "door_RR"]
## The hull and the shut doors as one mesh: 5 draws less for a car, 18 for a BTR, in each pass of the shadows too.
const BTR_WHOLE := "btr_whole"
const BENT: Array[String] = ["body", "lamp_front", "lamp_rear", "dash_face", "steering"]
const WHEELS: Array[String] = ["FL", "FR", "RL", "RR"]
const YARD_CARS := 5                  ## the cars from this number on live in the garages: they have the paint of their owner
const PAINTS: Array[String] = ["c9c2ae", "2f5d8a", "5d6f4a", "b9851f", "d8d6cd", "6f1d1b", "7f96a3", "3a4a3c"]
const LAMP_FRONT := Color("fff2dc")
const LAMP_REAR := Color("ff1e10")

## A mesh of a file with its material numbers.
class Part:
	var mesh: ArrayMesh
	var materials: Array[int] = []
	var hinge := Vector3.ZERO
	var axis := Vector3.UP
	var basis := Basis.IDENTITY

var car: VehicleKind
var btr: VehicleKind
var car_parts: Dictionary[String, Part] = {}
var btr_parts: Dictionary[String, Part] = {}
var btr_children: Dictionary[String, String] = {}
var shell: PackedVector3Array              ## the car as the bullets see it: triangles, closed, the windows open
var shell_points: PackedVector3Array       ## the same without doubles, and the number of each corner
var shell_index: PackedInt32Array
var panes: Array[TriangleMesh] = []        ## 0 windshield, 1 rear window, 2..5 the doors
var pane_middle: Array[Vector3] = []
var door_boxes: Array[AABB] = []
var dash_extras: Dictionary
var btr_shell: TriangleMesh
var btr_skins: Dictionary[String, TriangleMesh] = {}      ## the plates and what is on them: each part in its own frame
var load_ms := 0

var _car: Glb
var _btr: Glb
var _shaders: Dictionary[String, Shader] = {}
var _shared: Dictionary[String, ShaderMaterial] = {}
static var _code := FileAccess.get_file_as_string("res://vehicles/vehicle.gdshaderinc")


## From the bytes of car.glb. False after a fault.
func open_car(data: PackedByteArray) -> bool:
	var began := Time.get_ticks_msec()
	_car = Glb.open(data)
	if _car == null:
		return false
	var places: Dictionary[String, Vector3] = {}
	var by_name: Dictionary[String, Dictionary] = {}
	for n: Dictionary in _car.nodes:
		by_name[n.name] = n
		if n.has("translation") and not n.has("mesh"):
			places[n.name] = VehicleKind.vec(n.translation)
	var corners := _car.positions(_primitives(_car, by_name.ray_shell)[0])
	for i in _car.indices(_primitives(_car, by_name.ray_shell)[0]):
		shell.append(corners[i])
	_index_shell()
	car = VehicleKind.car(places, shell)
	for title: String in BENT + DOORS:
		var p := _part([[_car, by_name[title], VehicleKind.vec(by_name[title].get("translation", [0, 0, 0]))]])
		p.hinge = VehicleKind.vec(by_name[title].get("translation", [0, 0, 0]))
		if by_name[title].has("extras"):
			p.axis = VehicleKind.vec(by_name[title].extras.get("axis", [0, 1, 0])).normalized()
		car_parts[title] = p
	for title in DOORS:
		door_boxes.append(car_parts[title].mesh.get_aabb())
	car_parts.whole = _part((["body"] + DOORS).map(func(t: String) -> Array: return [_car, by_name[t], VehicleKind.vec(by_name[t].get("translation", [0, 0, 0]))]))
	for title: String in ["dash_live", "needle_speed", "needle_tach"]:
		car_parts[title] = _part([[_car, by_name[title], Vector3.ZERO]])
		car_parts[title].hinge = VehicleKind.vec(by_name[title].get("translation", [0, 0, 0]))
		if by_name[title].has("extras"):
			car_parts[title].axis = VehicleKind.vec(by_name[title].extras.axis).normalized()
	dash_extras = by_name.dash_face.extras
	# the tyre and the rim of a wheel are one mesh; a burnt wheel is its rim alone
	for w in WHEELS:
		var hub := VehicleKind.vec(by_name["wheel_" + w].translation)
		for list: Array in [["wheel_", "rim_", "tyre_"], ["bare_", "rim_"]]:
			var from: Array = list.slice(1).map(func(t: String) -> Array: return [_car, by_name[t + w], VehicleKind.vec(by_name[t + w].get("translation", [0, 0, 0]))])
			car_parts[list[0] + w] = _part(from)
			car_parts[list[0] + w].hinge = hub
	_build_glass(by_name)
	load_ms += Time.get_ticks_msec() - began
	return true


## btr.glb came later than the vehicles; until then a BTR has no picture.
func open_btr(file: Glb) -> void:
	var began := Time.get_ticks_msec()
	_btr = file
	for n: Dictionary in _btr.nodes:
		for child: float in n.get("children", []):
			btr_children[_btr.nodes[int(child)].name] = n.name
		if n.has("mesh"):
			var p := _part([[_btr, n, Vector3.ZERO]])
			var at := _btr.transform(n)
			p.hinge = at.origin
			p.basis = at.basis
			btr_parts[n.name] = p
			if is_btr_shell(n.name) or n.name in ["btr_turret", "btr_guns"]:
				btr_skins[n.name] = _skin(p)
	btr_parts[BTR_WHOLE] = _part(_btr.nodes.filter(func(n: Dictionary) -> bool: return n.has("mesh") and is_btr_shell(n.name)).map(
			func(n: Dictionary) -> Array: return [_btr, n, _btr.transform(n)]))
	load_ms += Time.get_ticks_msec() - began


func _skin(p: Part) -> TriangleMesh:
	var faces := PackedVector3Array()
	for i in p.materials.size():
		var title := btr_material_name(p.materials[i])
		if title.ends_with("_paint") or title.ends_with("_parts"):
			var arrays := p.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k: int in arrays[Mesh.ARRAY_INDEX]:
				faces.append(points[k])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


## The hull, the side doors and the hatches of a BTR.
static func is_btr_shell(title: String) -> bool:
	return title == "btr_hull" or title.begins_with("door_") or title.begins_with("hatch_")


static func _primitives(glb: Glb, node: Dictionary) -> Array:
	return glb.doc.meshes[int(node.mesh)].primitives


## `from` = [[file, node, the way of its vertices], …]: one mesh with a surface for each material.
func _part(from: Array) -> Part:
	var out := Part.new()
	var surfaces: Dictionary[int, Array] = {}
	for f: Array in from:
		for p: Dictionary in _primitives(f[0], f[1]):
			var arrays: Array = f[0].arrays(p)
			var place: Transform3D = f[2] if f[2] is Transform3D else Transform3D(Basis.IDENTITY, f[2])
			if place != Transform3D.IDENTITY:
				arrays[Mesh.ARRAY_VERTEX] = place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if place.basis != Basis.IDENTITY:
				arrays[Mesh.ARRAY_NORMAL] = Transform3D(place.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var m := int(p.get("material", -1))
			if surfaces.has(m):
				_join(surfaces[m], arrays)
			else:
				surfaces[m] = arrays
	var maker := ImporterMesh.new()
	for m in surfaces:
		Lit.whiten(surfaces[m])      # the car has no colours in its vertices, the BTR has: one form for both is one pipeline (docs/modules.md, "Rules of the shaders")
		if from[0][0] == _btr and m >= 0 and String(_btr.doc.materials[m].name).contains("glass"):      # the panes of the car have their numbers there
			var none := PackedVector2Array()
			none.resize(surfaces[m][Mesh.ARRAY_VERTEX].size())
			surfaces[m][Mesh.ARRAY_TEX_UV2] = none
		maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, surfaces[m])
		out.materials.append(m)
	maker.generate_lods(25.0, 60.0, [])
	out.mesh = maker.get_mesh()
	return out


static func _join(to: Array, more: Array) -> void:
	var n: int = to[Mesh.ARRAY_VERTEX].size()
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		to[kind].append_array(more[kind])
	if to[Mesh.ARRAY_COLOR] != null:
		to[Mesh.ARRAY_COLOR].append_array(more[Mesh.ARRAY_COLOR])
	var index: PackedInt32Array = more[Mesh.ARRAY_INDEX]
	for i in index.size():
		index[i] += n
	to[Mesh.ARRAY_INDEX].append_array(index)


# all panes are one mesh: one draw call
func _build_glass(by_name: Dictionary[String, Dictionary]) -> void:
	var all := []
	for i in 6:
		var p: Dictionary = _primitives(_car, by_name["glass_%d" % i])[0]
		var arrays := _car.arrays(p)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var faces := PackedVector3Array()
		for k: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(points[k])
		var tri := TriangleMesh.new()
		tri.create_from_faces(faces)
		panes.append(tri)
		var box := AABB(points[0], Vector3.ZERO)
		for q in points:
			box = box.expand(q)
		pane_middle.append(box.get_center())
		var number := PackedVector2Array()
		number.resize(points.size())
		number.fill(Vector2(i, 0))
		arrays[Mesh.ARRAY_TEX_UV2] = number
		if all.is_empty():
			all = arrays
		else:
			var had: PackedVector2Array = all[Mesh.ARRAY_TEX_UV2]
			had.append_array(number)
			_join(all, arrays)
			all[Mesh.ARRAY_TEX_UV2] = had
	var part := Part.new()
	part.mesh = ArrayMesh.new()
	Lit.whiten(all)
	part.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	part.mesh.custom_aabb = part.mesh.get_aabb().grow(1.2)      # an open door
	part.materials = [2]
	car_parts.glass = part


func _index_shell() -> void:
	var seen: Dictionary[Vector3i, int] = {}
	for p in shell:
		var key := Vector3i((p * 5000.0).round())
		if not seen.has(key):
			seen[key] = shell_points.size()
			shell_points.append(p)
		shell_index.append(seen[key])


## The shell for the bullets with these dents, without the doors of the bits `lost`.
func shell_of(dents: Array[Dent], lost: int) -> TriangleMesh:
	var points := Dent.bend_all(dents, shell_points)
	var faces := PackedVector3Array()
	var gone: Array[AABB] = []
	for i in 4:
		if (lost >> i) & 1:
			gone.append(door_boxes[i].grow(0.03))
	for t in range(0, shell_index.size(), 3):
		var a := shell_index[t]
		var b := shell_index[t + 1]
		var c := shell_index[t + 2]
		if gone:
			var middle := (shell_points[a] + shell_points[b] + shell_points[c]) / 3.0
			if absf(middle.x) > 0.5 and gone.any(func(box: AABB) -> bool: return box.has_point(middle)):
				continue
		faces.append(points[a])
		faces.append(points[b])
		faces.append(points[c])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


## The hulls of the armour as triangles.
static func shell_of_hulls(hulls: Array[PackedVector3Array]) -> TriangleMesh:
	var faces := PackedVector3Array()
	for points in hulls:
		faces.append_array(_hull_faces(points))
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


static func _hull_faces(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for plane: Plane in _planes(points):
		var ring: Array[Vector3] = []
		for p in points:
			if absf(plane.distance_to(p)) < 2e-3:
				ring.append(p)
		var middle := Vector3.ZERO
		for p in ring:
			middle += p / ring.size()
		var x := (ring[0] - middle).normalized()
		var y := plane.normal.cross(x)
		ring.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2((a - middle).dot(y), (a - middle).dot(x)) < atan2((b - middle).dot(y), (b - middle).dot(x)))
		for i in range(1, ring.size() - 1):
			out.append_array([ring[0], ring[i], ring[i + 1]])
	return out


## The faces of a convex hull of a few points.
static func _planes(points: PackedVector3Array) -> Array[Plane]:
	var out: Array[Plane] = []
	var n := points.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var plane := Plane(points[i], points[j], points[k])
				if plane.normal.length_squared() < 0.5:
					continue
				var over := 0
				var under := 0
				for p in points:
					var d := plane.distance_to(p)
					over += int(d > 2e-3)
					under += int(d < -2e-3)
				if over > 0 and under > 0:
					continue
				if over > 0:
					plane = -plane
				if not out.any(func(o: Plane) -> bool: return o.normal.dot(plane.normal) > 0.9998 and absf(o.d - plane.d) < 2e-3):
					out.append(plane)
	return out


# ---------------------------------------------------------------- materials

func _shader(flags: Array[String], both := false) -> Shader:
	var head := "shader_type spatial;\nrender_mode specular_occlusion_disabled%s;\n" % (", cull_disabled" if both else "")
	for f in flags:
		head += "#define %s\n" % f
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = head + _code
		_shaders[head] = shader
	return _shaders[head]


func _material(glb: Glb, index: int, flags: Array[String]) -> ShaderMaterial:
	var from := glb.material(index)
	var m := ShaderMaterial.new()
	m.resource_name = from.resource_name
	m.shader = _shader(flags, from.cull_mode == BaseMaterial3D.CULL_DISABLED)
	var c := from.albedo_color.srgb_to_linear()
	m.set_shader_parameter("albedo", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("rough", from.roughness)
	m.set_shader_parameter("metal", from.metallic)
	m.set_shader_parameter("albedo_map", from.albedo_texture)
	m.set_shader_parameter("orm_map", from.roughness_texture)
	if from.normal_enabled:
		m.set_shader_parameter("normal_map", from.normal_texture)
		m.set_shader_parameter("has_normal", true)
	return m


## The materials of car `number`: its dents, lamps and panes are its own. body, wheel (without dents), glass, lamp_front, lamp_rear.
func car_materials(number: int) -> Dictionary[String, ShaderMaterial]:
	var out: Dictionary[String, ShaderMaterial] = {}
	out.body = _material(_car, 0, [])
	if number >= YARD_CARS:
		var c := Color(PAINTS[(number - YARD_CARS) % PAINTS.size()]).srgb_to_linear()
		out.body.set_shader_parameter("painted", true)
		out.body.set_shader_parameter("coat", Vector3(c.r, c.g, c.b))
	out.wheel = _material(_car, 0, [])
	out.glass = _material(_car, 2, ["GLASS"])
	out.glass.set_shader_parameter("alpha", 0.35)
	var hinges := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	for title in DOORS:
		hinges.append(car_parts[title].hinge)
	out.glass.set_shader_parameter("hinges", hinges)
	out.lamp_front = _material(_car, 3, [])
	out.lamp_rear = _material(_car, 4, [])
	return out


## The boxes on the roof of a convoy: painted wood, with the shader of the things of the weapons.
func load_material(color: Color) -> ShaderMaterial:
	var key := "load %s" % color.to_html()
	if not _shared.has(key):
		var paint := StandardMaterial3D.new()
		paint.albedo_color = color
		paint.roughness = 0.85
		_shared[key] = Lit.from(paint)
	return _shared[key]


## Material `index` of the BTR: `burnt` = of a wreck, `own` = not shared (the lamps).
func btr_material(index: int, burnt := false, own := false) -> ShaderMaterial:
	var key := "%d %s" % [index, burnt]
	if not own and _shared.has(key):
		return _shared[key]
	var title: String = _btr.doc.materials[index].name
	var glass := title.contains("glass")
	var flags: Array[String] = []
	if glass:
		flags.append("GLASS")
	var m := _material(_btr, index, flags)
	m.set_shader_parameter("vertex_color", true)
	if glass:
		m.set_shader_parameter("alpha", _btr.material(index).albedo_color.a)
	if burnt:
		m.set_shader_parameter("burnt", 1.0)
		m.set_shader_parameter("burnt_look", Vector3(0.16, 1.0, 0.4))
	if not own:
		_shared[key] = m
	return m


## The enamel of the walls of the cabin.
func btr_enamel() -> ShaderMaterial:
	for i in _btr.doc.materials.size():
		if btr_material_name(i).ends_with("_enamel"):
			return btr_material(i)
	return null


## One material for each shader of a BTR.
func btr_looks() -> Array[Material]:
	var out: Array[Material] = []
	out.assign(_shared.values())
	return out


func btr_material_name(index: int) -> String:
	return _btr.doc.materials[index].name


## The burnt look, the dents and the panes are uniforms of the car.
static func show_dents(m: Dictionary[String, ShaderMaterial], dents: Array[Dent]) -> void:
	var at := PackedVector4Array()
	var way := PackedVector4Array()
	for d in dents:
		at.append(Vector4(d.at.x, d.at.y, d.at.z, d.wide))
		way.append(Vector4(d.way.x, d.way.y, d.way.z, d.speed))
	at.resize(8)
	way.resize(8)
	for title in m:
		if title == "wheel":
			continue
		m[title].set_shader_parameter("dent_at", at)
		m[title].set_shader_parameter("dent_way", way)
		m[title].set_shader_parameter("dent_count", dents.size())
