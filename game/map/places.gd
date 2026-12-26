class_name Places
extends RefCounted
## Where a point is: the text at the head of the map ("[b]House 18 · entrance B2[/b] · Floor 2 · apt. …") for each house
## of the site, the garages, the pond, the water tower, the quarter and the territory; the level and the plan of a house.
## x, z = the game axes, `feet` = the height of the feet. Rectangles are [x0, z0, x1, z1].

const BOX16: Array = [0, 0, 64, 9.8]
## The plan drawn for each level.
const PLAN18: Dictionary[String, String] = {"B1": "B1", "entry": "F1", "F1": "F1", "F2": "F2", "F3": "F3", "RF": "F3"}
const PLAN14: Dictionary[String, String] = {"B1": "B1", "entry": "F1", "F1": "F1", "F2": "F2", "F3": "F3", "F4": "F4", "F5": "F5", "AT": "F5", "RF": "F5"}
const YARD14: Array = [-48, -92, 12, -12]
const YARD20: Array = [-40, -34, 70, 22]       ## in the frame of house 20
const YARD22: Array = [-105, -12, -30, 80]
const RAMP := Vector2(-22.7, -101.5)
const LABELS: Dictionary[String, String] = {"J2": "map.youth", "SHOP": "map.shop", "KM": "map.boiler", "BUNKER": "map.bunker", "VT2H": "map.tower"}
## The kinds of houses of the photos and of the map -> the texts `type.*`.
const TYPES: Dictionary[String, String] = {"hangar": "hangar", "house": "house", "flats": "flats", "industrial": "industrial", "public": "public", "a": "flats", "h": "house", "g": "garage", "s": "shed", "i": "industrial", "p": "public", "r": "shop", "c": "church"}
const LEVELS: Array[String] = ["F5", "F4", "F3", "F2"]

## A place with its own axes: house 20, the water tower, a building of the quarter.
class Frame:
	var x: float
	var y: float
	var z: float
	var yaw: float
	var c: float
	var s: float

	static func of(d: Dictionary) -> Frame:
		var f := Frame.new()
		f.x = d.x
		f.y = d.y
		f.z = d.z
		f.yaw = d.yaw
		f.c = cos(f.yaw)
		f.s = sin(f.yaw)
		return f

	## Game point -> the point in this frame, and back. Arrays: a Vector2 has 32 bits only.
	func local(gx: float, gz: float) -> Array[float]:
		return [(gx - x) * c - (gz - z) * s, (gx - x) * s + (gz - z) * c]

	func world(lx: float, lz: float) -> Array[float]:
		return [x + lx * c + lz * s, z - lx * s + lz * c]

class Part:
	var data: Dictionary
	var frame: Frame
	var box: Array[float]        ## bounds in the game frame

var meta: Dictionary
var town: Dictionary
var k20: Frame
var tower: Frame
var parts: Array[Part] = []
var rects18: Array
var bounds18: Array[float]
var bounds14: Array[float]
## The territory (or null): `room_at`, `stream`.
var territory: Node

var _area: Array[float]
var _site: Array
var _tiles: Dictionary
var _built: Dictionary[Vector2i, bool] = {}
var _houses: Dictionary[int, Dictionary] = {}
var _waters: Array[Dictionary] = []
var _gates: Array[Dictionary] = []


func _init(k16: Dictionary, quarter: Dictionary, territory_meta: Dictionary) -> void:
	meta = k16
	town = territory_meta
	k20 = Frame.of(meta.k20)
	tower = Frame.of(meta.wt)
	rects18 = meta.k18.boxes + meta.k18.loggias
	bounds18 = bounds(rects18)
	bounds14 = bounds(meta.k14.boxes)
	_area = [1e9, 1e9, -1e9, -1e9]
	for p: Dictionary in quarter.parts:
		var part := Part.new()
		part.data = p
		part.frame = Frame.of(p)
		part.box = [INF, INF, -INF, -INF]
		for r: Array in p.rects:
			for at: Array in corners(r):
				var g := part.frame.world(at[0], at[1])
				part.box = [minf(part.box[0], g[0]), minf(part.box[1], g[1]), maxf(part.box[2], g[0]), maxf(part.box[3], g[1])]
		parts.append(part)
		_area = [minf(_area[0], p.x), minf(_area[1], p.z), maxf(_area[2], p.x), maxf(_area[3], p.z)]
	_site = town.site
	_tiles = town.tiles
	for t: Array in _tiles.built:
		_built[Vector2i(int(t[0]), int(t[1]))] = true
	for h: Dictionary in town.houses:
		if not _houses.has(int(h.i)):
			_houses[int(h.i)] = h
	for w: Dictionary in town.water:
		for ring: Array in w.rings:
			var b := {"w": w, "ring": ring, "x0": INF, "z0": INF, "x1": -INF, "z1": -INF}
			for k in range(0, ring.size(), 2):
				b.x0 = minf(b.x0, ring[k] / 10.0)
				b.x1 = maxf(b.x1, ring[k] / 10.0)
				b.z0 = minf(b.z0, ring[k + 1] / 10.0)
				b.z1 = maxf(b.z1, ring[k + 1] / 10.0)
			_waters.append(b)
	for g: Dictionary in meta.gar.gates:
		var a: Array = g.q[0]
		var u := [g.q[1][0] - a[0], g.q[1][1] - a[1]]
		var w := [g.q[3][0] - a[0], g.q[3][1] - a[1]]
		_gates.append({"a": a, "u": u, "w": w, "uu": u[0] * u[0] + u[1] * u[1], "ww": w[0] * w[0] + w[1] * w[1], "y": g.y, "num": g.get("num")})


# ---------------------------------------------------------------- geometry

static func corners(r: Array) -> Array:
	return [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]]


static func bounds(rects: Array) -> Array[float]:
	var b: Array[float] = [INF, INF, -INF, -INF]
	for r: Array in rects:
		b = [minf(b[0], r[0]), minf(b[1], r[1]), maxf(b[2], r[2]), maxf(b[3], r[3])]
	return b


static func in_rect(r: Array, x: float, z: float, pad := 0.0) -> bool:
	return x > r[0] - pad and x < r[2] + pad and z > r[1] - pad and z < r[3] + pad


static func in_any(rects: Array, x: float, z: float, pad := 0.0) -> bool:
	for r: Array in rects:
		if in_rect(r, x, z, pad):
			return true
	return false


static func rect_dist(x0: float, z0: float, x1: float, z1: float, x: float, z: float) -> float:
	return _hypot(maxf(x0 - x, maxf(0, x - x1)), maxf(z0 - z, maxf(0, z - z1)))


static func _hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


## A point in a ring [[x, z], ...] (even-odd).
static func in_poly(ring: Array, x: float, z: float) -> bool:
	var hit := false
	var b: Array = ring[-1]
	for a: Array in ring:
		if (a[1] > z) != (b[1] > z) and x < a[0] + (z - a[1]) / (b[1] - a[1]) * (b[0] - a[0]):
			hit = not hit
		b = a
	return hit


## A point in a flat ring [x, z, x, z, ...] of 0.1 m.
static func in_ring(p: Array, x: float, z: float) -> bool:
	var hit := false
	var j := p.size() - 2
	for i in range(0, p.size(), 2):
		var ax: float = p[i] / 10.0
		var az: float = p[i + 1] / 10.0
		var bx: float = p[j] / 10.0
		var bz: float = p[j + 1] / 10.0
		if (az > z) != (bz > z) and x < ax + (z - az) / (bz - az) * (bx - ax):
			hit = not hit
		j = i
	return hit


static func seg_dist(x: float, z: float, ax: float, az: float, bx: float, bz: float) -> float:
	var dx := bx - ax
	var dz := bz - az
	var l2 := dx * dx + dz * dz
	var t := clampf(((x - ax) * dx + (z - az) * dz) / (l2 if l2 else 1e-9), 0.0, 1.0)
	return _hypot(x - ax - t * dx, z - az - t * dz)


static func ring_dist(p: Array, x: float, z: float) -> float:
	var best := INF
	for k in range(0, p.size(), 2):
		var n := (k + 2) % p.size()
		best = minf(best, seg_dist(x, z, p[k] / 10.0, p[k + 1] / 10.0, p[n] / 10.0, p[n + 1] / 10.0))
	return best


# ---------------------------------------------------------------- levels

static func level_name(l: String) -> String:
	return I18n.text("level.n", {"n": l[1]}) if l.length() == 2 and l[0] == "F" else I18n.text("level.%s" % l)


## House 16, and house 20 with the feet in its frame.
static func level_16(feet: float) -> String:
	if feet < -1.2:
		return "B1"
	if feet < -0.3:
		return "entry"
	if feet > 14.9:
		return "RF"
	if feet > 13.85:
		return "AT"
	return "F%d" % clampi(floori((feet + 0.6) / 2.8) + 1, 1, 5)


func level_18(feet: float) -> String:
	var f: Dictionary = meta.k18.floors
	if feet < f.B1 + 1.09:
		return "B1"
	if feet < f.F1 - 0.4:
		return "entry"
	if feet > meta.k18.roof - 0.3:
		return "RF"
	return "F1" if feet < f.F2 - 0.6 else "F2" if feet < f.F3 - 0.6 else "F3"


## The stair halls have a floor at the street door, 5 risers below the 1st floor; each other place below it is the basement.
func level_14(x: float, z: float, feet: float) -> String:
	var k: Dictionary = meta.k14
	if feet > k.roof - 0.3:
		return "RF"
	if feet > k.floors.AT - 0.6:
		return "AT"
	if feet < k.floors.F1 - 0.6:
		return "entry" if feet > k.ground - 0.4 and in_any(k.stairs, x, z, 0.3) else "B1"
	return _upper(k.floors, feet, "F1")


static func _upper(floors: Dictionary, feet: float, other: String) -> String:
	for l in LEVELS:
		if feet >= floors[l] - 0.6:
			return l
	return other


## The smallest room of a level round a point, {} = none.
static func room_at(level: Dictionary, x: float, z: float) -> Dictionary:
	var best := {}
	var size := INF
	for r: Dictionary in level.get("rooms", []):
		if x >= r.X0 and x <= r.X1 and z >= r.Y0 and z <= r.Y1:
			var s: float = (r.X1 - r.X0) * (r.Y1 - r.Y0)
			if best.is_empty() or s < size:
				best = r
				size = s
	return best


# ---------------------------------------------------------------- the texts

static func _spot(key: String, params: Dictionary = {}) -> String:
	return I18n.text("place.%s" % key, params)


## A landing is a part of the stairwell.
static func _room_name(r: Dictionary) -> String:
	return _spot("stairs") if I18n.name_key(r.name) == "name.landing" else I18n.named(r.name)


static func _flat(id: String, rooms: float, no: Variant = null) -> String:
	return " · %s [b]%s[/b]%s %s" % [_spot("apt"), id, "" if no == null else " " + _spot("aptNo", {"n": no}), _spot("rooms", {"n": rooms})]


func where(x: float, z: float, feet: float) -> String:
	for text: String in [_garages(x, z, feet), _quarter(x, z, feet), _tower(x, z, feet), _k22(x, z, feet), _k18(x, z, feet), _k14(x, z, feet)]:
		if text:
			return text
	var l := k20.local(x, z)
	if in_rect(YARD20, l[0], l[1]):
		return _k16(l[0], l[1], feet - k20.y, _spot("house", {"n": 20}), meta.k20.name)
	var text := _town(x, z, feet)
	if text:
		return text
	if x < -48:
		return "[b]Randene[/b] · Kalkūnes pagasts"
	if x > 70:
		return "[b]%s[/b] · %s, Kalkūni" % [_spot("yard"), meta.k18.name]
	text = _pond(x, z, feet)
	if text:
		return text
	if in_poly(meta.park.poly, x, z):
		return "[b]%s[/b] · Kalkūnes iela 16, Kalkūni · %s" % [_spot("yard"), _spot("park")]
	return _k16(x, z, feet, "", "Kalkūnes iela 16")


## The box of the garages round a point, {} = none.
func garage_at(x: float, y: float, z: float) -> Dictionary:
	for b in _gates:
		var px: float = x - b.a[0]
		var pz: float = z - b.a[1]
		var u: float = (px * b.u[0] + pz * b.u[1]) / b.uu
		if u < 0.0 or u > 1.0:
			continue
		var w: float = (px * b.w[0] + pz * b.w[1]) / b.ww
		if w >= 0.0 and w <= 1.0 and y > b.y[0] - 1.0 and y < b.y[1] + (b.y[2] - b.y[1]) * w:
			return b
	return {}


func _garages(x: float, z: float, feet: float) -> String:
	var b := garage_at(x, feet + 0.5, z)
	if b:
		return "[b]%s[/b] · %s" % [_spot("garages"), _spot("garageNo", {"n": b.num}) if b.num else _spot("garage")]
	if not in_poly(meta.gar.area, x, z):
		return ""
	return "[b]%s[/b] · %s" % [_spot("garages"), _spot("ramp") if _hypot(x - RAMP.x, z - RAMP.y) < 8.0 else "Kalkūni"]


func _k18(x: float, z: float, feet: float) -> String:
	var k: Dictionary = meta.k18
	if feet >= k.top:
		return ""
	var level := level_18(feet)
	var inside := in_any(k.boxes, x, z)
	var loggia: bool = not inside and feet > k.floors.F1 - 0.5 and in_any(k.loggias, x, z)
	if not inside and not loggia:
		return ""
	var r := {}
	if level != "RF":
		if inside:
			r = room_at(k.levels[PLAN18[level]], x, z)
		else:      # a loggia is outside the walls: it belongs to the flat of the nearest room
			var near := 2.0
			for c: Dictionary in k.levels[PLAN18[level]].rooms:
				if c.apt == null:
					continue
				var d := rect_dist(c.X0, c.Y0, c.X1, c.Y1, x, z)
				if d < near:
					near = d
					r = c
	var block: Variant = r.get("sec")
	if not block:
		var far := INF
		for id: String in k.blocks:
			var b: Array = k.blocks[id]
			var d := rect_dist(b[0], b[1], b[2], b[3], x, z)
			if d < far:
				far = d
				block = id
	var out := "[b]%s · %s[/b] · %s" % [_spot("house", {"n": 18}), _spot("entrance", {"s": block}), level_name(level)]
	if r.get("apt"):
		out += _flat(r.apt, k.apartments[r.apt].rooms)
	if level == "RF":
		return out
	if loggia:
		return "%s · %s" % [out, _spot("loggia")]
	return "%s · %s" % [out, _room_name(r)] if r else out


func _k14(x: float, z: float, feet: float) -> String:
	var k: Dictionary = meta.k14
	var sec: String = k.blocks.keys()[int(z >= k.cells.rows[0]) + int(z >= k.cells.rows[1])]
	if feet > k.top + 0.3 or not in_any(k.boxes, x, z):
		if not in_rect(YARD14, x, z):
			return ""
		var yard := "[b]%s[/b] · %s, Kalkūni" % [_spot("yard"), k.name]
		return "%s · %s" % [yard, _spot("atEntrance", {"s": sec})] if x < k.boxes[0][0] and in_rect(bounds14, 0, z) else yard
	var head := "[b]%s · %s[/b]" % [k.name, _spot("entrance", {"s": sec})]
	if feet > k.ground - 0.4 and feet < k.floors.F1 + 1.0 and in_any(k.niches, x, z):
		return "%s · %s" % [head, _spot("yardDoor")]
	var level := level_14(x, z, feet)
	var out := "%s · %s" % [head, level_name(level)]
	if level != "B1" and in_any(k.loggias, x, z):
		return "%s · %s" % [out, _spot("loggia")]
	var open := level == "RF" or level == "AT"
	var r := {} if open else room_at(k.levels[PLAN14[level]], x, z)
	# the part of a stair hall in its tower is not a room of the plan
	if r.is_empty():
		return "%s · %s" % [out, _spot("stairs")] if not open and in_any(k.stairs, x, z, 0.3) else out
	if r.get("apt"):
		out += _flat(r.apt, k.apartments[r.apt].rooms, k.apartments[r.apt].get("no"))
	return "%s · %s" % [out, _room_name(r)]


func _k22(x: float, z: float, feet: float) -> String:
	var k: Dictionary = meta.k22
	if not in_rect(YARD22, x, z):
		return ""
	if feet > k.top + 0.3 or not in_any(k.boxes, x, z):
		return "[b]%s[/b] · %s, Kalkūni · %s" % [_spot("yard"), k.name, _spot("shell")]
	var wing := "J" if in_rect(k.wings.J, x, z) else "B" if in_rect(k.wings.B, x, z, 1.3) and z < k.wings.J[1] else "A"
	var roof: float = k.link_roof if wing == "J" else k.roof
	# the 1st floor of the link is the passage at the ground
	var level := "RF" if feet > roof - 0.3 else "AT" if feet > k.floors.AT - 0.6 else "B1" if feet < k.ground - 0.4 \
		else _upper(k.floors, feet, "pass" if wing == "J" else "B1" if feet < k.floors.F1 - 0.4 else "F1")
	var out := "[b]%s · %s[/b] · %s" % [k.name, _spot("link") if wing == "J" else _spot("wing", {"s": wing}), level_name(level)]
	return "%s · %s" % [out, _spot("stairs")] if level != "RF" and level != "pass" and in_any(k.stairs, x, z, 0.1) else out


func _tower(x: float, z: float, feet: float) -> String:
	var k: Dictionary = meta.wt
	var l := tower.local(x, z)
	var h := feet - tower.y
	var yard := in_rect(k.fence, x, z)
	if not yard and _hypot(l[0], l[1]) > 30.0:
		return ""
	var out := "[b]%s[/b]" % k.name
	var up := _spot("height", {"n": roundi(h)})
	if in_rect(k.shaft, l[0], l[1], 0.1) and h < k.deck + 2.2:
		return "%s · %s%s" % [out, _spot("shaft"), " · " + up if h > 1.0 else ""]
	if h > k.deck - 0.4:
		return "%s · %s · %s" % [out, _spot("deck"), up]
	if in_rect(k.blocks.T2, l[0], l[1]) and h > 0.2:
		return "%s · %s" % [out, _spot("hut")]
	return "%s · %s" % [out, _spot("inFence" if yard else "atFence")]


## (x, z) in the frame of the house; `house` = its name before the entrance ("" for house 16).
func _k16(x: float, z: float, feet: float, house: String, street: String) -> String:
	if not in_rect(BOX16, x, z):
		var yard := "[b]%s[/b] · %s, Kalkūni" % [_spot("yard"), street]
		if z < 0 and x > 0 and x < 64:
			yard += " · %s" % _spot("atEntrance", {"s": "ABCD"[floori(x / 16.0)]})
		if z < 0 and feet > 1.0:
			yard += " · %s" % _spot("balcony")
		if z > 9.8 and feet > 1.0:
			yard += " · %s" % _spot("balconyRear")
		return yard
	var level := level_16(feet)
	var sec := "ABCD"[mini(3, floori(x / 16.0))]
	var out := "[b]%s[/b] · %s" % ["%s · %s" % [house, _spot("entrance", {"s": sec})] if house else _spot("entranceOf", {"s": sec}), level_name(level)]
	var r := room_at(meta.levels.get("F1" if level == "entry" else level, {}), x, z)
	if r and level != "AT" and level != "RF":
		if r.get("apt"):
			out += _flat(r.apt, meta.apartments[r.apt].rooms)
		out += " · %s" % _room_name(r)
	return out


func _pond(x: float, z: float, feet: float) -> String:
	if not in_rect(meta.pond.box, x, z):
		return ""
	return "[b]%s[/b] · Kalkūnes iela 16, Kalkūni · %s" % [_spot("yard"), _spot("inPond" if pond_depth(x, z, feet + 0.02) > 0.0 else "atPond")]


## Metres of the water of the pond over a point.
func pond_depth(x: float, z: float, feet: float) -> float:
	return maxf(0.0, meta.pond.water - feet) if in_rect(meta.pond.box, x, z) and in_poly(meta.pond.poly, x, z) else 0.0


# ---------------------------------------------------------------- the quarter

## The building of the quarter at a point (`pad` m wider): {part, lx, lz, top (dry below it)} or {}.
func building_at(x: float, z: float, pad := 0.0) -> Dictionary:
	for part in parts:
		if not in_rect(part.box, x, z, pad):
			continue
		var l := part.frame.local(x, z)
		var top := -INF
		for r: Array in part.data.rects:
			if in_rect(r, l[0], l[1], pad):
				top = maxf(top, maxf(-1e9, r[4]))
		if top > -INF:
			return {"part": part, "lx": l[0], "lz": l[1], "top": part.frame.y + top}
	return {}


static func _storey(part: Part, feet: float) -> int:
	var i := 0
	while i + 1 < part.data.levels.size() and feet - part.frame.y > part.data.levels[i + 1].z - 0.6:
		i += 1
	return i


## The storey of the plan at a point: {part, i, level} or {} (also on a roof).
func storey_at(x: float, z: float, feet: float, pad := 0.0) -> Dictionary:
	var h := building_at(x, z, pad)
	if h.is_empty() or feet > h.top - 0.8:
		return {}
	var i := _storey(h.part, feet)
	return {"part": h.part, "i": i, "level": h.part.data.levels[i]}


static func _title(part: Part) -> String:
	var s := I18n.named(part.data.title)
	return s.left(s.find(" (")) if s.contains(" (") else s


func _quarter(x: float, z: float, feet: float) -> String:
	if x < _area[0] - 60 or x > _area[2] + 45 or z < _area[1] - 40 or z > _area[3] + 45:
		return ""
	var h := building_at(x, z)
	if h:
		var part: Part = h.part
		var i := _storey(part, feet)
		if feet > h.top - 0.3:
			return "[b]%s[/b] · %s" % [_title(part), _spot("roof")]
		var best := {}
		for r: Dictionary in part.data.levels[i].rooms:
			if h.lx > r.X0 and h.lx < r.X1 and h.lz > r.Y0 and h.lz < r.Y1 and (best.is_empty() or (r.X1 - r.X0) * (r.Y1 - r.Y0) < (best.X1 - best.X0) * (best.Y1 - best.Y0)):
				best = r
		var out := "[b]%s[/b]" % _title(part)
		if part.data.levels.size() > 1:
			out += " · %s" % I18n.text("level.n", {"n": i + 1})
		if best.get("apt"):
			out += " · %s [b]%s[/b]" % [_spot("apt"), String(best.apt).get_slice("–", String(best.apt).count("–")).strip_edges()]
		if best:
			out += " · %s" % I18n.named(best.name)
		return out + (" · %s" % _spot("underground") if feet < part.frame.y - 1.0 else "")
	# the yard: the nearest building within 14 m (`near` of a part: another distance)
	var near: Part = null
	var d := 14.0
	for part in parts:
		if part.data.get("yard"):
			continue
		var l := part.frame.local(x, z)
		for r: Array in part.data.rects if part.data.rects else [[-3, -3, 3, 3]]:
			var e := rect_dist(r[0], r[1], r[2], r[3], l[0], l[1])
			if e < minf(d, part.data.get("near", 14.0)):
				d = e
				near = part
	if near and near.data.id != "AUGF":
		return "[b]%s[/b] · %s" % [_spot("yard"), _title(near)]
	return "[b]Kalkūni[/b] · %s" % _spot("quarter") if x > -10 and z < -125 and z > -240 else ""


## The name of a building of the quarter on the world map, "" = none.
static func label_of(id: String) -> String:
	if LABELS.has(id):
		return I18n.text(LABELS[id])
	if id.begins_with("H") and id.substr(1).is_valid_int():
		return id.substr(1)
	return "Augustplatz" if id == "AUG" else ""


# ---------------------------------------------------------------- the territory

func in_site(x: float, z: float) -> bool:
	return x >= _site[0] and x <= _site[2] and z >= _site[1] and z <= _site[3]


func _town(x: float, z: float, feet: float) -> String:
	if in_site(x, z):
		return ""
	if territory and territory.has_method("room_at"):
		var room: Dictionary = territory.room_at(Vector3(x, feet + 1.0, z))
		if room:
			return "[b]%s[/b]%s" % [address_of(room.house), " · %s" % I18n.named(room.name) if room.name else ""]
	if not _built.has(Vector2i(floori((x - _tiles.x0) / _tiles.size), floori((z - _tiles.z0) / _tiles.size))):
		return "[b]%s[/b] · %s" % [_spot("forest"), _spot("beyondFence")]
	for s: Dictionary in town.get("spots", []):      # a place with a name of its own
		if (s.x - x) ** 2 + (s.z - z) ** 2 < s.r * s.r:
			return "[b]%s[/b] · %s" % [I18n.named(s.name), I18n.named(s.note)]
	var place := ""
	var street := ""
	var best_place := 150.0 * 150.0
	var best_street := 120.0 * 120.0
	for k: int in town.addrXZ.size():
		var a: Array = town.addrXZ[k]
		var d: float = (a[0] - x) ** 2 + (a[1] - z) ** 2
		if d < best_place and town.addrPlace[k]:
			best_place = d
			place = town.addrPlace[k]
		if d < best_street and town.addrStreet[k]:
			best_street = d
			street = town.addrStreet[k]
	if place == "":
		var best := 600.0 * 600.0
		for p: Dictionary in town.places:
			var d: float = (p.x - x) ** 2 + (p.z - z) ** 2
			if d < best:
				best = d
				place = p.name
	var out := "[b]%s[/b]%s" % [place if place else "Kalkūnes pagasts", " · %s" % street if street else ""]
	var h := near_house(x, z, 12.0)
	if h and h.a >= 0:
		out += " · %s" % _spot("nearHouse", {"what": town.addr[int(h.a)]})
	if fence_dist(x, z) < 6.0:
		out += " · %s" % _spot("atFence")
	var s: Dictionary = territory.stream(x, z, 6.0) if territory and territory.has_method("stream") else {}
	if s:
		out += " · %s" % (_spot("laucesa") if s.name == "Laucesa" else s.name if s.name else _spot("stream" if s.kind == "stream" else "ditch"))
		return out
	var w := _near_water(x, z, 8.0)
	if w:
		var title: String = w.name if w.get("name") else ""
		out += " · %s" % (_spot("daugava") if title == "Daugava" else _spot("lake", {"name": title}) if title.ends_with("ezers") else _spot("water"))
	return out


func near_house(x: float, z: float, r: float) -> Dictionary:
	var best := {}
	for h: Dictionary in town.houses:
		if h.get("gone"):      # later than 2011
			continue
		if _hypot(h.c[0] - x, h.c[1] - z) - h.r > r:
			continue
		var d := ring_dist(h.p, x, z)
		if d < r:
			r = d
			best = h
	return best


func fence_dist(x: float, z: float) -> float:
	var best := INF
	var f: Array = town.fence
	for k in f.size():
		var b: Array = f[(k + 1) % f.size()]
		best = minf(best, seg_dist(x, z, f[k][0], f[k][1], b[0], b[1]))
	return best


func _near_water(x: float, z: float, r: float) -> Dictionary:
	for b in _waters:
		if x >= b.x0 - r and x <= b.x1 + r and z >= b.z0 - r and z <= b.z1 + r and (ring_dist(b.ring, x, z) < r or in_ring(b.ring, x, z)):
			return b.w
	return {}


## The address of the house `id` of the territory, or its type when it has none; "" = no such house. `seen` = its kind on
## the photo: it wins against the map.
func address_of(id: int, seen := "") -> String:
	var h: Dictionary = _houses.get(id, {})
	if h.is_empty():
		return ""
	if h.a >= 0:
		return town.addr[int(h.a)]
	return I18n.text("type.%s" % TYPES.get(seen, TYPES.get(h.t, "building")))


# ---------------------------------------------------------------- the plan of a house

## The house whose plan the map shows at this place ("18", "14", "20", "16"), loggias and balconies too; "" outside and on a roof.
func house_at(x: float, z: float, feet: float) -> String:
	if level_18(feet) != "RF" and (in_any(meta.k18.boxes, x, z) or (feet > meta.k18.floors.F1 - 0.5 and in_any(meta.k18.loggias, x, z))):
		return "18"
	if level_14(x, z, feet) != "RF" and in_any(meta.k14.boxes, x, z):
		return "14"
	var l := k20.local(x, z)
	if _in_16(l[0], l[1], feet - k20.y):
		return "20"
	return "16" if _in_16(x, z, feet) else ""


static func _in_16(x: float, z: float, feet: float) -> bool:
	return level_16(feet) != "RF" and in_rect(BOX16, x, z, 1.6 if feet > -0.3 else 0.0)      # 1.6: the balconies


## A point under a roof of the houses of the site, the garages or the quarter (the sound of a room, dry steps).
func indoors(p: Vector3) -> bool:
	if p.x > 0 and p.x < 64 and p.z > 0 and p.z < 9.8:
		return true
	for k: Dictionary in [meta.k18, meta.k14, meta.k22]:
		if p.y < k.roof - 0.3 and in_any(k.boxes, p.x, p.z):
			return true
	var l := k20.local(p.x, p.z)
	if in_rect(BOX16, l[0], l[1]) or garage_at(p.x, p.y, p.z):
		return true
	var h := building_at(p.x, p.z)
	return not h.is_empty() and p.y < h.top
