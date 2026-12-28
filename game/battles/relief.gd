class_name BattleRelief
extends RefCounted
## The heights of the whole map in squares of 8 m, with the far houses on them: what hides a battle that is farther away than the camera
## sees. The file is that of the world map (web/src/mapWorker.js).

const DATUM := 114.4               ## m over the sea = the height 0 of the game
const CLEAR := 12.0                ## m round the two ends that hide nothing
const IN_FRAME := 400              ## houses

var _x := 0.0
var _z := 0.0
var _cell := 8.0
var _nx := 0
var _nz := 0
var _heights: PackedByteArray      ## int16, 0.1 m over the sea, after 10 bytes
var _roofs: Dictionary[int, float] = {}


func _init(bytes: PackedByteArray) -> void:
	if bytes.size() < 10:
		return
	_x = bytes.decode_s16(0)
	_z = bytes.decode_s16(2)
	_cell = bytes.decode_s16(4)
	_nx = bytes.decode_s16(6)
	_nz = bytes.decode_s16(8)
	_heights = bytes


## Puts the houses of town_meta.json on the ground.
func add_houses(tree: SceneTree, houses: Array) -> void:
	for i in houses.size():
		if i % IN_FRAME == IN_FRAME - 1:
			await tree.process_frame
		var one: Dictionary = houses[i]
		if one.get("gone", false) or not one.get("y") is Array:
			continue
		var half := float(one.r) * 0.6
		for k in range(floori((one.c[1] - half - _z) / _cell + 0.5), floori((one.c[1] + half - _z) / _cell + 0.5) + 1):
			for j in range(floori((one.c[0] - half - _x) / _cell + 0.5), floori((one.c[0] + half - _x) / _cell + 0.5) + 1):
				_roofs[k * _nx + j] = maxf(_roofs.get(k * _nx + j, -INF), one.y[1])


## A house of the site, `height` m over the ground: it is not in the list of the town.
func add_ring(ring: Array, height: float) -> void:
	var flat := PackedVector2Array(ring.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1])))
	var box := Rect2(flat[0], Vector2.ZERO)
	for p in flat:
		box = box.expand(p)
	for k in range(floori((box.position.y - _z) / _cell), ceili((box.end.y - _z) / _cell) + 1):
		for j in range(floori((box.position.x - _x) / _cell), ceili((box.end.x - _x) / _cell) + 1):
			var p := Vector2(_x + j * _cell, _z + k * _cell)
			if Geometry2D.is_point_in_polygon(p, flat):
				_roofs[k * _nx + j] = maxf(_roofs.get(k * _nx + j, -INF), at(p.x, p.y) + height)


## The ground; NAN outside the map.
func at(x: float, z: float) -> float:
	var j := roundi((x - _x) / _cell)
	var k := roundi((z - _z) / _cell)
	if j < 0 or k < 0 or j >= _nx or k >= _nz:
		return NAN
	return _heights.decode_s16(10 + 2 * (k * _nx + j)) / 10.0 - DATUM


func _top(x: float, z: float) -> float:
	return maxf(at(x, z), _roofs.get(roundi((z - _z) / _cell) * _nx + roundi((x - _x) / _cell), -INF))


## The lowest height at `to` that the eye sees over all between, −INF = nothing is between.
func hidden_below(eye: Vector3, to: Vector3) -> float:
	var way := Vector2(to.x - eye.x, to.z - eye.z)
	var far := way.length()
	var steepest := -INF
	var d := CLEAR
	while d < far - CLEAR:
		var y := _top(eye.x + way.x * d / far, eye.z + way.y * d / far)
		if not is_nan(y):
			steepest = maxf(steepest, (y - eye.y) / d)
		d += _cell
	return eye.y + steepest * far
