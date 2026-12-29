extends RefCounted
## The local events of the front (#163): the words of each one, how long the card shows, the marks, the thing on the road, the money.

const Ground := preload("res://tests/front_ground.gd")
const Local := preload("res://local/local.gd")
const ROUNDS := {"t": "local", "id": 4, "k": "rounds", "sec": "tower", "p": [100, 0, 0], "cause": "cut", "pay": 250, "n": 300}
const CONVOY := {"t": "local", "id": 5, "k": "convoy", "sec": "strad", "p": [0, 0, 300], "cause": "block", "pay": 250, "road": ["tower", "strad"], "waits": ["strad", "south_field"], "left": 900}
const GROUP := {"t": "local", "id": 6, "k": "group", "sec": "manor", "p": [0, 0, -500], "cause": "march", "pay": 250, "road": ["sidings", "darza"], "n": 40, "left": 700}
const SUPPLY := {"t": "local", "id": 7, "k": "supply", "sec": "strad", "p": [0, 0, 300], "cause": "road", "pay": 250, "road": ["tower", "strad"], "c": 20, "left": 60}

var t: Object


func _open(language := "en") -> Node:
	I18n.language = language
	var l: Node = Local.new()
	l._sectors = Ground.open(language)
	l._world = World.new()
	return l


func _close(l: Node) -> void:
	l._sectors.free()
	l._world.free()
	l.free()
	I18n.language = "en"


func test_the_card_goes_by_itself_and_comes_back_near_the_place() -> bool:
	var l := _open()
	l.take(ROUNDS)
	l.look(Vector3(700, 0, 0))
	t.check(l.card.text.contains("One box") and l.card.more.contains("600 m") and l.card.more.contains("250"), "what, where and how much: %s" % [l.card])
	l._left = 0.0
	l.look(Vector3(700, 0, 0))
	t.equal(l.card, {}, "after its time it goes")
	l.look(Vector3(150, 0, 0))
	t.check(l.card != {}, "it shows again near the crate")
	l.take(ROUNDS)
	t.equal(l._left, 0.0, "the same news shows nothing new")
	l.take(ROUNDS.merged({"cause": "fight"}, true))
	t.check(l._left > 0.0, "another cause does")
	l.take(ROUNDS.merged({"why": "gone"}))
	t.equal([l.card, l.now, l.map_marks()], [{}, null, []], "it went away by itself: no word of it")
	l.take(ROUNDS.merged({"why": "done"}))
	t.equal(l.card, {}, "the end of what this page does not know")
	_close(l)
	return true


func test_the_words_of_all_events_in_all_languages() -> bool:
	for language: String in ["en", "lv", "ru"]:
		var l := _open(language)
		for ev: Dictionary in [ROUNDS, ROUNDS.merged({"cause": "fight"}, true), CONVOY, GROUP, SUPPLY, SUPPLY.merged({"cause": "jam"}, true), SUPPLY.merged({"cause": "broken"}, true)]:
			l.take(ev)
			var e: Object = l.now
			for text: String in [l.card_of(e, 100.0).text, l.card_of(e, 100.0).more, I18n.text(l._key(e, ".say"), l._names(e))]:
				t.check(text != "" and not text.contains("local.") and not text.contains("{"), "%s %s: %s" % [language, ev.k, text])
			for why: String in ["done", "lost"]:
				l.take(ev)
				l.take(ev.merged({"why": why, "who": ["Anna", "Boris"]}))
				t.check(not l.card.text.contains("local.") and not l.card.text.contains("{") and l.card.more == "Anna, Boris", "%s %s %s: %s" % [language, ev.k, why, l.card])
		_close(l)
	return true


func test_the_marks() -> bool:
	var l := _open()
	var kinds := func() -> Array: return l.map_marks().map(func(m: Dictionary) -> Array: return [m.kind, m.x, m.z])
	l.take(ROUNDS)
	t.equal(kinds.call(), [["rounds", 100.0, 0.0]], "the crate")
	l.take(CONVOY)
	t.equal([kinds.call(), l.covers("tower", "strad"), l.covers("tower", "manor")], [[["convoy", 0.0, 300.0]], true, false], "one mark for the block")
	l.take(GROUP)
	t.equal([kinds.call(), l.covers("tower", "strad")], [[["march", 0.0, -500.0]], false], "the group")
	for m: Dictionary in l.map_marks():
		t.check(WorldMap.KINDS.has(m.kind) and I18n.has(WorldMap.KINDS[m.kind][3]), "the map knows it")
	l.take(Ground.welcome())
	t.equal(l.map_marks(), [], "a new link")
	l.take(GROUP.merged({"k": "ufo"}, true))
	l.take(GROUP.merged({"sec": "moon"}, true))
	t.equal(l.now, null, "a kind or a sector that this page does not know")
	_close(l)
	return true


func test_a_new_link_says_nothing_again() -> bool:
	var l := _open()
	l.take(ROUNDS)
	t.check(l._line_in > 0.0, "one line")
	l.take(Ground.welcome())
	l.take(ROUNDS)
	t.equal([l._line_in, l._left > 0.0], [0.0, true], "the card, and no second line")
	_close(l)
	return true


func test_the_block_lies_across_the_road() -> bool:
	var roads := [{"cls": "path", "w": 2, "pts": [0, 0, 1000, 0]}, {"cls": "street", "w": 6, "pts": [0, 100, 1000, 100]}]
	var road := RoadBlock.road_at(roads, Vector2(50, 22))
	t.equal([road.p, road.half], [Vector2(50, 10), 3.0], "the carriageway, not the path")
	t.equal(RoadBlock.road_at(roads, Vector2(50, 90)), {}, "no road is near")
	var long := RoadBlock.half_length(road)
	for side: float in [-1.0, 1.0]:
		var half := RoadBlock.half_place(road, side, false)
		t.check(absf(half.basis.x.z) > 0.99 and is_equal_approx(half.basis.determinant(), 1.0), "its beams go across the road")
		t.check(absf(half.origin.z - 10.0) - long / 2.0 > 1.8, "a car fits between the halves")
		var beside := RoadBlock.half_place(road, side, true)
		t.check(absf(beside.origin.z - 10.0) > 3.9 and absf(beside.basis.x.x) > 0.99, "open: it lies beside the road")
	t.check(RoadBlock.boards(long, 1.0).size() > 10, "beams and planks")
	return true


func test_the_card_and_the_missions_never_lie_on_top_of_each_other() -> bool:
	var world := World.new()
	t.root.add_child(world)
	var page := QuestPage.new(world)
	world.add_child(page)
	page._board.size = Vector2(1920, 1080)
	var l := _open()
	l.take(CONVOY)
	page.show_event(l.card_of(l.now, 900.0))
	await (t as SceneTree).process_frame
	t.check(page._event.visible, "alone it shows")
	var rows: Array[Array] = []
	for id in [1, 2]:
		var q := Quests.Quest.new()
		q.id = id
		q.mine = true
		q.data = {"title": "The Last Bus", "text": "Four people wait. ".repeat(6)}
		q.story = 5.0
		q.step = {"text": "Go there. ".repeat(4)}
		rows.append([q, 100.0, ""])
	page.show_cards([rows[0]] as Array[Array])
	for i in 3:
		await (t as SceneTree).process_frame
	var one: Rect2 = page._card_of[1].get_global_rect()
	t.check(page._event.visible and page._event.get_global_rect().position.y >= one.end.y, "below the mission")
	page._board.size.y = 700.0
	page.show_cards(rows)
	t.check(not page._event.visible, "no place for it: it stays away")
	page.show_event({})
	t.equal(page._event, null, "gone")
	_close(l)
	world.queue_free()
	return true
