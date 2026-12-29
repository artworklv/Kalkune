class_name Glyphs
extends RefCounted
## The pictograms of the HUD and of the menus (glyphs.json: shapes on a grid of 48 × 48, white), the silhouettes of the
## guns, the font and the small parts that all pages share.

const CREAM := Color("f1ecdd")
const PAINT := Color("e2d5b4")
const BRASS := Color("e0b45a")
const DADO := Color("14281b")
const RED := Color("ff5a3c")
## The pictogram of each weather.
const WEATHER: Dictionary[String, String] = {"clear": "clear", "cloudy": "sun", "overcast": "cloud", "drizzle": "drizzle", "rain": "rain", "fog": "fog", "sleet": "snow"}
const GRID := 48.0
const RASTER := 3.0            ## px of a texture for a unit of the grid
const GUN_ROWS := 14           ## rows of 300 × 124 px of ui/guns.webp, in the order of arsenal.json
const GUN_ASPECT := 300.0 / 124.0
const C4 := 4                  ## the charge is a brick: its silhouette says nothing, the pictogram does
const FLAMER := 14
const KATANA := 15
const SQUARE := {C4: "c4", FLAMER: "flame", KATANA: "katana"}      ## guns with a pictogram

static var _shapes: Dictionary = (load("res://hud/glyphs.json") as JSON).data
static var _textures: Dictionary[String, ImageTexture] = {}
static var _fonts: Dictionary[int, Font] = {}
static var _guns := ImageTexture.new()


static func has(name: String) -> bool:
	return _shapes.has(name)


## The pictogram `name`, white: `modulate` or `tint` gives its colour.
static func texture(name: String) -> Texture2D:
	if not _shapes.has(name):        # the build of the page has no script errors: say it
		push_error("glyphs: no pictogram %s" % name)
		return null
	return svg(_shapes[name], Vector2(GRID, GRID), RASTER)


## A drawing as a texture with levels for smaller sizes. `scale` = px for a unit of the drawing.
static func svg(body: String, view: Vector2, scale := 2.0) -> Texture2D:
	var key := "%s|%s" % [scale, body]
	if not _textures.has(key):
		var image := Image.new()
		var err := image.load_svg_from_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 %s %s\" width=\"%s\" height=\"%s\">%s</svg>" % [view.x, view.y, view.x, view.y, body], scale)
		if err != OK:
			push_error("glyphs: %s" % error_string(err))
			return null
		image.generate_mipmaps()
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## The picture of the guns arrives with the pictures of the menu.
static func set_guns(image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	image.adjust_bcs(50.0, 1.0, 1.0)      # white: the colour of the picture does not count
	image.generate_mipmaps()
	_guns.set_image(image)


## The silhouette of gun `w` (its index in arsenal.json), white.
static func gun_texture(w: int) -> Texture2D:
	if SQUARE.has(w):
		return texture(SQUARE[w])
	var part := AtlasTexture.new()
	part.atlas = _guns
	part.region = Rect2(0, 124.0 * w, 300, 124)
	return part


static func icon(name: String, side := 48.0, cls := "", shadow := false) -> Pict:
	var n := Pict.new()
	n.texture = texture(name)
	n.shadow = shadow
	n.custom_minimum_size = Vector2(side, side)
	n.size = n.custom_minimum_size
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return n.mark(cls)


## A gun `height` px high.
static func gun(w: int, height := 48.0, cls := "", shadow := false) -> Pict:
	var n := icon("c4", height, cls, shadow)
	n.texture = gun_texture(w)
	n.custom_minimum_size.x = height if SQUARE.has(w) else height * GUN_ASPECT
	n.size = n.custom_minimum_size
	return n


## Fira Sans Extra Condensed (OFL), 600 or 800: Latin with Latvian, Cyrillic.
static func font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var files: Array[Font] = []
		for part: String in ["latin", "latin-ext", "cyrillic"]:
			files.append(load("res://hud/font/fira-sans-xc-%d-%s.woff2" % [weight, part]))
		var f := FontVariation.new()
		f.base_font = files[0]
		f.fallbacks = [files[1], files[2]]
		_fonts[weight] = f
	return _fonts[weight]


## Press Start 2P (OFL): the letters of the first page and of the pause. Its grid is 8 × 8, so a size of 8 px × n is even.
static func pixel_font() -> Font:
	return load("res://hud/font/press-start-2p.ttf")


static func label(text: String, px: int, weight := 600, color := CREAM, shadow := false) -> Label:
	var n := Label.new()
	n.text = text
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.add_theme_font_override("font", font(weight))
	n.add_theme_font_size_override("font_size", px)
	n.add_theme_color_override("font_color", color)
	n.add_theme_constant_override("line_spacing", 0)
	if shadow:
		n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		n.add_theme_constant_override("outline_size", 8)
		n.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
		n.add_theme_constant_override("shadow_offset_x", 0)
		n.add_theme_constant_override("shadow_offset_y", 1)
		n.add_theme_constant_override("shadow_outline_size", 12)
	return n


## A key with its letter, `px` = the size of the letter.
static func keycap(text: String, px := 40, color := CREAM, shadow := false) -> Control:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(maxi(2, roundi(0.09 * px)))
	box.set_corner_radius_all(roundi(0.22 * px))
	box.content_margin_left = 0.32 * px
	box.content_margin_right = 0.32 * px
	if shadow:
		box.draw_center = true         # a white door behind it: the key is dark inside
		box.bg_color = Color(0, 0, 0, 0.55)
		box.shadow_color = Color(0, 0, 0, 0.7)
		box.shadow_size = 3
	var n := label(text, px, 800, color, shadow)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.custom_minimum_size = Vector2(1.45, 1.45) * px
	n.add_theme_stylebox_override("normal", box)
	return n


## The controls of `parts`. A part is a text (String), a pictogram ({icon, cls} or a StringName), a gun ({gun, cls}), a key
## ({key: action}), a coloured text ({text, cls}) or a Control.
static func controls(parts: Array, px: int, icon_px: float, gun_px := icon_px, shadow := true, weight := 600) -> Array[Control]:
	var out: Array[Control] = []
	for p: Variant in parts:
		if p is Control:
			out.append(p)
		elif p is StringName:
			out.append(icon(p, icon_px, "", shadow))
		elif p is Dictionary and p.has("icon"):
			out.append(icon(p.icon, icon_px, p.get("cls", ""), shadow))
		elif p is Dictionary and p.has("gun"):
			out.append(gun(int(p.gun), gun_px, p.get("cls", ""), shadow))
		elif p is Dictionary and p.has("key"):
			out.append(keycap(Binds.action_label(p.key), px, CREAM, shadow))
		else:
			var word: String = p.get("text", "") if p is Dictionary else str(p)
			var n := label(word, px, weight, RED if p is Dictionary and p.get("cls", "").contains("bad") else CREAM, shadow)
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			out.append(Lines.one(n, px))
	return out


## `parts` become the content of `box`.
static func fill(box: Container, parts: Array, px: int, icon_px: float, gun_px := icon_px, shadow := true, weight := 600) -> void:
	for n in box.get_children():
		box.remove_child(n)
		n.queue_free()
	for n in controls(parts, px, icon_px, gun_px, shadow, weight):
		box.add_child(n)
