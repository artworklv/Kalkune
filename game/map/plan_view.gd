class_name PlanView
extends Control
## Floor plans round a game point: the rooms, the walls and (`names`) the names of the rooms; the garages and the
## territory round them, the marks of the other modules, the player.

const INK := Color("16303f")
const GARAGES: Array[float] = [-120, -240, 50, -70]      ## the garages and 20 m round them

## One level, drawn once for its scale: a change of the place moves only the node.
class Level:
	extends Node2D
	var level: Dictionary
	var px: float
	var names: bool
	var turn: float            ## of the plan on the screen: the names stay upright
	var language: String

	func _draw() -> void:
		for f: Dictionary in level.fills:
			draw_rect(Rect2(f.X0 * px, f.Y0 * px, (f.X1 - f.X0) * px, (f.Y1 - f.Y0) * px), Color(Color(f.color), 1.0 if names else 0.75))
		for w: Array in level.walls:
			draw_line(Vector2(w[0], w[1]) * px, Vector2(w[2], w[3]) * px, INK, maxf(1.0, w[4] * px))
		if not names:
			return
		var side := absf(sin(turn)) > 0.7      # the plan lies on its side: a name goes across the room
		var font := Glyphs.font()
		var size_px := roundi(maxf(9.0, px * 0.46))
		var numbered := {}
		for r: Dictionary in level.rooms:
			if r.get("part"):      # one more rectangle of a room that has its name already
				continue
			var w: float = (r.Y1 - r.Y0 if side else r.X1 - r.X0) * px
			var key := I18n.name_key(r.name)
			var label := "WC" if key == "name.toilet" else I18n.named(r.name)
			var wide := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
			if w < wide * 0.8:      # too narrow for its name
				continue
			draw_set_transform(Vector2((r.X0 + r.X1) / 2.0, (r.Y0 + r.Y1) / 2.0) * px, -turn)
			draw_string(font, Vector2(-wide / 2.0, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, INK)
			if r.get("apt") and not numbered.has(r.apt) and key == "name.room" and (r.name == "Комната" or r.name.ends_with(" 1")):
				numbered[r.apt] = true
				var id: String = r.apt
				draw_string(font, Vector2(-font.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x / 2.0, 0.6 * px), id, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, INK)

## Roads, railways, water and houses of the territory in the view: drawn again only after a walk of STEP m.
class Around:
	extends Node2D
	const STEP := 12.0
	var town: Dictionary
	var px := 11.0
	var reach := 20.0
	var at := Vector2(INF, INF)

	func look(to: Vector2, scale_px: float, r: float) -> void:
		if to.distance_to(at) > STEP or scale_px != px or r != reach:
			at = to
			px = scale_px
			reach = r
			queue_redraw()

	func _path(p: Array, close := false) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, p.size(), 2):
			out.append(Vector2(p[i], p[i + 1]) / 10.0 * px)
		if close and out.size():
			out.append(out[0])
		return out

	func _near(p: Array) -> bool:
		var r := reach + STEP
		var lo := Vector2(INF, INF)
		var hi := -lo
		for i in range(0, p.size(), 2):
			var v := Vector2(p[i], p[i + 1]) / 10.0
			lo = lo.min(v)
			hi = hi.max(v)
		return hi.x > at.x - r and lo.x < at.x + r and hi.y > at.y - r and lo.y < at.y + r

	func _draw() -> void:
		if at.x == INF:
			return
		for w: Dictionary in town.water:
			for ring: Array in w.rings:
				if _near(ring):
					var shape := _path(ring)
					if Geometry2D.triangulate_polygon(shape):
						draw_colored_polygon(shape, Color("3b5566"))
		for r: Dictionary in town.roads:
			if _near(r.pts):
				draw_polyline(_path(r.pts), Color("555555"), maxf(5.0 if r.cls in ["main", "street"] else 2.0, r.w * px))
		for r: Dictionary in town.rails:
			if _near(r.pts):
				var line := _path(r.pts)
				for i in line.size() - 1:
					draw_dashed_line(line[i], line[i + 1], Color("2b2b2b"), maxf(1.0, 1.5 * px), 2.0 * px)
		for h: Dictionary in town.houses:
			if h.get("gone") or absf(h.c[0] - at.x) > reach + STEP + h.r or absf(h.c[1] - at.y) > reach + STEP + h.r:
				continue
			var shape := _path(h.p)
			if Geometry2D.triangulate_polygon(shape):
				draw_colored_polygon(shape, Color("9a9a9a"))
		var fence := PackedVector2Array()
		for p: Array in town.fence:
			fence.append(Vector2(p[0], p[1]) * px)
		fence.append(fence[0])
		draw_polyline(fence, Color("c0392b"), 2.0)

var names := false
var _ground := Node2D.new()
var _around := Around.new()
var _garages := Node2D.new()
var _marks := Node2D.new()
var _levels: Dictionary[int, Level] = {}
var _px := 11.0
var _z := 0.0
var _me := Vector3.ZERO
var _places: Places
var _draw_marks: Callable


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(_ground)
	for n: Node2D in [_around, _garages, _marks]:
		_ground.add_child(n)
		n.z_index = 1
	_marks.draw.connect(_draw_player)
	_garages.draw.connect(func() -> void:
		if _places == null:                    # a frame can come before `setup`
			return
		for b: Dictionary in _places.meta.gar.gates:      # open at the front
			var q := PackedVector2Array()
			for i: int in [1, 2, 3, 0]:
				q.append(Vector2(b.q[i][0], b.q[i][1]) * _px)
			_garages.draw_polyline(q, Color("9a9a9a"), maxf(1.0, 0.25 * _px)))


## `marks(on, z, px)` draws the marks of the other modules on a level with the floor `z`.
func setup(places: Places, marks: Callable) -> void:
	_places = places
	_around.town = places.town
	_draw_marks = marks


## The levels `plans` = [[level, Frame or null]] with the game point `middle` in the middle, `px` for a metre, turned by
## `turn`; `z` = the height of the floor; `me` = x, yaw, z of the player.
func show_plans(plans: Array, z: float, middle: Vector2, px: float, turn: float, me: Vector3) -> void:
	if px != _px:
		_garages.queue_redraw()
	_px = px
	_z = z
	_me = me
	var seen: Dictionary[int, bool] = {}
	for p: Array in plans:
		var frame: Places.Frame = p[1]
		var key := hash([p[0].z, p[0].rooms.size(), p[0].walls[0] if p[0].walls else 0, frame.x if frame else 0.0, px])
		seen[key] = true
		if not _levels.has(key):
			var n := Level.new()
			n.level = p[0]
			n.px = px
			n.names = names
			_levels[key] = n
			_ground.add_child(n)
		var n := _levels[key]
		if frame:
			n.position = Vector2(frame.x, frame.z) * px
			n.rotation = -frame.yaw
		var own := turn - (frame.yaw if frame else 0.0)
		if n.turn != own or n.language != I18n.language:
			n.turn = own
			n.language = I18n.language
			n.queue_redraw()
	for key: int in _levels.keys():
		if not seen.has(key):
			_levels[key].queue_free()
			_levels.erase(key)
	var outside := not Places.in_rect(_places.town.site, middle.x, middle.y, 30)
	_around.visible = outside
	if outside:
		_around.look(middle, px, maxf(size.x, size.y) / 2.0 / px + 20.0)
	_garages.visible = Places.in_rect(GARAGES, middle.x, middle.y) and plans.all(func(p: Array) -> bool: return p[1] == null)
	_ground.rotation = turn
	_ground.position = size / 2.0 - (middle * px).rotated(turn)
	_marks.queue_redraw()


func _draw_player() -> void:
	if _draw_marks.is_valid():
		_draw_marks.call(_marks, _z, _px)
	_marks.draw_set_transform(Vector2(_me.x, _me.z) * _px, -_me.y, Vector2.ONE * (1.0 if names else 1.6))
	var shape := PackedVector2Array([Vector2(0, -9), Vector2(6, 7), Vector2(-6, 7)])
	if not names:
		_marks.draw_polyline(PackedVector2Array([shape[0], shape[1], shape[2], shape[0]]), Color.WHITE, 2.5, true)
	_marks.draw_colored_polygon(shape, Color("e0452b"))
	_marks.draw_set_transform(Vector2.ZERO)
