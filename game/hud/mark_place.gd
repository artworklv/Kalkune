class_name MarkPlace
extends RefCounted
## A free place for a mark of a goal: the health, the ammunition, the map and the lists of the HUD stay readable.

const GAP := 6.0             ## px between a mark and a part of the HUD
const TURNS := 5


## The middle of the mark near `at`. `box` = the mark with its text round (0, 0); `parts` = the parts of the HUD; all in a picture of the size `view`.
static func clear_of(at: Vector2, box: Rect2, parts: Array[Rect2], view: Vector2) -> Vector2:
	var room := Rect2(-box.position, view - box.size)       # where the middle can be
	var out := at.clamp(room.position, room.end)
	var blocked := _blocks(out, box, parts)
	for i in TURNS:
		if blocked.size == Vector2.ZERO:
			return out
		# the nearest way out of this part, best one that leads into no other part
		var best := out
		var least := INF
		for way: Vector2 in [Vector2(blocked.position.x - box.end.x, out.y), Vector2(blocked.end.x - box.position.x, out.y), Vector2(out.x, blocked.position.y - box.end.y), Vector2(out.x, blocked.end.y - box.position.y)]:
			if way != way.clamp(room.position, room.end):
				continue
			var cost := way.distance_to(at) + (0.0 if _blocks(way, box, parts).size == Vector2.ZERO else view.length())
			if cost < least:
				least = cost
				best = way
		if best == out:
			return out
		out = best
		blocked = _blocks(out, box, parts)
	return out


## The first part, with the gap round it, that the mark at `at` covers; an empty one = none.
static func _blocks(at: Vector2, box: Rect2, parts: Array[Rect2]) -> Rect2:
	var own := Rect2(at + box.position, box.size).grow(-0.01)
	for part in parts:
		var wide := part.grow(GAP)
		if part.size.x > 0.0 and part.size.y > 0.0 and wide.intersects(own):
			return wide
	return Rect2()
