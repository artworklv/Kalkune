class_name FrontSigns
extends RefCounted
## The signs of the sectors: each state has its own outline and pictogram, so it can be read without its colour. All signs lie in one
## picture: many of them are few draw calls. The colours come from the palette of the options.

const CELL := 56.0                 ## a cell of the picture: 48 with a free edge
const DARK := Color("0e1512")
const PALETTES: Array[Dictionary] = [
	{"free": Color("0072b2", 0.22), "threatened": Color("f0e442", 0.3), "assault": Color("e69f00", 0.35), "held": Color("d55e00", 0.3)},
	{"free": Color("0058c8", 0.45), "threatened": Color("fff04a", 0.55), "assault": Color("ff9d00", 0.6), "held": Color("c62a10", 0.52)},
]
const OWN: Array[Color] = [Color("0072b2"), Color("56b4e9"), Color("009e73"), Color("cc79a7"), Color("d55e00"), Color("8b2e16"), Color("f1ecdd")]      ## the player's choice
const OWN_AREA := 0.34
## state -> [the outline, the pictogram, its colour, the scale of the pictogram, its middle]
const SHAPES: Dictionary[String, Array] = {
	"free": ["M24 2L43 8v14c0 12-8 20-19 24C13 42 5 34 5 22V8z", "", Glyphs.CREAM, 1.0, Vector2(24, 24)],
	"threatened": ["M24 3L47 44H1z", "warning", DARK, 1.0, Vector2(24, 24)],
	"assault": ["M24 3a21 21 0 1 1 0 42 21 21 0 0 1 0-42z", "bones", DARK, 0.72, Vector2(24, 24)],
	"held": ["M8 4h32a4 4 0 0 1 4 4v32a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4V8a4 4 0 0 1 4-4z", "skull", Glyphs.CREAM, 0.74, Vector2(24, 24)],
	"contested": ["M24 0L48 24 24 48 0 24z", "flag", Glyphs.CREAM, 0.58, Vector2(24, 24)],
}
const BARS: Array[String] = ["M14 32h20v5H14z", "M13 23h22v5H13z", "M13 14h22v5H13z"]      ## of the shield: the defence
## The final operation, the command post, and what the commander of the horde did at a sector -> its pictogram, at the corner of the sign.
const MARKS: Dictionary[String, String] = {"last": "flare", "post": "post", "nest": "nest", "strong": "stronger", "left": "exit", "probe": "eye", "feint": "feint"}
const LEAST_MARK := 9.0           ## px: half of the side of such a mark

static var _sheet: Texture2D
static var _cells: Dictionary[String, int] = {}


static func sheet() -> Texture2D:
	if _sheet:
		return _sheet
	var body := ""
	var parts: Array[Array] = []
	for st in SHAPES:
		var shape: Array = SHAPES[st]
		parts.append(["back." + st, "<path d=\"%s\" fill=\"#fff\" stroke=\"#fff\" stroke-width=\"7\" stroke-linejoin=\"round\"/>" % shape[0]])
		parts.append(["plate." + st, "<path d=\"%s\" fill=\"#fff\"/>" % shape[0]])
		if shape[1]:
			var k: float = shape[3]
			var at: Vector2 = shape[4]
			parts.append(["sign." + st, "<g transform=\"translate(%s %s) scale(%s)\">%s</g>" % [at.x - 24.0 * k, at.y - 24.0 * k, k, Glyphs._shapes[shape[1]]]])
	parts.append(["safe", "<circle cx=\"24\" cy=\"24\" r=\"24\" fill=\"%s\"/><path d=\"M12 25l9 9 16-19\" fill=\"none\" stroke=\"#fff\" stroke-width=\"7\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>" % ("#" + DARK.to_html(false))])
	for mark in MARKS:
		parts.append(["mark." + mark, "<circle cx=\"24\" cy=\"24\" r=\"24\" fill=\"%s\"/><circle cx=\"24\" cy=\"24\" r=\"21.5\" fill=\"none\" stroke=\"%s\" stroke-width=\"3\"/><g transform=\"translate(9 9) scale(0.625)\">%s</g>" % ["#" + DARK.to_html(false), "#" + Glyphs.CREAM.to_html(false), Glyphs._shapes[MARKS[mark]]]])
	for i in 3:
		parts.append(["bar.%d" % i, "<path d=\"%s\" fill=\"#fff\"/>" % BARS[i]])
	for i in parts.size():
		_cells[parts[i][0]] = i
		body += "<g transform=\"translate(%s 4)\">%s</g>" % [i * CELL + 4.0, parts[i][1]]
	_sheet = Glyphs.svg(body, Vector2(CELL * parts.size(), CELL), 2.0)
	return _sheet


## The colour of a state; its strength over the ground is the alpha.
static func area(st: String) -> Color:
	var palette: int = Options.opts.palette
	var key := "held" if st == "contested" else st
	if palette < PALETTES.size():
		return PALETTES[palette][key]
	if key in ["free", "held"]:
		return Color(OWN[clampi(Options.opts["freeColor" if key == "free" else "heldColor"], 0, OWN.size() - 1)], OWN_AREA)
	return PALETTES[0][key]


static func color(st: String) -> Color:
	return Color(area(st), 1.0)


## The strength of the patterns.
static func ink() -> float:
	return 0.95 if Options.opts.palette == 1 else 0.7


static func _put(on: CanvasItem, cell: String, at: Vector2, r: float, tint: Color) -> void:
	var side := CELL / 48.0 * r
	on.draw_texture_rect_region(sheet(), Rect2(at - Vector2(side, side), Vector2(side, side) * 2.0), Rect2(_cells[cell] * CELL * 2.0, 0, CELL * 2.0, CELL * 2.0), tint)


## The sign of a state, `r` = half of its side. `defence` 0..100 gives the bars of a shield and the ring of an assault. Safe land has a
## tick at its corner.
static func sign(on: CanvasItem, st: String, at: Vector2, r: float, defence := 100, hot := false, safe := false) -> void:
	sheet()
	if hot:
		r *= 1.2
	_put(on, "back." + st, at, r, Color.WHITE if hot else Color(DARK, 0.9))
	_put(on, "plate." + st, at, r, color(st))
	if st == "free":
		for i in bars(defence):
			_put(on, "bar.%d" % i, at, r, Glyphs.CREAM)
	else:
		_put(on, "sign." + st, at, r, SHAPES[st][2])
	if st == "assault":
		ring(on, at, r, defence)
	if safe:
		_put(on, "safe", at + Vector2(0.85, 0.75) * r, 0.62 * r, Color.WHITE)


## Sector `s` has the mark `name`.
static func has_mark(s: Sectors.Sector, name: String) -> bool:
	return s.last != "" if name == "last" else s.post if name == "post" else s.nest if name == "nest" else s.sign == name


static func marked(s: Sectors.Sector) -> bool:
	return s.nest or s.post or s.sign != "" or s.last != ""


## The marks at the upper corners of a sign: the final operation, the command post or the nest on the left, the last deed of the horde on the right.
static func marks(on: CanvasItem, s: Sectors.Sector, at: Vector2, r: float) -> void:
	var first := "last" if s.last else "post" if s.post else "nest" if s.nest else ""
	if first:
		mark(on, first, at + Vector2(-1.0, -0.95) * r, maxf(LEAST_MARK, 0.66 * r))
	if s.sign:
		mark(on, s.sign, at + Vector2(1.0, -0.95) * r, maxf(LEAST_MARK, 0.66 * r))


static func mark(on: CanvasItem, name: String, at: Vector2, r: float) -> void:
	sheet()
	_put(on, "mark." + name, at, r, Color.WHITE)


static func ring(on: CanvasItem, at: Vector2, r: float, defence: int) -> void:
	on.draw_arc(at, r * 1.24, 0, TAU, 32, Color(DARK, 0.9), 0.4 * r, true)
	if defence > 0:
		on.draw_arc(at, r * 1.24, -PI / 2.0, -PI / 2.0 + TAU * clampf(defence / 100.0, 0.0, 1.0), 32, Glyphs.CREAM, 0.2 * r, true)


## 1 to 3 bars of a shield.
static func bars(defence: int) -> int:
	return clampi(ceili(defence / 34.0), 1, 3)
