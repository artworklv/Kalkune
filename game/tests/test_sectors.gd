extends RefCounted
## The module `sectors`: the rows of the server, the clock, the front line, and what SectorWatch selects for the HUD.

const Ground := preload("res://tests/front_ground.gd")

var t: Object


func test_the_rows_of_the_join_and_each_change() -> bool:
	var s := Ground.open()
	t.equal([s.rows.size(), s.edges.size()], [29, 69], "sectors and borders")
	t.equal([s.row("manor").st, s.row("manor").defence, s.row("sidings").st, s.row("sidings").live, s.row("lake").live], ["free", 60, "held", true, false], "states, and which fights can be played")
	var told: Array[String] = []
	s.changed.connect(func(id: String) -> void: told.append(id))
	Ground.row(s, "brick", "threatened", {"S": 45, "D": 55, "left": 90, "src": "tirgonu", "by": 2})
	var b := s.row("brick")
	t.equal([told, b.st, b.strength, b.defence, b.src, b.by], [["brick"], "threatened", 45, 55, "tirgonu", 2], "one changed row")
	Ground.row(s, "atlantis", "held")
	t.equal([told.size(), s.rows.size()], [1, 29], "a sector that this page does not know")
	var again := Ground.welcome("ru")
	again.sectors.t = "sectors"
	s.take(again.sectors)
	t.equal([s.row("brick").st, s.row("brick").name.contains("завод")], ["threatened", true], "another language: the state stays")
	s.take({"t": "welcome"})
	t.equal(s.rows.size(), 0, "a server without sectors")
	t.equal(s.sector_at(Vector3.ZERO), "", "… has no sector anywhere")
	s.free()
	return true


func test_the_clock_after_a_hidden_tab_and_a_lost_link() -> bool:
	var s := Ground.open()
	Ground.row(s, "brick", "threatened", {"left": 90})
	Ground.clock += 60000
	t.check(absf(s.left(s.row("brick").until) - 30.0) < 0.01, "60 s later without a frame: 30 s are left")
	s.lose()
	Ground.clock += 20000
	t.check(absf(s.left(s.row("brick").until) - 30.0) < 0.01, "without the link the clock stands")
	s.take(Ground.welcome())
	t.equal([s.lost_at, s.row("brick").st], [-1, "free"], "the new join replaces all rows")
	s.free()
	return true


func test_the_sector_of_a_place() -> bool:
	var s := Ground.open()
	for id in s.rows:
		t.equal(s.sector_at(s.rows[id].sp), id, "the strongpoint of %s" % id)
	s.free()
	return true


func _front(s: Sectors) -> Array:
	var out := s.front().map(func(e: Array) -> String: return "%s>%s" % [e[0], e[1]])
	out.sort()
	return out


## The borders of the list between two sets, written out by hand from `edges`.
func test_the_front_line_in_three_examples() -> bool:
	var s := Ground.open()
	for id in s.rows:
		Ground.row(s, id, "held")
	Ground.row(s, "home", "free")
	t.equal(_front(s), ["home>jubilejas", "home>lake_road", "home>manor", "home>south_field", "home>strad", "home>tower"], "only home is free")
	Ground.row(s, "manor", "assault")
	var two := _front(s)
	t.check(not "home>manor" in two and "manor>sidings" in two and "manor>brick" in two and "home>tower" in two, "a sector under attack is still ours: %s" % [two])
	for id in s.rows:
		Ground.row(s, id, "free")
	Ground.row(s, "lielaa", "contested")
	t.equal(_front(s), ["aptiekas>lielaa", "jeruzaleme>lielaa"], "a contested sector is still theirs")
	Ground.row(s, "lielaa", "free")
	t.equal(_front(s), [], "all free: no line")
	s.free()
	return true


func test_what_can_be_taken_back() -> bool:
	var s := Ground.open()
	t.equal(s.barred(s.row("sidings")), "", "beside the manor")
	t.equal(s.barred(s.row("lake")), "later", "not in the playable list")
	for id: String in ["manor", "tower", "strad"]:
		Ground.row(s, id, "held")
	t.equal(s.barred(s.row("darza")), "behind", "no free neighbour")
	s.free()
	return true


func test_a_border_counts_after_three_seconds_or_fifteen_metres() -> bool:
	var s := Ground.open()
	var w := s.watch
	var home := s.row("home").seed
	var manor := s.row("manor").seed
	var over := (manor - home).normalized()
	var line := (home + manor) / 2.0
	var go := func(by: float) -> Dictionary:
		var p := line + over * by
		return w.look(s, Vector3(p.x, 0, p.y))
	t.equal(go.call(-20.0), {}, "in the calm nothing shows")
	Ground.clock += 500
	t.equal([go.call(2.0), w.here], [{}, "home"], "2 m behind the border")
	Ground.clock += 1000
	go.call(-2.0)
	Ground.clock += 2500
	go.call(2.0)
	t.equal(w.here, "home", "he goes to and fro on the border")
	Ground.clock += 3000
	t.equal([go.call(2.0).get("kind"), w.here], ["enter", "manor"], "3 s inside")
	Ground.clock += 3100
	t.equal(go.call(2.0), {}, "the name is gone after 3 s")
	t.equal([go.call(-15.5).get("kind"), w.here], ["enter", "home"], "15 m inside: at once")
	s.free()
	return true


func test_two_warnings_give_one_far_line_and_the_nearer_one() -> bool:
	var s := Ground.open()
	var w := s.watch
	var me := Ground.at(s, "home")
	w.look(s, me)
	Ground.clock += 100
	Ground.row(s, "strad", "threatened", {"left": 90})
	Ground.row(s, "tower", "threatened", {"left": 90})
	var kinds: Array = []
	var ids: Array = []
	var ticks := 0
	me.x += 150.0      # the tower is farther than its live radius
	for i in 100:      # 10 s
		Ground.clock += 100
		var x := w.look(s, me)
		if x and not x.id in ids:
			ids.append(x.id)
			kinds.append(x.kind)
		ticks += w.said.size()
		w.said.clear()
	t.equal([kinds, ids, ticks], [["far"], ["tower"], 1], "one line, the nearer one, one sound")
	Ground.clock += 1500
	w.look(s, me)
	Ground.clock += 1500
	t.equal(w.look(s, me), {}, "gone after 12 s")
	for i in 12:
		Ground.clock += 1500
		w.look(s, me)
	t.equal(w.look(s, me).get("id"), "strad", "the other one 30 s after the first")
	s.free()
	return true


func test_the_choice_of_the_far_warnings() -> bool:
	for row: Array in [[0, true, true], [1, true, false], [2, false, false]]:
		for far: Array in [["brick", row[1]], ["lake_road", row[2]]]:
			var s := Ground.open()
			var me := Ground.at(s, "jubilejas")      # a neighbour of the brick works, not of the lake road
			s.watch.look(s, me, false, row[0])
			Ground.row(s, far[0], "threatened", {"left": 90})
			s.watch.look(s, me, false, row[0])
			Ground.clock += 400
			t.equal(not s.watch.look(s, me, false, row[0]).is_empty(), far[1], "option %d, %s" % [row[0], far[0]])
			s.free()
	return true


func test_a_hidden_tab_and_a_late_join_make_no_old_sound() -> bool:
	var s := Ground.open()
	Ground.row(s, "manor", "threatened", {"left": 90, "src": "sidings"})
	var me := Ground.at(s, "manor")
	t.equal([s.watch.look(s, me).left, s.watch.said], [90, []], "the join in a warning: the block, no bell")
	Ground.clock += 40000
	var x := s.watch.look(s, me)
	t.equal([x.kind, x.left, s.watch.said], ["warn", 50, []], "hidden for 40 s: the countdown is right")
	Ground.clock += 40000
	Ground.row(s, "manor", "held")
	s.watch.look(s, me)
	t.equal(s.watch.said, [], "lost while the tab was hidden: no title of the past")
	s.free()
	return true


func test_titles_and_bell_only_where_the_player_is() -> bool:
	for row: Array in [["contested", "free", "war.freed"], ["assault", "free", "war.holds"], ["assault", "held", "war.lost"], ["free", "threatened", "bell"], ["threatened", "free", ""], ["contested", "held", ""]]:
		for near: bool in [true, false]:
			var s := Ground.open()
			var me := Ground.at(s, "manor" if near else "strad")
			Ground.row(s, "manor", row[0])
			s.watch.look(s, me, false, 2)
			Ground.clock += 100
			Ground.row(s, "manor", row[1], {"left": 90 if row[1] == "threatened" else 0})
			s.watch.look(s, me, false, 2)
			var got: Array = s.watch.said.map(func(x: Dictionary) -> String: return x.get("title", "bell" if x == SectorWatch.BELL else "?"))
			t.equal(got, [row[2]] if near and row[2] else [], "%s -> %s, near %s" % [row[0], row[1], near])
			s.free()
	return true


func test_the_most_urgent_thing_shows() -> bool:
	var s := Ground.open()
	var me := (Ground.at(s, "home") + Ground.at(s, "jubilejas")) / 2.0
	Ground.row(s, "home", "threatened", {"left": 60})
	t.equal(s.watch.look(s, me).id, "home", "a warning")
	Ground.row(s, "jubilejas", "assault", {"D": 40})
	t.equal(s.watch.look(s, me).id, "jubilejas", "an assault in the live radius counts more")
	t.equal(s.watch.look(s, me, true), {}, "a great siege has its own block")
	s.free()
	return true


func test_the_last_stand_and_the_end_of_a_war() -> bool:
	var s := Ground.open()
	var me := Ground.at(s, "home")
	s.watch.look(s, me)
	s.take({"t": "war", "n": 1, "peace": 0, "why": "stand", "stand": 300})
	t.equal(s.watch.look(s, me), {"kind": "stand", "left": 300}, "the countdown")
	s.take({"t": "war", "n": 1, "peace": 0, "why": "off"})
	t.equal(s.watch.look(s, me), {}, "… stops")
	var rows: Array = Ground.welcome().war.rows
	s.take({"t": "war", "n": 2, "peace": 7200, "why": "won", "rows": rows})
	t.equal([s.number, s.left(s.peace_until), s.watch.said[0].title], [2, 7200.0, "war.won"], "the next war")
	s.free()
	return true
