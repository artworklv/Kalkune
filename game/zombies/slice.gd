class_name Slice
extends RefCounted
## The cut core (#259): a plane goes through a body that stands as it is now, and what hangs together on each side is a piece. The body
## is its capsules (`ZombieBody.parts`); the graphics card cuts the skin at the same plane (body.gdshader), so no mesh is made. A piece
## can be cut again. All places are in the space of the body, in the pose of its death.

const PLANES := 4                 ## of one piece
const LEAST := 0.02               ## part of a capsule: less is nothing
const OWN := 0.12                 ## … with less it is no piece of its own
const STEPS := 6                  ## places along a capsule
const LINK := 0.5                 ## radii: a joint so far behind the plane still holds

## The piece on one side.
class Piece:
	var side: float               ## 1 = where the normal of the plane points to
	var ends: Dictionary[String, PackedVector3Array] = {}      ## its parts: what is left of each capsule
	var radius: Dictionary[String, float] = {}
	var size := 0.0               ## litres


## The part of a round of the radius `r` that lies before a plane, `d` = the way of its middle to the plane.
static func share(d: float, r: float) -> float:
	return clampf(0.5 + 0.5 * d / r, 0.0, 1.0)


## `ends`, `radius` = the capsules by their part; `joints` = [parent, child, place]. A plane that leaves all on one side gives one piece.
static func cut(ends: Dictionary[String, PackedVector3Array], radius: Dictionary[String, float], joints: Array[Array], plane: Plane) -> Array[Piece]:
	var out: Array[Piece] = []
	for side: float in [1.0, -1.0]:
		var left: Dictionary[String, PackedVector3Array] = {}
		var thick: Dictionary[String, float] = {}
		var shares: Dictionary[String, float] = {}
		for part in ends:
			var r := radius[part]
			var sum := 0.0
			var most := 0.0
			var first := INF
			var last := 0.0
			for i in STEPS + 1:
				var k := i / float(STEPS)
				var s := share(side * plane.distance_to(ends[part][0].lerp(ends[part][1], k)), r)
				sum += s / (STEPS + 1)
				most = maxf(most, s)
				if s > 0.1:
					first = minf(first, k)
					last = k
			if sum < LEAST or first == INF:
				continue
			# the middle of what is left lies away from the plane
			var aside := plane.normal * side * r * (1.0 - most) * 0.6
			left[part] = PackedVector3Array([ends[part][0].lerp(ends[part][1], first) + aside, ends[part][0].lerp(ends[part][1], last) + aside])
			thick[part] = r * (0.4 + 0.6 * most)
			shares[part] = sum
		out.append_array(_groups(left, thick, shares, joints, plane, side))
	return out


static func _groups(left: Dictionary[String, PackedVector3Array], thick: Dictionary[String, float], shares: Dictionary[String, float], joints: Array[Array], plane: Plane, side: float) -> Array[Piece]:
	var group: Dictionary[String, String] = {}
	for part in left:
		group[part] = part
	for j in joints:
		if left.has(j[0]) and left.has(j[1]) and side * plane.distance_to(j[2]) > -LINK * thick[j[1]]:
			_join(group, j[0], j[1])
	# a sliver goes with its neighbour
	for j in joints:
		if left.has(j[0]) and left.has(j[1]) and group[j[0]] != group[j[1]]:
			for k in 2:
				if _sum(group, shares, group[j[k]]) < OWN:
					_join(group, j[1 - k], j[k])
					break
	var out: Array[Piece] = []
	for title: String in group.values():
		if out.any(func(p: Piece) -> bool: return p.ends.has(title)) or _sum(group, shares, title) < OWN:
			continue
		var p := Piece.new()
		p.side = side
		for part in left:
			if group[part] == title:
				p.ends[part] = left[part]
				p.radius[part] = thick[part]
				p.size += PI * thick[part] ** 2 * (left[part][0].distance_to(left[part][1]) + 1.33 * thick[part]) * 1000.0
		out.append(p)
	return out


static func _join(group: Dictionary[String, String], a: String, b: String) -> void:
	var old := group[b]
	for part in group:
		if group[part] == old:
			group[part] = group[a]


static func _sum(group: Dictionary[String, String], shares: Dictionary[String, float], title: String) -> float:
	var out := 0.0
	for part in group:
		if group[part] == title:
			out += shares[part]
	return out


## For each part the part of the piece that carries it: itself, or the nearest one that is there.
static func carriers(parts: Array, joints: Array[Array], there: Array) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for part: String in there:
		out[part] = part
	for step in parts.size():
		var more: Dictionary[String, String] = {}
		for j in joints:
			for k in 2:
				if out.has(j[k]) and not out.has(j[1 - k]):
					more[j[1 - k]] = out[j[k]]
		out.merge(more)
	return out
