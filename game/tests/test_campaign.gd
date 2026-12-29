extends RefCounted
## The end of a war (#162) and the journal of the commander (#161): each event of the server, a page that comes late, a server without them.

const Ground := preload("res://tests/front_ground.gd")
const Script_ := preload("res://campaign/campaign.gd")
const Commander_ := preload("res://commander/commander.gd")
const RECORD := {"n": 3, "won": true, "start": 1798000000, "end": 1798900000, "play": 90000, "gate": "ziedoni", "tries": 2, "freed": 31, "lost": 9, "held": 44, "saved": 17, "dead": 12, "commanders": 3,
	"long": {"sec": "manor", "s": 912}, "who": ["Anna", "Jānis", "SuperEdgar"], "people": [{"en": "Marta", "lv": "Marta", "ru": "Марта"}, {"en": "Ivars", "lv": "Ivars", "ru": "Иварс"}]}

var t: Object


func _open(campaign: Variant, more := {}) -> Array:
	var s := Ground.open()
	var c: Node = Script_.new()
	c.open(s)
	var ev := Ground.welcome().merged(more, true)
	if campaign:
		ev.campaign = campaign
	_tell([s, c], ev)
	return [s, c]


func _tell(all: Array, ev: Dictionary) -> void:
	all[0].take(ev)
	all[1].take(ev)


func _close(all: Array) -> void:
	for n: Node in all:
		n.free()


func _state(st: String, more := {}) -> Dictionary:
	return {"t": "campaign", "task": "final", "safe": 23, "need": 23, "st": st}.merged(more, true)


func _said(s: Sectors) -> Array:
	var out := s.watch.said.map(func(x: Dictionary) -> String: return x.get("title", ""))
	s.watch.said.clear()
	return out


func test_a_server_without_a_campaign_shows_nothing() -> bool:
	var stored := Wars.list().duplicate()
	Wars.keep([RECORD])
	var all := _open(null)
	var c: Node = all[1]
	var card := CampaignCard.new()
	card.show_campaign(c, 1, false)
	t.check(c.st == "" and not card.visible and c.map_marks().is_empty() and all[0].rows.values().all(func(s: Sectors.Sector) -> bool: return s.last == ""), "nothing of it")
	t.equal(Wars.list().size(), 1, "the records of an earlier visit stay")
	card.show_campaign(null, 1, false)
	t.check(not card.visible, "a page without the module")
	card.free()
	_close(all)
	Wars.keep(stored)
	return true


func test_each_state_of_the_campaign() -> bool:
	var stored := Wars.list().duplicate()
	var all := _open({"task": "rescue", "safe": 6, "need": 23, "st": "war", "wars": []})
	var s: Sectors = all[0]
	var c: Node = all[1]
	var card := CampaignCard.new()
	for language: String in Ground.LANGS:
		I18n.language = language
		card.show_campaign(c, 1, false)
		t.check("6 / 23" in card.lines and I18n.text("camp.task.rescue") in card.lines, "%s: how far: %s" % [language, card.lines])
	I18n.language = "en"
	t.equal(_said(s), [], "no title for a page that joins")
	_tell(all, _state("open", {"gate": "ziedoni", "why": "open"}))
	t.equal([_said(s), s.row("ziedoni").last, c.map_marks().size()], [["camp.open"], "open", 1], "the gate opens")
	card.show_campaign(c, 1, false)
	t.check(card.lines[-1].begins_with(s.row("ziedoni").name), "the card names it: %s" % card.lines[-1])
	_tell(all, _state("runs", {"gate": "ziedoni", "why": "runs"}))
	t.equal([_said(s), s.row("ziedoni").last], [["camp.runs"], "runs"], "the flare")
	_tell(all, _state("shut", {"gate": "ziedoni", "why": "lost"}))
	t.equal([_said(s), s.row("ziedoni").last], [["camp.lost"], "shut"], "only the gate falls")
	_tell(all, _state("won", {"left": 7200, "why": "won", "record": RECORD}))
	t.equal([_said(s), s.row("ziedoni").last, c.peace(), c.map_marks().size(), Wars.list().size()], [["camp.won"], "", true, 0, 1], "the victory and its record")
	card.show_campaign(c, 3, false)
	t.check("The next war starts in 2 h 0 min" in card.lines, "the peace: %s" % [card.lines])
	Ground.clock += 7100 * 1000
	card.show_campaign(c, 3, false)
	t.check("The next war starts in 1:40" in card.lines, "it counts down")
	Ground.clock += 200 * 1000
	card.show_campaign(c, 3, false)
	t.check(I18n.text("camp.peaceOver") in card.lines, "nobody played: it can start now")
	_tell(all, _state("war", {"safe": 1, "task": "rescue", "why": "next"}))
	t.equal([_said(s), c.peace()], [["camp.next"], false], "the next war")
	# a late page in the peace
	_tell(all, Ground.welcome().merged({"campaign": _state("won", {"left": 600, "wars": [RECORD.merged({"n": 2}, true), RECORD]})}))
	t.equal([_said(s), Wars.list().size()], [["camp.peace"], 2], "a page that comes in the peace")
	card.free()
	_close(all)
	Wars.keep(stored)
	return true


## The gate stays a free sector in the operation: its stage must show all the same, in the order 3, 4, 2.
func test_the_block_leads_through_the_operation() -> bool:
	for language: String in Ground.LANGS:
		I18n.language = language
		var s := Ground.open(language)
		Ground.row(s, "ziedoni", "free")
		var me := Ground.at(s, "ziedoni")
		var block := SectorHud.new()
		s.watch.look(s, me)
		_said(s)
		var see := func(stage: Dictionary) -> Array:
			Ground.clock += 200
			Ground.row(s, "ziedoni", "free", {"stage": stage.merged({"last": true, "zombies": 0, "lives": 0})})
			block.show_state(s.watch.look(s, me))
			return [_said(s), block.words.duplicate()]
		var got: Array = see.call({"n": 3, "holes": [0]})
		t.check(got[0] == ["camp.op"] and I18n.text("war.flare") in got[1], "%s: the flare: %s" % [language, got])
		t.equal(SectorWork.at(s, me), {"id": "ziedoni", "hole": SectorWork.FLARE}, "the use key raises it")
		got = see.call({"n": 3, "holes": [0], "left": 20})
		t.check(got[0] == ["war.saw"] and I18n.text("war.brace") in got[1], "the time to build: %s" % [got])
		got = see.call({"n": 4, "holes": [0], "zombies": 40, "lives": 5})
		t.check(got[0] == ["war.counter"] and I18n.text("war.counter") in got[1], "the counter attack: %s" % [got])
		got = see.call({"n": 2, "holes": [1]})
		t.check(got[0] == ["camp.source"] and I18n.text("camp.source") in got[1], "the source: %s" % [got])
		var p: Array = s.row("ziedoni").breach[0]
		t.equal(SectorWork.at(s, Vector3(p[0], p[1], p[2])), {"id": "ziedoni", "hole": 0}, "the use key shuts it")
		block.marks.free()
		block.free()
		s.free()
	I18n.language = "en"
	return true


func test_the_records_stay_in_the_browser() -> bool:
	var stored := Wars.list().duplicate()
	Wars.keep(range(14).map(func(i: int) -> Dictionary: return RECORD.merged({"n": i + 1}, true)))
	t.equal([Wars.list().size(), Wars.list()[0].n], [10, 5], "the last ten")
	Wars._loaded = false
	Wars._list = []
	t.equal(Wars.list().size(), 10, "after a reload")
	Wars.add(RECORD.merged({"n": 14, "won": false}, true))
	t.check(Wars.list().size() == 10 and not Wars.list()[-1].won, "one record for a war")
	Prefs.put(Wars.STORE, "{\"wars\": [1, {\"n\": 2}, \"x\"]}")
	Wars._loaded = false
	t.equal(Wars.list(), [], "a broken store")
	Wars.keep(stored)
	return true


func test_the_page_of_the_records() -> bool:
	var stored := Wars.list().duplicate()
	var tree := t as SceneTree
	await Wars.load_pictures()
	t.check(Wars.ready(), "the pictures are there")
	for id in Wars.PARTS:
		t.check(Wars.picture(id) != null and Rect2i(Vector2i.ZERO, Wars._sheet.get_size()).encloses(Wars.PARTS[id]), "picture %s" % id)
	var page := WarsPage.new()
	tree.root.add_child(page)
	Wars.keep([])
	page.open()
	t.equal(page._buttons.size(), 0, "no war is over")
	var many := RECORD.merged({"n": 4, "won": false, "since": 1798400000, "gate": "jeruzaleme", "long": {"sec": "strad", "s": 4000}, "who": range(12).map(func(i: int) -> String: return "Longplayername%d" % i),
		"people": range(12).map(func(_i: int) -> Dictionary: return {"en": "Aleksandrs", "lv": "Aleksandrs", "ru": "Александр"})}, true)
	Wars.keep(range(2, 11).map(func(i: int) -> Dictionary: return RECORD.merged({"n": i + 10}, true)) + [RECORD, many])
	for language: String in Ground.LANGS:
		I18n.language = language
		page.open()
		t.equal([page.chosen, page._buttons.size()], [4, 10], "the newest one is open")
		for n: int in [4, 3]:
			page.choose(n)
			await tree.process_frame
			for c: Control in page._sheet.get_children():
				t.check(c.position.y + c.get_combined_minimum_size().y <= page._sheet.size.y + 34.0 and c.position.x + c.get_combined_minimum_size().x <= page._sheet.size.x + 2.0, "%s, war %d: %s is on the page: %s" % [language, n, c.name, c.position + c.get_combined_minimum_size()])
		t.check(page._list.get_combined_minimum_size().y + page._list.position.y < 1080.0, "the list")
		var words := WarsPage.story(RECORD)
		t.check(I18n.text("sector.ziedoni") in words and I18n.text("sector.manor") in words and "{" not in words, "%s: %s" % [language, words])
	I18n.language = "en"
	t.equal(WarsPage.tiles(RECORD).map(func(x: Array) -> int: return x[1]), [31, 44, 9, 17, 12, 3], "the numbers")
	page.free()
	Wars.keep(stored)
	return true


func test_the_names_of_the_sectors_are_those_of_the_data() -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../data/sectors.json"))
	for i in 3:
		I18n.language = Ground.LANGS[i]
		for s: Dictionary in data.sectors:
			t.equal(I18n.text("sector.%s" % s.id), s.name[i], s.id)
	I18n.language = "en"
	return true


## A page over the game goes back to the game, one from the list goes back to the list.
func test_the_page_over_the_game_goes_back_to_it() -> bool:
	var menu: Node = load("res://menu/menu.gd").new()
	var world := World.new()
	var tree := t as SceneTree
	tree.root.add_child(world)
	world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	world.player.add_child(camera)
	world.add_child(world.player)
	tree.root.add_child(menu)
	menu.world = world
	menu._running = true
	menu.open_over_game("wars")
	t.check(menu.open_page == "wars" and not world.player.active, "it stops the player")
	menu._back()
	t.check(menu.open_page == "" and world.player.active, "back in the game")
	menu.pause()
	menu.show_page("wars")
	menu._back()
	t.equal(menu.open_page, "menu", "from the list to the list")
	menu.free()
	world.free()
	return true


# ---------------------------------------------------------------- his journal, the clues, the command post

func test_clues_and_the_command_post() -> bool:
	var s := Ground.open()
	var c: Node = Commander_.new()
	c.open(s)
	var tell := func(ev: Dictionary) -> void:
		s.take(ev)
		c.take(ev)
	tell.call(Ground.welcome().merged({"horde": {"who": "forester", "phase": "build"}}))
	var card := JournalCard.new()
	card.show_journal(c, s, false)
	t.check(not card.visible, "no journal yet")
	var saw := [{"s": "manor", "by": "probe", "at": 10.0, "seen": "weak"}, {"s": "brick", "by": "sound", "at": 20.0, "decoy": true}, {"s": "tower", "by": "fight", "at": 30.0, "seen": "strong"}]
	tell.call({"t": "horde", "who": "forester", "phase": "build", "saw": saw})
	t.equal(_said(s), [], "an entry has no title")
	for language: String in Ground.LANGS:
		I18n.language = language
		card.show_journal(c, s, false)
		var words := " | ".join(card.lines)
		t.check(card.visible and I18n.text("cmd.decoy") in words and I18n.text("cmd.seen.weak") in words and I18n.text("cmd.by.fight") in words and "{" not in words, "%s: %s" % [language, words])
	I18n.language = "en"
	tell.call({"t": "horde", "who": "forester", "phase": "build", "saw": saw, "clues": 1, "why": "clue"})
	t.equal([_said(s), c.clues], [["cmd.clue"], 1], "a clue")
	tell.call({"t": "horde", "who": "forester", "phase": "build", "saw": saw, "clues": 2, "post": "sidings", "why": "post"})
	t.equal([_said(s), s.row("sidings").post, c.legend()], [["cmd.postFound"], true, ["post"] as Array[String]], "the post")
	card.show_journal(c, s, false)
	t.check("His command post: Railway sidings" in card.lines, "in the notebook: %s" % [card.lines])
	t.check(I18n.text("war.post") in FrontCard.content(s, s.row("sidings"), Vector2.ZERO).map(func(r: Array) -> String: return r[0]), "on the card of the sector")
	c.look(s.row("sidings").sp)
	t.equal(s.marks, [["post", s.row("sidings").sp]] as Array[Array], "a mark in the view")
	Ground.row(s, "sidings", "contested")
	Ground.row(s, "sidings", "free")
	s.watch.said.clear()
	tell.call({"t": "horde", "who": "foreman", "phase": "calm", "why": "new"})
	t.equal([_said(s), s.row("sidings").post, c.clues, c.saw], [["cmd.fell"], false, 0, []], "he falls")
	tell.call({"t": "horde", "who": "dispatcher", "phase": "calm", "why": "new"})
	t.equal(_said(s), ["cmd.leaves"], "without the post nobody knows why")
	card.show_journal(c, s, false)
	t.check(not card.visible, "the next one has a new notebook")
	s.number += 1
	tell.call({"t": "horde", "who": "forester", "phase": "calm", "why": "new"})
	t.equal(_said(s), [], "a new war: its own title says that somebody else commands")
	card.free()
	c.free()
	s.free()
	return true
