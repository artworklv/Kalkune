class_name TyreMarks
extends Node3D
## The marks of the tyres on the ground (tracks.js). One mesh for all vehicles: a ring of quads, the oldest is used again. A
## mark is rubber on a hard ground (a wheel that brakes hard, slides sideways, is locked by the handbrake or spins at the start),
## a print in soft ground (each wheel that rolls), and the earth that a wheel carries from there onto the road.

const QUADS := 8192
const BLOCK := 128                    ## quads of one surface: only the blocks that changed go to the graphics memory
const STEP := 0.22                    ## m of one quad; shorter where the wheel turns
const LIFE := 180.0                   ## s
const FADE := 40.0
const LIFT := 0.006                   ## m over the ground
const EARTH_WAY := 28.0               ## m on a hard ground until a wheel has lost its earth
const SOFT: Array[String] = ["grass"]
const NO_MARK: Array[String] = ["tile", "metal", "soft"]      ## floors of rooms: a car leaves no print there
const RUBBER := Color(0.012, 0.012, 0.013)
const EARTH := Color(0.055, 0.038, 0.023)

## The memory of one wheel.
class Wheel:
	var at := Vector3.INF
	var way := Vector3.ZERO
	var ends := false                 ## the last point is the end of a mark …
	var left: Vector3                 ## … with these edges
	var right: Vector3
	var color: Color
	var normal: Vector3
	var run := 0.0                    ## m
	var earth := 0.0                  ## 0..1: the earth on the tyre

var world: World
var water_over := Callable()
var _pos: Array[PackedVector3Array] = []
var _nor: Array[PackedVector3Array] = []
var _uv: Array[PackedVector2Array] = []
var _col: Array[PackedColorArray] = []
var _born: Array[PackedVector2Array] = []
var _index := PackedInt32Array()
var _parts: Array[MeshInstance3D] = []
var _dirty: Dictionary[int, bool] = {}
var _next := 0
var _time := 0.0
var _last: Array[float] = []          ## when the newest quad of a block was made
var _material := ShaderMaterial.new()


func _init(game: World, water: Callable) -> void:
	world = game
	water_over = water
	name = "tyre_marks"
	for q in BLOCK:
		_index.append_array([4 * q, 4 * q + 1, 4 * q + 2, 4 * q + 2, 4 * q + 1, 4 * q + 3])
	_material.shader = load("res://vehicles/tyre_marks.gdshader")
	_material.set_shader_parameter("tread", _tread())
	_material.set_shader_parameter("life", Vector2(LIFE, FADE))
	_material.render_priority = 1


## How strong the mark of a wheel is, 0..1: x = rubber, y = earth. `speed` = m/s over the ground, `side` = across the wheel,
## `brake` = m/s² of a vehicle that gets slower with the brake on.
static func mark_of(surface: String, speed: float, side: float, brake: float, locked: bool, spins: bool, flat: bool, earth: float, wet: float) -> Vector2:
	if surface in NO_MARK:
		return Vector2.ZERO
	var slide := smoothstep(1.2, 4.0, absf(side))
	if speed > 1.0:
		slide = maxf(maxf(slide, 0.9 * smoothstep(5.0, 8.5, brake)), smoothstep(1.0, 4.0, speed) if locked else 0.0)
	if spins:
		slide = maxf(slide, 0.8)
	if surface in SOFT:
		return Vector2(0.0, 0.35 + 0.65 * slide if speed > 0.3 or spins else 0.0)
	if flat and speed > 0.5:
		slide = maxf(slide, 0.3)
	return Vector2(slide * (1.0 - 0.55 * wet), 0.55 * earth if speed > 0.3 else 0.0)


# the tread: 4 ribs with cross grooves, uneven along the way; only its alpha counts
static func _tread() -> ImageTexture:
	var image := Image.create_empty(32, 128, true, Image.FORMAT_L8)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for y in 128:
		var row := random.randf_range(0.75, 1.0)
		for x in 32:
			var u := (x + 0.5) / 32.0
			var groove := 0.45 if absf(u - 0.25) < 0.03 or absf(u - 0.5) < 0.03 or absf(u - 0.75) < 0.03 else 1.0
			var lug := 0.7 if (y + (x if u < 0.5 else 32 - x)) % 16 < 3 else 1.0
			var a := minf(1.0, minf(u, 1.0 - u) * 32.0 / 2.5) * groove * lug * row * random.randf_range(0.8, 1.0)
			image.set_pixel(x, y, Color(a, a, a))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## One wheel in one frame: `hub` = its middle, `way` = the way it moves (unit).
func roll(w: Wheel, hub: Vector3, way: Vector3, speed: float, side: float, brake: float, locked: bool, spins: bool, flat: bool, wet: float, radius: float, width: float) -> void:
	if speed < 0.3 and not spins:
		w.ends = false
		return
	var gone := 0.0
	if w.at != Vector3.INF:
		gone = w.at.distance_to(hub)
		if gone < STEP and not (gone > 0.08 and way.dot(w.way) < 0.985):
			return
		if gone > 2.5:                    # it was put at another place
			w.ends = false
			gone = 0.0
	w.at = hub
	w.way = way
	w.run += gone
	var hit := world.ray(hub, hub + Vector3(0, -radius - 0.12, 0), Site.LAYER_WORLD)
	if hit.is_empty() or hit.normal.y < 0.6:      # in the air
		w.ends = false
		return
	var surface: String = hit.surface
	var ground: Vector3 = hit.position
	if water_over.call(ground) > 0.03:
		w.ends = false
		w.earth = 0.0
		return
	w.earth = minf(1.0, w.earth + gone / 3.0) if surface in SOFT else maxf(0.0, w.earth - gone / EARTH_WAY)
	var m := mark_of(surface, speed, side, brake, locked, spins, flat, w.earth, wet)
	var alpha := 1.0 - (1.0 - 0.95 * m.x) * (1.0 - 0.7 * m.y)
	if alpha < 0.03:
		w.ends = false
		return
	var normal: Vector3 = hit.normal
	var across := way.cross(normal).normalized() * width / 2.0
	ground += normal * LIFT
	var color := RUBBER.lerp(EARTH, m.y * 0.7 / (m.x * 0.95 + m.y * 0.7))
	color.a = alpha if w.ends else 0.0            # a mark begins thin
	var left := ground - across
	var right := ground + across
	if w.ends:
		_quad(w, left, right, normal, color)
	w.ends = true
	w.left = left
	w.right = right
	w.normal = normal
	w.color = color


func _quad(w: Wheel, left: Vector3, right: Vector3, normal: Vector3, color: Color) -> void:
	var b := _next / BLOCK
	var q := 4 * (_next % BLOCK)
	_next = (_next + 1) % QUADS
	if b == _parts.size():
		_add_block()
	var v := w.run / 0.6
	var before := (w.run - w.right.distance_to(right)) / 0.6
	for i in 4:
		_pos[b][q + i] = [w.left, w.right, left, right][i]
		_nor[b][q + i] = w.normal if i < 2 else normal
		_uv[b][q + i] = Vector2(i % 2, before if i < 2 else v)
		_col[b][q + i] = w.color if i < 2 else color
		_born[b][q + i] = Vector2(_time, 0)
	_last[b] = _time
	_dirty[b] = true


func _add_block() -> void:
	var node := MeshInstance3D.new()
	node.mesh = ArrayMesh.new()
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_parts.append(node)
	_last.append(0.0)
	var n := 4 * BLOCK
	for list: Array in [[_pos, PackedVector3Array()], [_nor, PackedVector3Array()], [_uv, PackedVector2Array()], [_col, PackedColorArray()], [_born, PackedVector2Array()]]:
		list[1].resize(n)
		list[0].append(list[1])


## The ground in the circle is gone (a crater): its marks too.
func cut(at: Vector3, radius: float) -> void:
	for b in _parts.size():
		for q in BLOCK:
			var p := _pos[b][4 * q]
			if Vector2(p.x - at.x, p.z - at.z).length() <= radius and p != Vector3.ZERO:
				for i in 4:
					_pos[b][4 * q + i] = Vector3.ZERO
				_dirty[b] = true


func clear() -> void:
	for b in _parts.size():
		_pos[b].fill(Vector3.ZERO)
		_dirty[b] = true
	_next = 0


## Once a frame, after all wheels.
func update(dt: float) -> void:
	_time += dt
	_material.set_shader_parameter("clock", _time)
	for b: int in _dirty:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _pos[b]
		arrays[Mesh.ARRAY_NORMAL] = _nor[b]
		arrays[Mesh.ARRAY_TEX_UV] = _uv[b]
		arrays[Mesh.ARRAY_TEX_UV2] = _born[b]
		arrays[Mesh.ARRAY_COLOR] = _col[b]
		arrays[Mesh.ARRAY_INDEX] = _index
		var mesh_: ArrayMesh = _parts[b].mesh
		mesh_.clear_surfaces()
		mesh_.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_dirty.clear()
	for b in _parts.size():
		_parts[b].visible = _time - _last[b] < LIFE


func material() -> ShaderMaterial:
	return _material


## How many quads of marks there are, for the tests.
func count() -> int:
	var n := 0
	for list in _pos:
		for q in BLOCK:
			n += int(list[4 * q] != Vector3.ZERO)
	return n
