extends RefCounted
## The war on the world map and on the minimap: marks, card, way point, names; a page without sectors.

const Ground := preload("res://tests/front_ground.gd")

var t: Object

## A map that notes each text with its place.
class Paper:
	extends WorldMap
	var texts: Array[Array] = []

	func _process(delta: float) -> void:
		texts.clear()
		super(delta)
		front._signs_seen.clear()      # all texts again: these two draw only what changed
		front._titles_seen.clear()
		front.signs.queue_redraw()

	func text(on: CanvasItem, s: String, at: Vector2, px: float, color := Glyphs.CREAM, bold := false, space := 0.0, angle := 0.0, halo := 3.0, edge := Color.BLACK) -> void:
		var w := WorldMap._width(s, px, bold, space)
		texts.append([s, Rect2(at - Vector2(w, px * 0.8) / 2.0, Vector2(w, px * 0.8))])
		super(on, s, at, px, color, bold, space, angle, halo, edge)

	func captions(on: CanvasItem, list: Array[WorldMap.Caption], color: Color, halo: int, edge: Color) -> void:
		for c in list:
			texts.append([c.text, Rect2(c.at - Vector2(c.wide, 14.0) / 2.0, Vector2(c.wide, 14.0))])
		super(on, list, color, halo, edge)


func _open(area: Vector2, s: Sectors) -> Paper:
	var map := Paper.new()
	map.size = area
	map.ready_to_draw = true
	var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/town_meta.json"))
	map._data = {"places": town.places, "spots": town.spots, "waters": [], "streets": []}
	(t as SceneTree).root.add_child(map)
	if s:
		map.front.open(s)
		map.front._make()
	map.reopen()
	return map


func _look(map: Paper, scale: float, at: Vector2) -> void:
	map._want = scale
	map.scale_now = scale
	map._follow = false
	map._view = at
	for i in 3:
		await (t as SceneTree).process_frame


func test_no_sectors_no_front() -> bool:
	var s := Sectors.new()
	s.take({"t": "welcome"})
	var pictures: Array = []
	for with: Sectors in [null, s]:
		var map := _open(Vector2(1280, 720), with)
		await _look(map, 0.13, Vector2(-600, 400))
		pictures.append(map.texts.duplicate())
		t.check(not map.front.visible and not map.front.card.visible and map.front.hot == null, "nothing of the war")
		map.free()
	t.equal(pictures[1].map(func(n: Array) -> String: return n[0]), pictures[0].map(func(n: Array) -> String: return n[0]), "the same names")
	var far := 0.0      # the view glides into its limits with the time of a frame: parts of a pixel
	for i in mini(pictures[0].size(), pictures[1].size()):
		far = maxf(far, pictures[0][i][1].position.distance_to(pictures[1][i][1].position))
	t.check(pictures[0].size() > 3 and far < 1.0, "%d names stand where they stood: %.2f px" % [pictures[0].size(), far])
	s.free()
	return true


func test_no_text_lies_over_another() -> bool:
	for language: String in Ground.LANGS:
		I18n.language = language
		var s := Ground.open(language)
		Ground.row(s, "brick", "threatened", {"left": 70, "src": "tirgonu"})
		Ground.row(s, "jubilejas", "threatened", {"left": 80, "src": "manor"})
		Ground.row(s, "manor", "assault", {"D": 40, "src": "sidings"})
		Ground.row(s, "darza", "contested")
		for area: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
			var map := _open(area, s)
			for scale: float in [map._least(), 0.31, 0.7, 1.15, 3.0]:
				for way: Dictionary in [{}, {"x": s.row("manor").sp.x, "z": s.row("manor").sp.z, "name": ""}]:      # and after a click on its sign
					map.way = way
					await _look(map, scale, Vector2(-100, -150))
					var bad: Array[String] = []
					for i in map.texts.size():
						for k in i:
							if map.texts[i][1].intersects(map.texts[k][1]):
								bad.append("%s / %s" % [map.texts[k][0], map.texts[i][0]])
					t.check(bad.is_empty(), "%s, %s, %.2f px for a metre: %s" % [language, area, scale, bad])
					var words := map.texts.map(func(x: Array) -> String: return x[0])
					t.check(words.any(func(w: String) -> bool: return w.begins_with("1:")), "the countdown shows")
					if scale > FrontView.NAMES and scale < 1.0 and way.is_empty():
						t.check(s.row("manor").name in words, "%s, %s: the name of the manor" % [language, area])
			var spots := map.front._at.values()
			for i in spots.size():
				for k in i:
					t.check((spots[i] as Vector2).distance_to(spots[k]) >= FrontView.APART - 0.5, "two signs are apart")
			map.free()
		s.free()
	I18n.language = "en"
	return true


## A new link to a server without a war: the areas are gone at once, and nothing draws them once more.
func test_a_server_without_sectors_draws_no_empty_area() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1280, 720), s)
	await _look(map, 0.5, s.row("manor").at())
	t.check(map.front._shown, "the front shows")
	s.take({"t": "welcome"})
	map.front._make()
	t.check(not map.front._shown, "without a sector it does not, before the next frame")
	map.free()
	s.free()
	return true


func test_a_settlement_and_its_sector_have_one_name() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1920, 1080), s)
	for at: String in ["galdnieki", "muitas", "papushina"]:
		await _look(map, 0.8, s.row(at).seed)
		var name := s.row(at).name.to_lower()
		t.equal(map.texts.filter(func(x: Array) -> bool: return String(x[0]).to_lower() == name).size(), 1, "one name for %s" % at)
	map.free()
	s.free()
	return true


func test_the_card_and_the_way_point() -> bool:
	var s := Ground.open()
	Ground.row(s, "brick", "threatened", {"S": 45, "D": 60, "left": 70, "src": "tirgonu", "by": 3})
	var map := _open(Vector2(1280, 720), s)
	var brick := s.row("brick")
	map.me = Vector3(brick.sp.x, 0, brick.sp.z + 480.0)
	await _look(map, 0.5, brick.at())
	map._cursor = map.front._at.brick + Vector2(6, 0)
	map._cursor_shown = true
	await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame
	var lines := map.front.card.lines
	t.check(map.front.card.visible and map.front.hot == brick, "the card of the sign")
	t.equal(lines, ["Brick works, Ķieģeļu iela", "3", "They are coming · 1:10 · Level 2", "Attackers", "Defence 60", "Gives: a car", "480 m · on foot 2:05 · by car 0:52", "Only a car arrives in time",
		"They come from: Tirgoņu iela. Free it to stop them"] as Array[String], "its lines")
	map.press()
	map.release()
	t.equal([map.way.x, map.way.z, map.way.name], [brick.sp.x, brick.sp.z, brick.name], "a click at the sign: the strongpoint")
	map._cursor += Vector2(60, 0)
	await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame
	t.check(map.front.hot == null and map.front.card.visible, "beside the sign the card stays")
	map.press()
	map.release()
	t.check(absf(map.way.x - brick.sp.x - 132.0) < 3.0 and map.way.name == "", "a click on the ground: this point")
	map.free()
	s.free()
	return true


func test_a_dealer_stands_beside_the_sign_of_his_sector() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1280, 720), s)
	var at := s.row("sidings").at()
	map.shops = [{"x": at.x + 2.0, "z": at.y + 12.0, "title": "Railway sidings"}, {"x": at.x + 400.0, "z": at.y, "title": "far"}]
	await _look(map, 0.5, at)
	var icons := map.blips()
	var sign := map.to_px(at.x, at.y)
	t.equal(map._place(icons[0]).x - sign.x, WorldMap.ASIDE, "beside the sign, not on it")
	t.equal(map._place(icons[1]), map.to_px(at.x + 400.0, at.y), "all others at their place")
	await _look(map, 4.0, at)
	t.equal(map._place(icons[0]), map.to_px(at.x + 2.0, at.y + 12.0), "from near there is room")
	map.free()
	s.free()
	return true


func test_the_card_says_why_a_sector_cannot_be_taken() -> bool:
	var s := Ground.open()
	var own := Vector2.ZERO
	var last := func(id: String) -> String: return FrontCard.content(s, s.row(id), own)[-1][0]
	t.equal(last.call("sidings"), "You can take it back", "beside free land")
	t.equal(last.call("lake"), "Nobody can fight here yet", "not playable")
	for id: String in ["manor", "tower", "strad"]:
		Ground.row(s, id, "held")
	t.equal(last.call("darza"), "Behind the front: free a neighbour first", "no free neighbour")
	Ground.row(s, "lake_road", "threatened", {"left": 20})
	var words := FrontCard.content(s, s.row("lake_road"), own).map(func(r: Array) -> String: return r[0])
	t.check("You arrive in the fight" in words and "They come from outside the fence" in words, "too late, from outside: %s" % [words])
	s.free()
	return true


func test_the_card_tells_of_safe_land() -> bool:
	var s := Ground.open()
	var words := func(id: String) -> Array: return FrontCard.content(s, s.row(id), Vector2.ZERO).map(func(r: Array) -> String: return r[0])
	t.check(not s.is_safe(s.row("manor")) and not words.call("manor").any(func(w: String) -> bool: return "afe" in w), "a server that does not say it")
	Ground.row(s, "manor", "free", {"safe": 69660})
	t.check("Safe in 19 h 21 min, with a road to Home" in words.call("manor") and not s.is_safe(s.row("manor")), "the time until then: %s" % [words.call("manor")])
	Ground.clock += 69600 * 1000
	t.check("Safe in 1:00, with a road to Home" in words.call("manor"), "the last minute: %s" % [words.call("manor")])
	Ground.clock += 61000
	t.check(s.is_safe(s.row("manor")) and "Safe while nobody plays" in words.call("manor"), "the page counts it down by itself")
	Ground.row(s, "manor", "free", {"safe": -1})
	t.check("No road to Home: it cannot become safe" in words.call("manor"), "cut off")
	Ground.row(s, "manor", "held", {"safe": -1})
	t.check(not words.call("manor").any(func(w: String) -> bool: return "afe" in w), "held land says nothing of it")
	s.free()
	return true


func test_an_attack_from_outside_begins_at_the_fence() -> bool:
	var s := Ground.open()
	var view := FrontView.new()
	view.open(s)
	var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/town_meta.json"))
	var fence := PackedVector2Array(town.polygon.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1])))
	for id: String in ["lake", "ziedoni", "muitas", "jeruzaleme", "lielaa"]:
		var at := view.source_of(s.row(id))
		var least := INF
		for i in fence.size():
			least = minf(least, Geometry2D.get_closest_point_to_segment(at, fence[i], fence[(i + 1) % fence.size()]).distance_to(at))
		t.check(least < 1.0, "%s: %.1f m from the fence" % [id, least])
	view.card.free()
	view.titles.free()
	view.free()
	s.free()
	return true


func test_the_line_and_the_colours_come_in_softly() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1280, 720), s)
	await _look(map, 0.5, Vector2.ZERO)
	var n := map.front.borders().size()
	t.equal(n, s.front().size(), "all borders of the front")
	Ground.row(s, "manor", "held")
	await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame
	var soft := map.front.borders().filter(func(b: Array) -> bool: return b[2] < 1.0).size()
	t.check(soft > 0, "borders on their way: %d" % soft)
	# a slow computer draws long frames, and the line moves at most a part of a second in each: wait for the line, at most 5 s
	var till := Time.get_ticks_msec() + 5000
	await (t as SceneTree).create_timer(0.8).timeout
	while Time.get_ticks_msec() < till and map.front.borders().any(func(b: Array) -> bool: return b[2] < 1.0):
		await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame
	t.equal([map.front.borders().size(), map.front.borders().filter(func(b: Array) -> bool: return b[2] < 1.0).size()], [s.front().size(), 0], "after 0.6 s the new line")
	t.equal(map.front._looks.manor.to, FrontSigns.area("held"), "the colour of the held land")
	map.free()
	s.free()
	return true


func test_the_line_is_made_again_only_when_a_border_changes() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1280, 720), s)
	await _look(map, 0.5, Vector2.ZERO)
	var front := map.front
	var was := front._version
	for defence in [10, 20, 30]:
		Ground.row(s, "brick", "free", {"D": defence})
		front._advance_line()
	t.equal(front._version, was, "another defence")
	Ground.row(s, "manor", "threatened", {"left": 60, "src": "sidings"})
	front._advance_line()
	t.equal(front._version, was, "a warning: the land is still ours")
	Ground.row(s, "manor", "held")
	front._line_last = 0
	front._advance_line()
	t.check(front._version > was, "lost land")
	was = front._version
	Ground.row(s, "manor", "free")      # both sides of its border to the sidings change in one step
	Ground.row(s, "sidings", "free")
	Ground.row(s, "manor", "held")
	front._line_last = 0
	front._advance_line()
	t.check(front._version > was, "the same border, the other side is free")
	map.free()
	s.free()
	return true


func test_the_line_of_the_minimap_has_only_the_near_borders() -> bool:
	var s := Ground.open()
	var map := _open(Vector2(1280, 720), s)
	await _look(map, 0.5, Vector2.ZERO)
	var paper := Control.new()
	map.add_child(paper)
	var front := map.front
	var at := [Vector2.ZERO]
	paper.draw.connect(func() -> void: front.draw_mini_line(paper, Vector2(216, 216) - at[0] * 3.6, 3.6, 432.0))
	for id: String in ["home", "manor", "strad", "lake", "home"]:
		at[0] = s.row(id).at()
		paper.queue_redraw()
		await (t as SceneTree).process_frame
		await (t as SceneTree).process_frame
		var window := Rect2(at[0] - Vector2(60, 60), Vector2(120, 120))
		for b in front.borders():
			var hits := false
			for i in 41:
				hits = hits or window.has_point((b[1][0] as Vector2).lerp(b[1][-1], i / 40.0))
			t.check(not hits or b in front._near, "%s: a border in the window is there" % id)
		t.check(front._near.size() < front.borders().size() / 2, "%s: %d of %d borders" % [id, front._near.size(), front.borders().size()])
	map.free()
	s.free()
	return true


func test_the_rim_of_the_minimap() -> bool:
	var s := Ground.open()
	var own := s.row("home").at()
	t.equal(s.urgent(own), [] as Array[Sectors.Sector], "no fight, no mark")
	Ground.row(s, "muitas", "assault")
	t.check(s.row("muitas").at().distance_to(own) > 2000.0, "2 km away")
	t.equal(s.urgent(own).map(func(x: Sectors.Sector) -> String: return x.id), ["muitas"], "it has a mark")
	for id: String in ["lake", "darza", "manor"]:
		Ground.row(s, id, "threatened", {"left": 60})
	t.equal(s.urgent(own).map(func(x: Sectors.Sector) -> String: return x.id), ["manor", "darza", "lake"], "at most 3, the nearest first")
	s.free()
	return true


func test_each_state_has_its_own_outline_and_the_palettes_differ() -> bool:
	var outlines := {}
	for st in FrontSigns.SHAPES:
		outlines[Glyphs.picture("plate." + st, -1, true).get_data()] = true
	t.equal(outlines.size(), 5, "outlines")
	t.check(FrontSigns.sheet() != null and FrontSigns.sheet().get_width() == FrontSigns._cells.size() * FrontSigns.CELL, "the picture of all signs")
	var was: Dictionary = Options.opts.duplicate()
	Options.opts.palette = 2
	Options.opts.freeColor = 2
	t.equal(FrontSigns.color("free"), FrontSigns.OWN[2], "an own colour")
	Options.opts.merge(was, true)
	return true


## A sector without a road says what opens one, and the weak neighbour is marked until it changes (#113, #157).
func test_the_card_tells_of_a_broken_road_and_a_weak_neighbour() -> bool:
	var s := Ground.open()
	var words := func(id: String) -> Array: return FrontCard.content(s, s.row(id), Vector2.ZERO).map(func(r: Array) -> String: return r[0])
	var open := "Nobody new comes. To open a road, free: %s" % s.row("tower").name
	Ground.row(s, "tower", "held")
	Ground.row(s, "strad", "free", {"safe": -1})
	t.check(not open in words.call("strad"), "a server without routes")
	s.take({"t": "route", "s": "strad", "ok": false, "by": "tower", "via": ["tower"]})
	t.check(open in words.call("strad"), "the road is broken: %s" % [words.call("strad")])
	s.take({"t": "route", "s": "strad", "ok": true})
	t.check(not open in words.call("strad"), "the road is open")
	var again := Ground.welcome()
	again.war.routes = [{"s": "strad", "ok": false, "via": ["tower"]}]
	s.take(again)
	Ground.row(s, "strad", "free", {"safe": -1})
	t.check(open in words.call("strad"), "a page that comes later")
	s.take({"t": "report", "hours": 9, "lost": [], "held": [], "freed": [], "weak": "sidings", "line": 1})
	t.check("Few of them hold it: take it now" in words.call("sidings") and not "Few of them hold it: take it now" in words.call("tirgonu"), "the weak neighbour")
	Ground.row(s, "sidings", "free")
	Ground.row(s, "sidings", "held")
	t.check(not "Few of them hold it: take it now" in words.call("sidings"), "taken and lost again: it is as strong as the others")
	s.free()
	return true
