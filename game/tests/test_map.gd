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
