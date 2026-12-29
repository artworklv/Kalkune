class_name PortFrame
extends MeshInstance3D
## A firing port of the BTR as the shooter sees it from inside: the wall, the ring, the ball and the glass over the gun in it. A
## child of the camera, which stands in the opening. Its material is the enamel of the cabin, so it adds no program.

const AWAY := 0.40                       ## m before the eye
const HALF := Vector2(0.33, 0.20)        ## m: the opening …
const LOW := -0.17                       ## … its flat lower edge
const BALL := 0.40                       ## m: the radius of the ball, of the ring round it
const RING := 0.46
const STEPS := 48
const WALL := Color(0.150, 0.165, 0.137)            ## the colours of the build (linear), in the dark of the cabin
const STEEL := Color(0.071, 0.083, 0.063)
const OCHRE := Color(0.107, 0.076, 0.026)
const TILE := 1.1                        ## m of one repeat of the enamel
const DRIFT := 0.05                      ## m for each rad: the wall stays behind when the gun turns


func _init(models: VehicleModels) -> void:
	mesh = _build()
	set_surface_override_material(0, models.btr_enamel())
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


## `off` = the look against the middle of the angle (yaw, pitch).
func turn(off: Vector2) -> void:
	position = Vector3(off.x, -off.y, 0) * DRIFT


# the half-moon of the glass with the notch of the gun: round above, flat below
static func _opening(a: float) -> Vector2:
	var p := Vector2(HALF.x * cos(a), HALF.y * 1.15 * sin(a))
	p.y = maxf(p.y, LOW)
	return p


static func _build() -> ArrayMesh:
	var rows: Array[Array] = [[], [], [], [], [], []]
	for i in STEPS:
		var a := TAU * i / STEPS
		var hole := _opening(a)
		var way := Vector2(cos(a), sin(a))
		rows[0].append(Vector3(hole.x, hole.y, -AWAY - 0.05))
		rows[1].append(Vector3(hole.x * 1.03, hole.y * 1.03, -AWAY))
		rows[2].append(Vector3(way.x * BALL, way.y * BALL, -AWAY - 0.03))
		rows[3].append(Vector3(way.x * BALL * 1.02, way.y * BALL * 1.02, -AWAY + 0.03))
		rows[4].append(Vector3(way.x * RING, way.y * RING, -AWAY + 0.02))
		rows[5].append(Vector3(way.x * 1.6, way.y * 1.6, -AWAY))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for k in 5:
		var color: Color = [STEEL, OCHRE, STEEL, STEEL, WALL][k]
		for i in STEPS:
			var j := (i + 1) % STEPS
			var quad: Array[Vector3] = [rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]]
			var n := (quad[2] - quad[0]).cross(quad[1] - quad[3]).normalized()
			n = n if n.z > 0.0 or (k == 0 and n.dot(Vector3(quad[0].x, quad[0].y, 0)) < 0.0) else -n
			var at := points.size()
			for p in quad:
				points.append(p)
				normals.append(n)
				uvs.append(Vector2(p.x, p.y) / TILE)
				colors.append(color)
			index.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
	# the front of a triangle is clockwise
	for t in range(0, index.size(), 3):
		var a := points[index[t]]
		if (points[index[t + 1]] - a).cross(points[index[t + 2]] - a).dot(normals[index[t]]) > 0.0:
			var b := index[t + 1]
			index[t + 1] = index[t + 2]
			index[t + 2] = b
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
