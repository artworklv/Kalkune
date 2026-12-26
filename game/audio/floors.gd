class_name Floors
extends RefCounted
## The finishes of the floors of the site (parquet, linoleum, tile, grating): they are not in the collision, the steps
## need them. web/src/site.js gives the triangles that look up.

const CELL := 2.0
const ROW := 10             ## floats of a triangle: 3 points, the number of its surface class

var _tris: PackedFloat32Array
var _classes: Array
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


static func open(pack: Pack) -> Floors:
	var out := Floors.new()
	out._classes = pack.doc.classes
	out._tris = pack.floats(pack.doc.floors)
	var t := out._tris
	for i in range(0, t.size(), ROW):
		var x0 := minf(t[i], minf(t[i + 3], t[i + 6]))
		var x1 := maxf(t[i], maxf(t[i + 3], t[i + 6]))
		var z0 := minf(t[i + 2], minf(t[i + 5], t[i + 8]))
		var z1 := maxf(t[i + 2], maxf(t[i + 5], t[i + 8]))
		for cx in range(floori(x0 / CELL), floori(x1 / CELL) + 1):
			for cz in range(floori(z0 / CELL), floori(z1 / CELL) + 1):
				var key := Vector2i(cx, cz)
				if not out._cells.has(key):
					out._cells[key] = PackedInt32Array()
				out._cells[key].append(i)
	return out


func size() -> int:
	return _tris.size() / ROW


## The surface class of the finish under the feet, "" = none.
func at(feet: Vector3) -> String:
	var t := _tris
	var p := Vector2(feet.x + 0.0007, feet.z + 0.0003)      # a point on the seam of two triangles is in none of them
	for i in _cells.get(Vector2i(floori(feet.x / CELL), floori(feet.z / CELL)), PackedInt32Array()):
		if absf(feet.y - (t[i + 1] + t[i + 4] + t[i + 7]) / 3.0) > 0.25:
			continue
		if Geometry2D.point_is_inside_triangle(p, Vector2(t[i], t[i + 2]), Vector2(t[i + 3], t[i + 5]), Vector2(t[i + 6], t[i + 8])):
			return _classes[int(t[i + 9])]
	return ""
