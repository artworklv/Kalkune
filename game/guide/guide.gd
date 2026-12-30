class_name Guide
extends RefCounted
## The cards that show a new player what he can do (#225): their keys, when they may come, and their pictures. FirstSteps decides which one
## shows, GuideWatch knows when it is useful and when it is learned, GuideCard draws it, GuidePage is the list of all in the menu.

const FILE := "guide.webp"        ## 5 x 4 pictures in the order of CARDS; the page loads it when the first card is due
const CELL := Vector2i(120, 68)   ## real pixels, as large as those of the first page
const COLUMNS := 5
const SHARP := 4
const AGAIN := 30000              ## ms after a fault of the network

## keys: actions, a key that nobody can change (`Binds.FIXED`) or a pictogram as a String. basic: a player who is not new knows it. calm: only
## without a zombie near. life: at once, large and also in a fight. wait: s that it must be useful before it comes. told: it tells a rule and
## there is nothing to do: he knows it when it showed for its full time. In the order of the pictures.
const CARDS: Dictionary[String, Dictionary] = {
	"walk": {"keys": [&"forward", &"left", &"back", &"right"], "basic": true, "calm": true, "wait": 5.0},
	"shoot": {"keys": ["click"], "page": true},
	"lamp": {"keys": [&"device"], "basic": true, "wait": 4.0},
	"map": {"keys": [&"map"], "basic": true, "calm": true, "wait": 0.0},
	"kit": {"keys": [&"inventory"], "basic": true, "calm": true, "wait": 5.0},
	"buy": {"keys": [&"use"], "basic": true, "calm": true, "wait": 0.0},
	"build": {"keys": [&"build"], "calm": true, "wait": 1.5},
	"turret": {"keys": [&"build"], "calm": true, "wait": 1.5},
	"squad": {"keys": [&"squad_order"], "wait": 1.5},
	"flare": {"keys": [&"flare"], "wait": 2.0},
	"grenade": {"keys": [&"grenade"], "wait": 0.0},
	"c4": {"keys": [&"weapon_5", "click"], "calm": true, "wait": 0.5},
	"car": {"keys": [&"use"], "basic": true, "calm": true, "wait": 0.0},
	"btr": {"keys": [&"use"], "calm": true, "wait": 1.0},
	"port": {"keys": [&"lean"], "wait": 2.0},
	"sector": {"keys": [&"use"], "wait": 2.0},
	"door": {"keys": [&"use"], "life": true, "wait": 0.0},
	"throw": {"keys": [&"use"], "life": true, "wait": 0.0},
	"back": {"keys": [&"left", &"right"], "calm": true, "wait": 3.0},
	"leave": {"keys": ["Escape"], "told": true, "wait": 2.0},
}
## Who has the first right to the screen.
const ORDER: Array[String] = ["throw", "door", "port", "c4", "squad", "sector", "grenade", "back", "buy", "turret", "build", "lamp", "flare", "btr", "car", "map", "walk", "kit", "leave"]
## The steps of the first evening (`Evening.STEPS`), 4 x 2 pictures in this order. Their words are `evening.<id>`.
const EVENING := "evening.webp"
const EVENING_COLUMNS := 4
const STEPS: Dictionary[String, Dictionary] = {
	"position": {"keys": [&"forward", &"left", &"back", &"right"]},
	"crouch": {"keys": [&"crouch"]},
	"sights": {"keys": ["clickR"]},
	"defend": {"keys": ["click"]},
	"load": {"keys": [&"reload"]},
	"unfold": {"keys": [&"map"]},
	"pin": {"keys": ["click"]},
	"depart": {"keys": [&"map", &"forward", &"left", &"back", &"right"]},
}

static var _sheet: Image
static var _steps: Image
static var _pictures: Dictionary[String, Texture2D] = {}
static var _asked := false
static var _not_before := 0


## Loads the pictures, one time. After a fault a later call asks again.
static func load_pictures() -> void:
	if _asked or Time.get_ticks_msec() < _not_before:
		return
	_asked = true
	if _steps == null:                # a new player needs these first
		_steps = await _load(EVENING)
	if _sheet == null:
		_sheet = await _load(FILE)
	if _sheet == null or _steps == null:
		_asked = false
		_not_before = Time.get_ticks_msec() + AGAIN


static func _load(file: String) -> Image:
	var bytes: PackedByteArray = await Files.fetch("models/ui/" + file) if OS.has_feature("web") else FileAccess.get_file_as_bytes(Helper.root().path_join("data/ui/" + file))
	var image := Image.new()
	if bytes.is_empty() or image.load_webp_from_buffer(bytes) != OK:
		return null
	image.convert(Image.FORMAT_RGB8)
	return image


static func ready() -> bool:
	return _sheet != null


## The picture of a card, null = not loaded yet.
static func picture(id: String) -> Texture2D:
	var of_step := STEPS.has(id)
	var sheet := _steps if of_step else _sheet
	if not _pictures.has(id) and sheet:
		var n := (STEPS if of_step else CARDS).keys().find(id)
		var columns := EVENING_COLUMNS if of_step else COLUMNS
		var cell := sheet.get_region(Rect2i(Vector2i(n % columns, n / columns) * CELL, CELL))
		cell.resize(CELL.x * SHARP, CELL.y * SHARP, Image.INTERPOLATE_NEAREST)
		cell.generate_mipmaps()
		_pictures[id] = ImageTexture.create_from_image(cell)
	return _pictures.get(id)


static func row(id: String) -> Dictionary:
	return STEPS[id] if STEPS.has(id) else CARDS[id]


static func title(id: String) -> String:
	return I18n.text(("evening." if STEPS.has(id) else "guide.") + id)


## The text with the keys that the player has now: `{use}` = the key of the action `use`.
static func words(id: String) -> String:
	var keys := {}
	for action: StringName in Binds.ACTIONS:
		keys[String(action)] = Binds.action_label(action)
	return I18n.text("guide.%s.text" % id, keys)


## The keys of a card as controls, `px` = the size of their letters.
static func keycaps(id: String, px: int, shadow := false) -> Array[Control]:
	var out: Array[Control] = []
	for key: Variant in row(id).keys:
		if key is StringName:
			out.append(Glyphs.keycap(Binds.action_label(key), px, Glyphs.BRASS, shadow))
		elif Binds.FIXED.has(key):
			out.append(Glyphs.keycap(Binds.key_name(key), px, Glyphs.BRASS, shadow))
		else:
			out.append(Glyphs.icon(key, px * 1.5))
	return out


static func image_rect(id: String, side: Vector2) -> TextureRect:
	var n := Stage.picture(picture(id))
	n.custom_minimum_size = side
	n.set_meta("card", id)
	return n
