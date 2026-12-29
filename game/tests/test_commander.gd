extends RefCounted
## The commander of the horde (#150): each event of the server, a page that comes late, a server without him, the radio, the marks and the card.

const Ground := preload("res://tests/front_ground.gd")
const Script_ := preload("res://commander/commander.gd")
const CUT := {"t": "roadblock", "a": "manor", "b": "tower", "p": [100.0, -1.0, -400.0], "left": 480}

var t: Object

## The map, the menu, the audio and the page of the people in a world of a test.
class Page:
	extends Node
	var said: Array = []
	var speaking := false

	func speaks() -> bool:
		return speaking

	func show_line(who: String, words: String, radio: bool, sign := "") -> void:
		said.append([who, words, radio, sign])

class People:
	extends Node
	var page := Page.new()

	func shop_open() -> bool:
		return false

class Sound:
	extends Node
	var played: Array[String] = []

	func play(title: String, _at: Variant = null, _level := 1.0) -> void:
		played.append(title)


## [the sectors, the commander] after a `welcome`.
func _open(horde: Variant = {"who": "forester", "phase": "build"}, more := {}) -> Array:
	var s := Ground.open()
	var c: Node = Script_.new()
	c.open(s)
	var ev := Ground.welcome().merged(more, true)
	if horde:
		ev.horde = horde
	_tell([s, c], ev)
	return [s, c]


func _tell(all: Array, ev: Dictionary) -> void:
	all[0].take(ev)
	all[1].take(ev)


func _close(all: Array) -> void:
	all[1].free()
	all[0].free()


func _orders(c: Node) -> Array:
	return c.stats().orders


func test_a_server_without_a_commander_shows_nothing() -> bool:
	var all := _open(null)
	var s: Sectors = all[0]
	var c: Node = all[1]
	Ground.row(s, "manor", "threatened", {"left": 90})
	Ground.row(s, "manor", "assault")
	Ground.row(s, "manor", "held")
	Ground.row(s, "manor", "free")
	_tell(all, {"t": "raid", "id": 3, "p": s.row("brick").breach[0], "n": 5, "left": 10.0})
	c.look(s.row("manor").sp)
	t.equal([c.who, _orders(c), c.map_marks().size(), s.marks.size(), c._signs.size(), c.radio._line], ["", [], 0, 0, 0, []], "nothing of him")
	var card := CommanderCard.new()
	card.show_commander(c, s, false)
	t.check(not card.visible, "no card")
	card.show_commander(null, s, false)
	t.check(not card.visible, "no card without the module")
	card.free()
	# a commander of a newer server, whose name this page does not know
	_tell(all, {"t": "horde", "who": "gardener", "phase": "peak", "why": "new"})
	t.equal(c.who, "", "an unknown one stays silent")
	_close(all)
	return true


func test_a_late_page_knows_what_goes_on() -> bool:
	var ev := Ground.welcome()
	ev.war.rows[3][1] = "threatened"
	ev.war.rows[3][4] = 50
	var all := _open({"who": "foreman", "phase": "peak", "known": true, "nests": ["sidings"]}, {"war": ev.war, "roadblocks": [CUT]})
	var s: Sectors = all[0]
	var c: Node = all[1]
	t.equal([c.who, c.phase, c.known, s.row("sidings").nest, s.row("darza").nest], ["foreman", "peak", true, true, false], "who, his phase, his nest")
	t.equal(_orders(c), [["assault", [ev.war.rows[3][0]], "now"], ["cut", ["manor", "tower"], "now"], ["nest", ["sidings"], "now"]], "what goes on")
	t.equal(c.map_marks(), [{"kind": "cut", "x": 100.0, "z": -400.0}] as Array[Dictionary], "the cut road on the maps")
	t.equal(c.radio._line, [], "no old line")
	# the link comes back to a server without him
	_tell(all, Ground.welcome())
	t.equal([c.who, _orders(c), c.map_marks().size(), s.row("sidings").nest], ["", [], 0, false], "all of it is gone")
	_close(all)
	return true


func test_an_attack_and_its_result() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	Ground.row(s, "manor", "threatened", {"left": 90, "src": "sidings"})
	t.equal(_orders(c), [["assault", ["manor"], "now"]], "it starts")
	Ground.row(s, "manor", "assault")
	Ground.row(s, "manor", "free")
	t.equal(_orders(c), [["assault", ["manor"], "held"]], "beaten")
	Ground.row(s, "manor", "threatened", {"left": 90})
	Ground.row(s, "manor", "assault")
	Ground.row(s, "manor", "held")
	t.equal(_orders(c), [["assault", ["manor"], "lost"], ["assault", ["manor"], "held"]], "lost, the old result stays")
	for id: String in ["brick", "tower", "strad", "lake_road"]:
		Ground.row(s, id, "threatened", {"left": 90})
	t.equal(_orders(c).size(), Script_.ORDERS, "the card has the last ones")
	_close(all)
	return true


func test_a_feint_shows_only_when_the_server_tells_it() -> bool:
	for live: bool in [true, false]:
		var all := _open()
		var s: Sectors = all[0]
		var c: Node = all[1]
		Ground.row(s, "manor", "threatened", {"left": 90})
		var siege := {"t": "siege", "sec": "manor", "kind": "assault", "st": "prep", "wave": 0, "waves": 3, "left": 0, "total": 0, "lives": 3, "next": 90}
		_tell(all, siege)
		t.equal([_orders(c)[0][2], s.row("manor").sign], ["now", ""], "the warning is that of an attack")
		Ground.row(s, "manor", "assault")
		if live:
			_tell(all, siege.merged({"st": "wave", "kind": "feint", "wave": 1}, true))
			t.equal([_orders(c)[0][2], s.row("manor").sign], ["feint", "feint"], "the first hand tells it")
		_tell(all, {"t": "assault_end", "sec": "manor", "won": false, "why": "feint"})
		Ground.row(s, "manor", "free", {"left": 300})
		t.equal(_orders(c), [["assault", ["manor"], "feint"]], "its result")
		t.equal(s.row("manor").sign, "feint", "its mark")
		Ground.clock += Script_.STAYS + 1000
		c.look(Vector3.ZERO)
		t.equal(s.row("manor").sign, "", "the mark goes")
		Ground.row(s, "manor", "threatened", {"left": 90})
		t.equal([s.row("manor").sign, _orders(c)[0][2]], ["", "now"], "the next one is open again")
		_close(all)
	return true


func test_a_cut_road_and_its_end() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	_tell(all, CUT)
	_tell(all, CUT.merged({"left": 470}, true))
	t.equal(_orders(c), [["cut", ["manor", "tower"], "now"]], "one order")
	c.look(Vector3(100, 0, -300))
	t.equal(s.marks, [["cut", Vector3(100, -1, -400)]] as Array[Array], "a mark in the view of who is near")
	c.look(Vector3(100, 0, 0))
	t.equal(s.marks, [] as Array[Array], "none far away")
	_tell(all, CUT.merged({"left": 0}, true))
	t.equal([_orders(c)[0][2], c.map_marks().size()], ["open", 0], "players opened it")
	_tell(all, CUT)
	Ground.clock += 480000
	_tell(all, CUT.merged({"left": 0}, true))
	t.equal(_orders(c)[0][2], "gone", "its time was over")
	_tell(all, CUT.merged({"left": 0}, true))
	t.equal(_orders(c).size(), 2, "the end of a road that nobody saw")
	_close(all)
	return true


func test_a_nest_comes_and_blows_up() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	_tell(all, {"t": "horde", "who": "forester", "phase": "calm", "nests": ["sidings", "darza"]})
	t.equal([s.row("sidings").nest, _orders(c).size()], [true, 2], "two nests")
	c.look(s.row("sidings").sp)
	t.equal(s.marks, [["nest", s.row("sidings").sp]] as Array[Array], "the mark at its strongpoint")
	Ground.row(s, "sidings", "contested")
	c.look(s.row("sidings").sp)
	t.equal(s.marks, [] as Array[Array], "in a stage the holes have the marks")
	_tell(all, {"t": "horde", "who": "forester", "phase": "calm", "nests": ["darza"], "why": "nest"})
	t.check(not s.row("sidings").nest and ["nest", ["sidings"], "blown"] in _orders(c), "destroyed: %s" % [_orders(c)])
	_tell(all, {"t": "horde", "who": "forester", "phase": "calm"})
	t.check(["nest", ["darza"], "gone"] in _orders(c), "gone with its sector")
	_close(all)
	return true


func test_a_probe_a_retreat_and_help() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	var at: Array = s.row("brick").breach[1]
	_tell(all, {"t": "raid", "id": 3, "p": [at[0] + 30.0, at[1], at[2]], "n": 5, "left": 10.0})
	t.equal(_orders(c), [], "another raid is no probe")
	_tell(all, {"t": "raid", "id": 4, "p": at, "n": 5, "left": 10.0})
	_tell(all, {"t": "raid", "id": 4, "p": at, "n": 5, "left": 0.0})
	t.equal([_orders(c), s.row("brick").sign], [[["probe", ["brick"], ""]], "probe"], "a probe")
	c.look(Vector3(at[0], at[1], at[2]))
	t.equal(s.marks.size(), 1, "its place has a mark")
	Ground.clock += 71000
	c.look(Vector3(at[0], at[1], at[2]))
	t.equal(s.marks.size(), 0, "for a minute")
	# he leaves a sector: first its row, then the word
	Ground.row(s, "sidings", "free")
	t.equal(s.row("sidings").sign, "", "only a free sector")
	_tell(all, {"t": "horde", "who": "forester", "phase": "build", "why": "retreat"})
	t.equal([s.row("sidings").sign, _orders(c)[0]], ["left", ["left", ["sidings"], ""]], "he gave it up")
	# help: + 15 in some minutes
	Ground.row(s, "darza", "held", {"S": 40})
	Ground.clock += 150000
	Ground.row(s, "darza", "held", {"S": 50})
	t.equal(s.row("darza").sign, "", "it grows by itself")
	Ground.clock += 150000
	Ground.row(s, "darza", "held", {"S": 55})
	t.equal(s.row("darza").sign, "strong", "help came")
	Ground.row(s, "tirgonu", "held", {"S": 40})
	Ground.clock += 600000
	Ground.row(s, "tirgonu", "held", {"S": 60})
	t.equal(s.row("tirgonu").sign, "", "slowly")
	_close(all)
	return true


func test_a_new_war_and_a_new_commander_start_empty() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	Ground.row(s, "manor", "threatened", {"left": 90})
	_tell(all, {"t": "horde", "who": "foreman", "phase": "build", "why": "new"})
	t.equal([c.who, _orders(c)], ["foreman", []], "the orders of the old one are gone")
	Ground.row(s, "brick", "threatened", {"left": 90})
	_tell(all, {"t": "war", "n": 2, "peace": 600, "why": "won", "rows": Ground.welcome().war.rows})
	t.equal(_orders(c), [], "a new war")
	Ground.row(s, "manor", "free")
	t.equal(_orders(c), [], "and no result of the old one")
	_close(all)
	return true


func test_the_warning_tells_of_the_boss() -> bool:
	for language: String in Ground.LANGS:
		I18n.language = language
		var s := Ground.open(language)
		var me := Ground.at(s, "manor")
		s.watch.look(s, me)
		Ground.clock += 100
		Ground.row(s, "manor", "threatened", {"left": 90})
		s.watch.look(s, me)
		s.watch.said.clear()
		s.take({"t": "siege", "sec": "manor", "kind": "assault", "st": "prep", "wave": 0, "waves": 3, "left": 0, "total": 0, "lives": 3, "next": 90, "chief": true})
		var block := SectorHud.new()
		for i in 3:
			Ground.clock += 100
			block.show_state(s.watch.look(s, me))
		t.check(I18n.text("war.chief") in block.words, "%s: the block: %s" % [language, block.words])
		t.equal(s.watch.said.filter(func(x: Dictionary) -> bool: return x.get("title") == "war.chief").size(), 1, "one title")
		t.check(SectorWatch.HOWL in s.watch.said, "a howl")
		t.check(FrontCard.content(s, s.row("manor"), Vector2.ZERO).any(func(r: Array) -> bool: return r[0] == I18n.text("war.chief")), "the card of the map")
		block.marks.free()
		block.free()
		s.free()
	I18n.language = "en"
	return true


# ---------------------------------------------------------------- the radio

func test_each_line_is_complete_short_and_names_no_place() -> bool:
	var names: Array[String] = []
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../data/sectors.json"))
	for s: Dictionary in data.sectors:
		for name: String in s.name:
			names.append(name.get_slice(",", 0).to_lower())
	var digit := RegEx.create_from_string("\\d")
	var font := Glyphs.font()
	var all := {}
	t.equal(CommanderRadio.data.keys(), Script_.persons.keys(), "a voice for each commander")
	for who: String in CommanderRadio.data:
		t.check(Glyphs.has("cmd_" + who), "the sign of %s" % who)
		for moment: String in ["warning", "won", "lost", "nest", "hello", "road"]:
			var list: Array = CommanderRadio.data[who][moment]
			t.equal(list.size(), 3 if moment == "road" else 6, "%s, %s" % [who, moment])
			for line: Array in list:
				t.equal(line.size(), 3, "three languages")
				for words: String in line:
					var bad := words == "" or words.length() > 110 or digit.search(words) != null or all.has(words) or names.any(func(n: String) -> bool: return n in words.to_lower())
					for c in words:
						bad = bad or not font.has_char(c.unicode_at(0))
					all[words] = true
					t.check(not bad, "%s, %s: %s" % [who, moment, words])
	return true


func test_the_pause_the_wait_and_no_line_twice() -> bool:
	var time := [1000000]
	var radio := CommanderRadio.new()
	radio.clock = func() -> int: return time[0]
	I18n.language = "ru"
	radio.wants("forester", "warning", "a")
	t.equal(radio.next(false), "", "a call for help of the same moment goes first")
	time[0] += CommanderRadio.FIRST
	t.equal(radio.next(true), "", "somebody else speaks")
	time[0] += 10000
	var line := radio.next(false)
	t.check(CommanderRadio.data.forester.warning.any(func(l: Array) -> bool: return l[2] == line), "his line in the language of the player: %s" % line)
	t.equal(radio.next(false), "", "once")
	I18n.language = "en"
	time[0] += CommanderRadio.PAUSE - 1
	radio.wants("forester", "won", "a")
	time[0] += 2000
	t.equal(radio.next(false), "", "nothing in the pause")
	radio.wants("forester", "won", "a")
	time[0] += CommanderRadio.LATE + 1
	t.equal(radio.next(false), "", "an old line does not come")
	var heard: Array[String] = []
	for i in 12:
		radio.wants("forester", "warning", "the same place")
		time[0] += CommanderRadio.FIRST
		heard.append(radio.next(false))
		time[0] += CommanderRadio.PAUSE
	for i in heard.size():
		t.check(heard[i] != "" and not heard[i] in heard.slice(maxi(0, i - CommanderRadio.APART), i), "line %d is another one: %s" % [i, heard[i]])
	var one := CommanderRadio.new()
	var two := CommanderRadio.new()
	for r: CommanderRadio in [one, two]:
		r.clock = radio.clock
		r.wants("foreman", "lost", "foreman lost manor 1")
	t.equal(one._line, two._line, "two pages have the same line")
	return true


func test_he_speaks_beside_the_others_and_the_option_stops_him() -> bool:
	var all := _open()
	var s: Sectors = all[0]
	var c: Node = all[1]
	var world := World.new()
	var people := People.new()
	var sound := Sound.new()
	world.modules[&"people"] = people
	world.modules[&"audio"] = sound
	c._world = world
	var time := [5000000]
	c.radio.clock = func() -> int: return time[0]
	var speaks := func() -> int:
		time[0] += CommanderRadio.FIRST
		c._say()
		time[0] += CommanderRadio.PAUSE
		var n: int = people.page.said.size()
		people.page.said.clear()
		return n
	c._frame_at = Time.get_ticks_msec()
	c._speak("warning", "manor")
	time[0] += CommanderRadio.FIRST
	c._say()
	t.equal([people.page.said[0][0], people.page.said[0][2], people.page.said[0][3], sound.played], ["The Forester", true, "cmd_forester", ["call_radio"] as Array[String]], "his name, his sign, the sound of the radio")
	people.page.said.clear()
	time[0] += CommanderRadio.PAUSE
	people.page.speaking = true
	c._speak("won")
	t.equal(speaks.call(), 0, "a call for help is on the screen")
	people.page.speaking = false
	c.radio.clear()
	Ground.row(s, "brick", "assault")
	c._speak("won")
	t.equal(speaks.call(), 0, "silence in a fight")
	Ground.row(s, "brick", "free")
	c.radio.clear()
	c._frame_at = Time.get_ticks_msec() - Script_.ASLEEP - 1
	c._speak("won")
	t.equal(speaks.call(), 0, "a hidden tab")
	c._frame_at = Time.get_ticks_msec()
	Options.opts.hordeVoice = 1
	c._speak("won")
	t.equal([speaks.call(), sound.played.size()], [1, 1], "text only")
	Options.opts.hordeVoice = 2
	c._speak("lost")
	t.equal(speaks.call(), 0, "off")
	Options.opts.hordeVoice = 0
	c._world = null
	people.page.free()
	people.free()
	sound.free()
	world.free()
	_close(all)
	return true


# ---------------------------------------------------------------- the card

func test_the_card_in_three_languages() -> bool:
	var all := _open({"who": "dispatcher", "phase": "build"})
	var s: Sectors = all[0]
	var c: Node = all[1]
	var card := CommanderCard.new()
	(t as SceneTree).root.add_child(card)
	card.show_commander(c, s, false)
	t.equal(card.lines, ["The horde is led by", "The Dispatcher", "The horde gathers", "Nobody knows his habit yet", "His last orders", "None seen yet"] as Array[String], "a new one")
	t.check(not card.show_commander(c, s, false), "nothing changed")
	_tell(all, CUT)
	_tell(all, {"t": "horde", "who": "dispatcher", "phase": "regroup", "known": true})
	for row: Array in [["en", "He cuts a road before each large attack.", "Clear the road first, or go on foot."], ["lv", "Pirms katra liela uzbrukuma viņš pārgriež ceļu.", "Vispirms atbrīvojiet ceļu vai ejiet kājām."], ["ru", "Перед каждой большой атакой он перекрывает дорогу.", "Сначала очистите дорогу или идите пешком."]]:
		I18n.language = row[0]
		t.check(card.show_commander(c, s, true), "another picture")
		t.check(row[1] in card.lines and row[2] in card.lines and I18n.text("cmd.phase.regroup") in card.lines, "%s: %s" % [row[0], card.lines])
		t.check(card.lines[-1].ends_with(I18n.text("cmd.res.now")), "the order goes on")
		t.equal(card.modulate, CommanderCard.OLD, "grey without a link")
	s.take({"t": "sectors"}.merged(Ground.welcome("ru").sectors))
	t.check(card.show_commander(c, s, false) and s.row("manor").name in card.lines[-1] and "Калкунская" in s.row("manor").name, "the names of another language come later: %s" % card.lines[-1])
	t.equal(c.legend(), ["cut"] as Array[String], "the legend has only what shows")
	I18n.language = "en"
	for key: String in ["phase.empty", "phase.calm", "phase.build", "phase.peak", "phase.regroup", "res.now", "res.held", "res.lost", "res.feint", "res.open", "res.gone", "res.blown", "do.assault", "do.cut", "do.nest", "do.left", "do.probe"]:
		t.check(I18n.has("cmd." + key), key)
	for act: String in CommanderCard.ICONS:
		t.check(Glyphs.has(CommanderCard.ICONS[act]), act)
	for mark: String in FrontSigns.MARKS:
		t.check(Glyphs.has(FrontSigns.MARKS[mark]) and I18n.has("cmd.mark.%s" % mark) and (mark in ["nest", "post", "last"] or I18n.has("war.sign.%s" % mark)), mark)
	card.free()
	_close(all)
	return true
