class_name Lines
extends Container
## A column whose rows have the height of their meta `line`; a row without it has its own height. A label is higher than its
## font size, and the pages and the HUD count with the size.

var gap := 0.0
var centre := false


## `n` as one row of the height `line`.
static func one(n: Control, line: float) -> Lines:
	var box := Lines.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	n.set_meta("line", line)
	box.add_child(n)
	return box


func _height(n: Control) -> float:
	return n.get_meta("line", n.get_combined_minimum_size().y)


func _shown() -> Array[Control]:
	var out: Array[Control] = []
	for n in get_children():
		if n is Control and n.visible:
			out.append(n)
	return out


func _get_minimum_size() -> Vector2:
	var out := Vector2(0, -gap)
	for n in _shown():
		out.x = maxf(out.x, n.get_combined_minimum_size().x)
		out.y += _height(n) + gap
	return out.max(Vector2.ZERO)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var y := 0.0
	for n in _shown():
		var line := _height(n)
		n.size = n.get_combined_minimum_size()
		n.position = Vector2((size.x - n.size.x) / 2.0 if centre else 0.0, y + (line - n.size.y) / 2.0)
		y += line + gap
