class_name GuideCard
extends PanelContainer
## One card of the guide at the side of the game: a picture, the key, a few words. The HUD holds it. It never takes the mouse, and it looks for
## a place that the HUD leaves free; without one it does not show.

const WIDE := 360.0               ## px of the picture; its pixels are 3 x 3
const HIGH := 204.0
const RIM := 50.0                 ## px to the edge of the view, as the other parts
const GAP := 14.0
const TOP := 352.0                ## px: over it are the minimap and the money that comes for a moment
const LEFT_TOP := 262.0           ## … and at the left the news
const FOOT := 296.0               ## … and at the bottom the gun and the grenades
const LEFT_FOOT := 40.0           ## … at the left is the health, and that shows all the time
const SIDE := 0.40                ## part of the view that one side has: the middle stays free
const LARGE := 1.3                ## a card that saves the life
const SIZES: Array[float] = [1.0, 0.88, 0.76, 0.64, 0.52]
const FADE := 0.22                ## s
const DONE := 0.7                 ## s: the hook of a learned thing

var id := ""                      ## the card that shows, "" = none
var still := false                ## no motion
var fits := true                  ## it has a place now

var _wants := ""
var _done := 0.0
var _zoom := 1.0
var _picture: TextureRect
var _hook: Pict
var _slide := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var box := Stage.flat(Color(StartPage.NIGHT, 0.9), Color(Glyphs.BRASS, 0.55), 3, 4)
	box.set_content_margin_all(3)
	add_theme_stylebox_override("panel", box)
	visible = false
	modulate.a = 0.0
	if OS.has_feature("web"):
		still = bool(JavaScriptBridge.eval("matchMedia('(prefers-reduced-motion: reduce)').matches", true))


## Shows card `card`; "" = it goes, `learned` = with a hook, because he did it.
func show_card(card: String, learned := false) -> void:
	if card == "":
		_done = DONE if learned and id else 0.0
		if _hook:
			_hook.visible = learned
	else:
		_done = 0.0
		if card != id:
			_fill(card)
			modulate.a = 0.0
	_wants = card


## Another language or other keys.
func again() -> void:
	if id:
		_fill(id)


func _fill(card: String) -> void:
	for n in get_children():
		remove_child(n)
		n.queue_free()
	id = card
	var all := PeopleUi.column(0)
	add_child(all)
	_picture = Guide.image_rect(card, Vector2(WIDE, HIGH))
	all.add_child(_picture)
	_hook = Glyphs.icon("check", 96, "", true)
	_hook.tint = Color("8fdc8f")
	_hook.visible = false
	_picture.add_child(_hook)
	_hook.position = (Vector2(WIDE, HIGH) - _hook.size) / 2.0
	var rim := MarginContainer.new()
	rim.mouse_filter = MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		rim.add_theme_constant_override("margin_" + side, 12)
	rim.add_theme_constant_override("margin_top", 9)
	rim.add_theme_constant_override("margin_bottom", 7)
	all.add_child(rim)
	var texts := PeopleUi.column(5)
	rim.add_child(texts)
	var life: bool = Guide.CARDS[card].get("life", false)
	var head := PeopleUi.row(6)
	var caps := Guide.keycaps(card, 32 if life else 25)
	var room := WIDE - 24.0 - 8.0
	for n in caps:
		head.add_child(n)
		room -= n.get_combined_minimum_size().x + 6.0
	texts.add_child(head)
	var title := PeopleUi.bold(PeopleUi.label(Guide.title(card), 30, 800, Glyphs.CREAM))
	# a long title stands over the keys
	if title.get_combined_minimum_size().x > room:
		title.free()
		title = PeopleUi.bold(PeopleUi.lines(Guide.title(card), 30, WIDE - 24.0, Glyphs.CREAM))
		texts.add_child(title)
		texts.move_child(title, 0)
	else:
		head.add_child(title)
	title.add_theme_constant_override("line_spacing", -4)
	texts.add_child(PeopleUi.lines(Guide.words(card), 23, WIDE - 24.0, PeopleUi.TEXT))
	if not life:
		var foot := PeopleUi.row(8)
		foot.modulate.a = 0.75
		foot.add_child(Glyphs.keycap(Binds.action_label(&"hints_off"), 16, Glyphs.CREAM))
		foot.add_child(PeopleUi.label(I18n.text("guide.never"), 19, 600, Glyphs.CREAM))
		texts.add_child(foot)
	reset_size()


## A place for a box of `side` px beside the middle of `view`, away from `parts`. `z` = the scale of the HUD. Returns the place and in `size.x`
## the scale of the card; `size` = 0: there is none.
static func place(side: Vector2, view: Vector2, parts: Array[Rect2], z: float, large := false) -> Rect2:
	var sizes := SIZES.duplicate()
	if large:
		sizes.push_front(LARGE)
	for k: float in sizes:
		var s := side * k * z
		if s.x + RIM * z > view.x * SIDE:
			continue
		for right: bool in [true, false]:
			var x := view.x - RIM * z - s.x if right else RIM * z
			var from := (TOP if right else LEFT_TOP) * z
			var y := _free(Rect2(x, 0, s.x, s.y), from, view.y - (FOOT if right else LEFT_FOOT) * z, parts, view.y * 0.5)
			if not is_nan(y):
				return Rect2(x, y, k, k)
	return Rect2()


## The height nearest to the middle where `box` meets no part, NAN = none.
static func _free(box: Rect2, from: float, to: float, parts: Array[Rect2], middle: float) -> float:
	var tries: Array[float] = [middle - box.size.y / 2.0, from, to - box.size.y]
	var near: Array[Rect2] = []
	for p in parts:
		if p.has_area() and p.position.x < box.end.x + GAP and p.end.x > box.position.x - GAP:
			near.append(p)
			tries.append(p.position.y - GAP - box.size.y)
			tries.append(p.end.y + GAP)
	var best := NAN
	for y in tries:
		y = clampf(y, from, maxf(from, to - box.size.y))
		if y + box.size.y > to + 0.5 or not is_nan(best) and absf(y + box.size.y / 2.0 - middle) >= absf(best + box.size.y / 2.0 - middle):
			continue
		var here := Rect2(box.position.x, y, box.size.x, box.size.y)
		if not near.any(func(p: Rect2) -> bool: return p.intersects(here)):
			best = y
	return best


## Each frame: `parts` = what the HUD shows now, `shows` = nothing lies over the game.
func step(delta: float, view: Vector2, parts: Array[Rect2], z: float, shows: bool) -> void:
	if id == "":
		return
	_done = maxf(0.0, _done - delta)
	var stays := _wants != "" or _done > 0.0
	modulate.a = move_toward(modulate.a, 1.0 if stays else 0.0, delta / FADE)
	if modulate.a <= 0.0 and not stays:
		id = ""
		visible = false
		return
	_zoom = z
	size = get_combined_minimum_size()
	var at := Rect2(position - Vector2(_slide, 0), size * scale)
	var there := visible and not parts.any(func(p: Rect2) -> bool: return p.intersects(at)) and at.end.y <= view.y - (FOOT if at.position.x > view.x / 2.0 else LEFT_FOOT) * z + 0.5 and at.position.x >= 0.0 and at.end.x <= view.x
	if not there or not is_equal_approx(get_meta("view", Vector2.ZERO).x, view.x) or get_meta("z", 0.0) != z or get_meta("side", Vector2.ZERO) != size:
		var found := place(size, view, parts, z, Guide.CARDS[id].get("life", false))
		fits = found.size.x > 0.0
		if fits:
			at = found
			scale = Vector2.ONE * found.size.x * z
			set_meta("view", view)
			set_meta("z", z)
			set_meta("side", size)
	visible = shows and fits
	_slide = 0.0 if still or Options.opts.still or not stays else 26.0 * (1.0 - smoothstep(0.0, 1.0, modulate.a)) * z * (1.0 if at.position.x > view.x / 2.0 else -1.0)
	if fits:
		position = at.position + Vector2(_slide, 0)
