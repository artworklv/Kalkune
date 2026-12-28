extends RefCounted
## The squads of the strongpoints on this page: who is there after a join, a lost link and a hidden tab, and two pages that hear the same.

const Folk := preload("res://tests/test_folk.gd")
const FRAME := 1.0 / 60.0
const SEC := "manor"

var t: Object
var _base: Object                ## the world of test_folk.gd
var _folk: Node


func _start() -> void:
	if _base:
		return
	_base = Folk.new()
	_base.t = t
	await _base._start()
	_folk = _base._folk


func _person(id: int, more := {}) -> Dictionary:
	return {"id": id, "name": ["Jānis", "Marta", "Igors", "Ilze"][id % 4], "look": [0, 6, 2, 7][id % 4], "w": [11, 1, 8, 9][id % 4], "p": [2.0 * (id % 4) - 3.0, 0, -4], "yaw": 0.0, "hp": 160, "max": 160, "st": "stand",
		"sec": SEC, "role": [0, 1, 1, 2][id % 4], "pose": [0, id % 4]}.merged(more, true)


func _welcome(folk: Array) -> Dictionary:
	return {"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": folk}


func _four() -> Array:
	return range(60000, 60004).map(func(id: int) -> Dictionary: return _person(id))


## What a page knows of its people.
static func _known(folk: Node) -> Array:
	return folk.all.values().map(func(n: Survivor) -> Array: return [n.id, n.name, n.sec, n.role, n.weapon, n.state, n.hp, n.pose, n.post, n.battles, n.saves, n.goal])


func test_a_page_that_comes_later_knows_the_same_people() -> bool:
	await _start()
	var news: Array[Dictionary] = [
		{"t": "folk", "list": _four()},
		{"t": "fpose", "l": [[60000, 2, 0], [60001, 1, 1], [60003, 3, 3]]},
		{"t": "fmove", "f": [[60003, 1.0, 0.0, 1.0, 0.5]]},
		{"t": "fhurt", "f": 60002, "hp": 70},
		{"t": "folk", "list": [_person(60001, {"st": "down", "hp": 0, "left": 31.0, "pose": [0, 5], "battles": 3, "saves": 1})]},
		{"t": "fgone", "f": 60002, "why": "dead"},
		{"t": "folk", "list": [_person(60006, {"name": "Olga", "st": "walk", "p": [0, 0, 20]})]}]
	# two pages with the same news
	var second: Node = load("res://folk/folk.gd").new()
	_base._world.add_child(second)
	second.setup(_base._world)
	second.set_process(false)
	_base._tell(_welcome([]))
	for ev in news:
		_base._tell(ev)
	t.equal(_known(_folk), _known(second), "two pages, the same news")
	t.equal(_folk.squads.of(SEC).size(), 4, "the dead one is not of the squad any more")
	# the welcome of a page that comes now
	var late := [_person(60000, {"pose": [2, 0]}), _person(60001, {"st": "down", "hp": 0, "left": 31.0, "pose": [0, 5], "battles": 3, "saves": 1}),
		_person(60003, {"pose": [3, 3], "p": [1.0, 0.0, 1.0], "yaw": 0.5}), _person(60006, {"name": "Olga", "st": "walk", "p": [0, 0, 20]})]
	var before := _known(_folk).filter(func(row: Array) -> bool: return row[5] != "dead")
	_base._tell(_welcome(late))
	t.equal(_known(second), before, "a late page knows the same")
	t.check(absf(second.all[60001].left() - 31.0) < 0.5, "also how long the wounded one has: %.1f" % second.all[60001].left())
	second.free()
	return true


func test_a_lost_link_and_a_hidden_tab() -> bool:
	await _start()
	_base._tell(_welcome(_four()))
	_base._run(0.3)
	t.check(_folk.all.values().all(func(n: Survivor) -> bool: return n.actor != null), "all have bodies")
	# a hidden tab draws nothing for a minute while the news comes
	_base._tell({"t": "fmove", "f": [[60001, 9.0, 0.0, 9.0, 0.0]]})
	_base._tell({"t": "fpose", "l": [[60001, 0, 5]]})
	_base._tell({"t": "folk", "list": [_person(60002, {"st": "down", "hp": 0, "left": 12.0})]})
	_folk._process(60.0)
	var n: Survivor = _folk.all[60001]
	t.check(Vector2(n.position.x - 9.0, n.position.z - 9.0).length() < 0.01 and n.post == 5, "he is where the server has him: %s" % n.position)
	t.equal([_folk.all[60002].state, _folk.wounded().size()], ["down", 1], "the wounded one lies")
	_base._net.closed.emit("net.offline")
	t.equal([_folk.all.size(), _folk.squads.stats()], [0, {}], "without a link nobody stays")
	_base._tell(_welcome(_four()))
	t.equal(_folk.squads.of(SEC).size(), 4, "they are back with the link")
	return true


## The people of a squad stand on the ground of this page, at their post.
func test_they_stand_at_their_posts() -> bool:
	await _start()
	_base._tell(_welcome(range(60000, 60004).map(func(id: int) -> Dictionary: return _person(id, {"p": [2.0 * (id % 4) - 3.0, 1.4, -4]}))))
	_base._run(0.5)
	for n in _folk.squads.of(SEC):
		t.check(absf(n.position.y) < 0.01 and absf(n.position.x - (2.0 * (n.id % 4) - 3.0)) < 0.01, "%s stands on the ground at his post: %s" % [n.name, n.position])
		t.check(n.actor.position.distance_to(n.position) < 0.01, "and so does his body")
	return true


func test_each_strongpoint_has_a_crate() -> bool:
	var sectors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../data/sectors.json"))
	for s: Dictionary in sectors.sectors:
		var p: Squads.Point = Squads.points.get(s.id)
		t.check(p != null and p.crate.distance_to(Vector3(s.sp.p[0], s.sp.p[1], s.sp.p[2])) < 7.0, "%s: the crate is at the strongpoint" % s.id)
	return true


func test_the_map_shows_how_many_live() -> bool:
	const Ground := preload("res://tests/front_ground.gd")
	var s := Ground.open()
	var words := func() -> Array: return FrontCard.content(s, s.row(SEC), Vector2.ZERO).map(func(r: Array) -> String: return r[0])
	t.check(not words.call().any(func(w: String) -> bool: return "Squad" in w), "a server without squads")
	s.take({"t": "sector", "row": [SEC, "free", 0, 60, 0, "", 0, -1, 3, 0]})
	t.check("Squad: 3" in words.call(), "three people: %s" % [words.call()])
	s.take({"t": "sector", "row": [SEC, "assault", 40, 60, 0, "", 0, -1, 2, 1]})
	t.check("Squad: 2, wounded: 1" in words.call(), "one of them is wounded: %s" % [words.call()])
	s.take({"t": "sector", "row": [SEC, "held", 40, 0, 0, "", 0, -1, 0, 0]})
	t.check(not words.call().any(func(w: String) -> bool: return "Squad" in w), "nobody of us is in a held sector")
	s.free()
	return true


func test_end() -> bool:
	if _base:
		_folk.clear()
		_base._world.free()
	return true
