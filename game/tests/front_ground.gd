extends RefCounted
## The events of #107 for the tests: the 29 sectors with the start of a war, and a clock that a test moves.

const LANGS: Array[String] = ["en", "lv", "ru"]

static var clock := 100000


static func welcome(language := "en") -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/front.json"))
	for s: Dictionary in data.sectors.list:
		s.name = s.name[LANGS.find(language)]
	return {"t": "welcome", "sectors": data.sectors, "war": data.war}


static func open(language := "en") -> Sectors:
	var s := Sectors.new()
	s.clock = func() -> int: return clock
	s.take(welcome(language))
	return s


static func row(s: Sectors, id: String, st: String, more := {}) -> void:
	var ev := {"t": "sector", "row": [id, st, more.get("S", 0), more.get("D", 60), more.get("left", 0), more.get("src", ""), more.get("by", 0)]}
	if more.has("stage"):
		ev.stage = more.stage
	s.take(ev)


## The feet at the strongpoint of a sector.
static func at(s: Sectors, id: String) -> Vector3:
	return s.row(id).sp
