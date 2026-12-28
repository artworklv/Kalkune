extends RefCounted
## The events of #107 for the tests: the 29 sectors of data/sectors.json with the start of a war, and a clock that a test moves.

const LANGS: Array[String] = ["en", "lv", "ru"]
const FREE: Array[String] = ["home", "jubilejas", "manor", "tower", "lake_road", "south_field", "brick", "brick_end", "strad"]      ## at the start of a war

static var clock := 100000


static func welcome(language := "en") -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../data/sectors.json"))
	var list: Array = []
	var rows: Array = []
	for s: Dictionary in data.sectors:
		var free: bool = s.id in FREE
		list.append(s.merged({"name": s.name[LANGS.find(language)], "breach": s.breach.map(func(b: Dictionary) -> Array: return b.p)}, true))
		rows.append([s.id, "free" if free else "held", 0 if free else 20 + 5 * int(s.level), 60 if free else 0, 0, "", 0])
	return {"t": "welcome", "sectors": {"m1": data.m1, "list": list, "edges": data.edges}, "war": {"n": 1, "peace": 0, "rows": rows}}


static func open(language := "en") -> Sectors:
	var s := Sectors.new()
	s.clock = func() -> int: return clock
	s.take(welcome(language))
	return s


static func row(s: Sectors, id: String, st: String, more := {}) -> void:
	var ev := {"t": "sector", "row": [id, st, more.get("S", 0), more.get("D", 60), more.get("left", 0), more.get("src", ""), more.get("by", 0)]}
	if more.has("safe"):
		ev.row.append(more.safe)
	if more.has("stage"):
		ev.stage = more.stage
	s.take(ev)


## The feet at the strongpoint of a sector.
static func at(s: Sectors, id: String) -> Vector3:
	return s.row(id).sp
