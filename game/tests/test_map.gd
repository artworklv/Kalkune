extends RefCounted
## The place texts and the plans against the functions of the old game (tools/places_fixture.mjs).

var t: Object


static func places() -> Places:
	var read := func(name: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/%s" % name))
	return Places.new(read.call("k16_meta.json"), read.call("kvartal.json"), read.call("town_meta.json"))


func test_place_texts_and_levels_are_those_of_the_old_game() -> bool:
	var p := places()
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/places.json"))
	t.check(rows.size() >= 200, "enough points: %d" % rows.size())
	for l: String in ["en", "lv", "ru"]:
		I18n.language = l
		for r: Dictionary in rows:
			var got := p.where(r.x, r.z, r.feet)
			t.check(got == r.texts[l], "%s at %s, %s, %s: %s, not %s" % [l, r.x, r.z, r.feet, got, r.texts[l]])
	I18n.language = "en"
	for r: Dictionary in rows:
		t.equal([Places.level_16(r.feet), p.level_18(r.feet), p.level_14(r.x, r.z, r.feet)], r.levels, "levels at the height %s" % r.feet)
		t.equal(p.house_at(r.x, r.z, r.feet), r.house, "the plan at %s, %s, %s" % [r.x, r.z, r.feet])
	return true


## A canvas draws a texture that is gone as a white square: what the minimap shows stays in the memory.
func test_minimap_keeps_the_tiles_that_it_shows() -> bool:
	var map := WorldMap.new()
	map.visible = false
	var ground := Control.new()
	t.root.add_child(map)
	t.root.add_child(ground)
	var add := func(key: Vector3i) -> WeakRef:
		var tile := WorldMap.Tile.new()
		tile.texture = ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
		map._tiles[key] = tile
		return weakref(tile.texture)
	var stand_in: WeakRef = add.call(Vector3i(0, 0, 0))      # the oldest one, under tiles that are not there yet
	for i in 20:
		add.call(Vector3i(WorldMap.LEAST_LEVEL, i, 0))
	for i in WorldMap.KEEP_CLOSED:
		add.call(Vector3i(1, 100 + i, 0))
	map.me = Vector3(100, 0, 100)
	ground.draw.connect(func() -> void: map.draw_mini(ground, 432.0, 130.0, func(_on: CanvasItem, _s: float) -> void: pass))
	ground.queue_redraw()
	await t.process_frame
	await t.process_frame
	t.check(stand_in.get_ref() != null, "the tile under the player is alive after the picture")
	t.check(map._tiles.size() <= WorldMap.KEEP_CLOSED, "the others go: %d" % map._tiles.size())
	map.free()
	ground.free()
	return true
