class_name BossBars
extends VBoxContainer
## The living bosses of a wave with their health: a part of the block of the siege and of that of a sector.

const SIDE := Vector2(640, 14)

var _want: Array[float] = []
var _part: Array[float] = []


func _init() -> void:
	add_theme_constant_override("separation", 8)
	mouse_filter = MOUSE_FILTER_IGNORE


## `list` = [{name, hp, max}], each frame.
func show_list(list: Array) -> void:
	while get_child_count() < list.size():
		var row := Lines.new()
		row.gap = 4
		row.centre = true
		row.mouse_filter = MOUSE_FILTER_IGNORE
		var title := Glyphs.label("", 32, 800, Glyphs.CREAM, true)
		title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.set_meta("line", 32 * 1.1)
		row.add_child(title)
		var i := get_child_count()
		var bar := Control.new()
		bar.custom_minimum_size = SIDE
		bar.size_flags_horizontal = SIZE_SHRINK_CENTER
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.draw.connect(func() -> void: SectorHud.track(bar, SIDE, _part[i], Glyphs.RED))
		row.add_child(bar)
		_want.append(0.0)
		_part.append(0.0)
		add_child(row)
	for i in get_child_count():
		var row := get_child(i) as Control
		row.visible = i < list.size()
		if row.visible:
			(row.get_child(0) as Label).text = list[i].name
			_want[i] = float(list[i].hp) / list[i].max


## A bar goes to its new length in a quarter of a second.
func _process(delta: float) -> void:
	for i in _want.size():
		if _part[i] != _want[i]:
			_part[i] = _want[i] if absf(_want[i] - _part[i]) < 0.002 else lerpf(_part[i], _want[i], 1.0 - exp(-14.0 * delta))
			get_child(i).get_child(1).queue_redraw()
