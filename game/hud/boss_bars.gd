class_name BossBars
extends VBoxContainer
## The living bosses of a wave with their health: a part of the block of the siege and of that of a sector.

const SIDE := Vector2(640, 14)
const SMALL := Vector2(300, 6)      ## in an outer view of a vehicle
const SHUT := Color("8b8b86")       ## nothing hurts it yet

class Row extends Lines:
	var id: Variant
	var want := 0.0
	var part := -1.0                 ## what the bar shows; −1 = nothing yet
	var shut := false
	var small := false
	var title := Glyphs.label("", 32, 800, Glyphs.CREAM, true)
	var bar := Control.new()

	func _init(of: Variant) -> void:
		id = of
		centre = true
		mouse_filter = MOUSE_FILTER_IGNORE
		title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(title)
		bar.size_flags_horizontal = SIZE_SHRINK_CENTER
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.draw.connect(func() -> void: SectorHud.track(bar, bar.custom_minimum_size, part, SHUT if shut else Glyphs.RED))
		add_child(bar)
		resize(false)

	func resize(to_small: bool) -> void:
		small = to_small
		gap = 2 if small else 4
		var px := 20 if small else 32
		title.add_theme_font_size_override("font_size", px)
		title.set_meta("line", px * 1.1)
		bar.custom_minimum_size = SMALL if small else SIDE


func _init() -> void:
	add_theme_constant_override("separation", 8)
	mouse_filter = MOUSE_FILTER_IGNORE


## `list` = [{id, name, hp, max, shut}], each frame. A row stays with its boss: when another one dies, its bar does not move.
func show_list(list: Array, small := false) -> void:
	for i in range(get_child_count() - 1, -1, -1):
		var row: Row = get_child(i)
		if not list.any(func(b: Dictionary) -> bool: return b.get("id", b.name) == row.id):
			remove_child(row)
			row.queue_free()
	for i in list.size():
		var b: Dictionary = list[i]
		var row := _row(b.get("id", b.name))
		if row.get_index() != i:
			move_child(row, i)
		if row.title.text != b.name:
			row.title.text = b.name
		if row.small != small:
			row.resize(small)
		row.want = float(b.hp) / b.max
		if row.part < 0.0:
			row.part = row.want
			row.bar.queue_redraw()
		if row.shut != b.get("shut", false):
			row.shut = not row.shut
			row.bar.queue_redraw()


func _row(id: Variant) -> Row:
	for row: Row in get_children():
		if row.id == id:
			return row
	var row := Row.new(id)
	add_child(row)
	return row


## A bar goes to its new length in a quarter of a second.
func _process(delta: float) -> void:
	for row: Row in get_children():
		if row.part != row.want:
			row.part = row.want if absf(row.want - row.part) < 0.002 else lerpf(row.part, row.want, 1.0 - exp(-14.0 * delta))
			row.bar.queue_redraw()
