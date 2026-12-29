extends RefCounted
## The block of a sector in the HUD: each row of the table of #111 in 3 languages, its size, its place beside the other parts.

const Ground := preload("res://tests/front_ground.gd")

var t: Object


## What the block says for the manor in a state.
func _say(language: String, set_up: Callable, id := "manor") -> Array[String]:
	I18n.language = language
	var s := Ground.open(language)
	var me := Ground.at(s, id)
	s.watch.look(s, me)
	Ground.clock += 100
	set_up.call(s)
	s.watch.look(s, me)
	Ground.clock += 400
	var block := SectorHud.new()
	block.show_state(s.watch.look(s, me))
	var out := block.words.duplicate()
	block.marks.free()
	block.free()
	s.free()
	I18n.language = "en"
	return out


func test_each_row_of_the_table_in_three_languages() -> bool:
	var fight := {"t": "siege", "sec": "manor", "kind": "assault", "st": "wave", "wave": 2, "waves": 3, "left": 9, "total": 18, "lives": 4}
	var stage := func(x: Dictionary) -> Callable: return func(s: Sectors) -> void: Ground.row(s, "manor", "contested", {"stage": x})
	var cases: Array[Array] = [
		[func(_s: Sectors) -> void: pass, [], [], []],
		[func(s: Sectors) -> void: Ground.row(s, "manor", "threatened", {"left": 72.4}), ["Kalkūni manor", "They are coming", "1:12"], ["Kalkūnes muiža", "Viņi nāk", "1:12"], ["Калкунская мыза", "Они идут", "1:12"]],
		[func(s: Sectors) -> void:
			Ground.row(s, "manor", "assault", {"D": 40})
			s.take(fight), ["Kalkūni manor", "Wave 2 / 3", "Defence", "Lives: 4"], ["Kalkūnes muiža", "2. vilnis no 3", "Aizsardzība", "Dzīvības: 4"], ["Калкунская мыза", "Волна 2 / 3", "Оборона", "Жизней: 4"]],
		[func(s: Sectors) -> void: Ground.row(s, "manor", "assault", {"D": 40}), ["Kalkūni manor", "Under attack", "Defence"], ["Kalkūnes muiža", "Notiek uzbrukums", "Aizsardzība"], ["Калкунская мыза", "Идёт штурм", "Оборона"]],
		[func(s: Sectors) -> void: Ground.row(s, "manor", "held"), ["Kalkūni manor", "Find the holes"], ["Kalkūnes muiža", "Atrodiet alas"], ["Калкунская мыза", "Найдите норы"]],
		[stage.call({"n": 2, "holes": [0, 1]}), ["Kalkūni manor", "Shut the holes", "nearest: 74 m"], ["Kalkūnes muiža", "Aizberiet alas", "tuvākā: 74 m"], ["Калкунская мыза", "Закройте норы", "ближайшая: 74 м"]],
		[stage.call({"n": 3}), ["Kalkūni manor", "Raise the flare at the strongpoint"], ["Kalkūnes muiža", "Izšaujiet raķeti atbalsta punktā"], ["Калкунская мыза", "Запустите ракету в опорном пункте"]],
		[stage.call({"n": 3, "left": 60}), ["Kalkūni manor", "1:00", "Reload and take cover"], ["Kalkūnes muiža", "1:00", "Pārlādējiet un meklējiet aizsegu"], ["Калкунская мыза", "1:00", "Перезарядитесь и найдите укрытие"]],
		[stage.call({"n": 4, "zombies": 9, "lives": 4}), ["Kalkūni manor", "Counter attack", "Lives: 4"], ["Kalkūnes muiža", "Pretuzbrukums", "Dzīvības: 4"], ["Калкунская мыза", "Контратака", "Жизней: 4"]],
		[stage.call({"n": 4, "zombies": 9, "lives": 4, "full": true}), ["Kalkūni manor", "Counter attack", "Lives: 4", "More of them are on the way"], ["Kalkūnes muiža", "Pretuzbrukums", "Dzīvības: 4", "Viņu vēl nāk vairāk"], ["Калкунская мыза", "Контратака", "Жизней: 4", "Подходят новые"]],
		[func(s: Sectors) -> void:
			Ground.row(s, "manor", "assault", {"D": 40})
			s.take({"t": "siege", "sec": "manor", "st": "idle", "why": "lives"}), ["Kalkūni manor", "Under attack", "Defence", "The defence holds on alone"], ["Kalkūnes muiža", "Notiek uzbrukums", "Aizsardzība", "Aizsardzība turas viena pati"], ["Калкунская мыза", "Идёт штурм", "Оборона", "Оборона держится сама"]],
		[stage.call({"n": 3, "wait": 280}), ["Kalkūni manor", "The next flare in 4:40"], ["Kalkūnes muiža", "Nākamā raķete pēc 4:40"], ["Калкунская мыза", "Следующая ракета через 4:40"]],
		[func(s: Sectors) -> void: Ground.row(s, "strad", "threatened", {"left": 90}), ["Strādnieku iela, Randene", "1:30", "700 m · on foot 3:02 · by car 1:16"], ["Strādnieku iela, Randene", "1:30", "700 m · kājām 3:02 · ar auto 1:16"], ["улица Страдниеку, Рандене", "1:30", "700 м · пешком 3:02 · на машине 1:16"]],
	]
	for i in cases.size():
		for k in 3:
			t.equal(_say(Ground.LANGS[k], cases[i][0]), Array(cases[i][k + 1], TYPE_STRING, "", null), "row %d, %s" % [i, Ground.LANGS[k]])
	return true


## The texts of the war exist in each language with the same parameters.
func test_the_texts_have_the_same_keys() -> bool:
	var data: Dictionary = (load("res://menu/lang/war.json") as JSON).data
	var params := func(s: String) -> Array:
		var out := I18n._param.search_all(s).map(func(m: RegExMatch) -> String: return m.get_string())
		out.sort()
		return out
	for key: String in data.en:
		for l: String in ["lv", "ru"]:
			t.check(data[l].has(key) and params.call(data[l][key]) == params.call(data.en[key]), "%s in %s" % [key, l])
	return true


func test_the_block_is_beside_the_other_parts_in_each_language() -> bool:
	var hud: Node = load("res://hud/hud.gd").new()
	var tree: SceneTree = t
	tree.root.add_child(hud)
	for zoom: float in [1.05, 1.0]:      # 1280 × 720 and from 1920 × 1080 on, as Menu.fit
		hud._zoom = zoom
		for language: String in Ground.LANGS:
			I18n.language = language
			var s := Ground.open(language)
			hud.purse(123456, 5000)
			hud._zoom = zoom
			for i in 5:
				hud.feed(["Aleksandrs", &"skull", "Konstantīns"])
			for id in s.rows:
				for state: Dictionary in [{"kind": "warn", "left": 72, "from": s.rows[id].breach}, {"kind": "far", "metres": "3.5 km", "walk": 915, "drive": 380, "left": 88},
						{"kind": "assault", "wave": 2, "waves": 3, "rests": false, "left": 0, "part": 0.5, "lives": 11, "defence": 40, "people": 3}, {"kind": "held", "level": 5, "barred": "behind"}]:
					state.name = s.rows[id].name
					hud.sector.show_state(state)
					hud._place(hud.sector)
					hud._place(hud._purse)
					hud._place(hud._feed)
					var box := Rect2(hud.sector.position, hud.sector.size * zoom)
					for other: Control in [hud._purse, hud._feed]:
						t.check(not box.intersects(Rect2(other.position, other.size * zoom)), "%s %s %s: %s over %s %s" % [language, id, state.kind, box, other.position, other.size * zoom])
					t.check(box.position.x > 50.0 + 460.0 * zoom, "%s %s %s: the list of the quests ends at 510 px, the block begins at %.0f" % [language, id, state.kind, box.position.x])
			s.free()
	hud.sector.narrow = true
	hud.sector.show_state({"kind": "warn", "name": "Kalkūni manor", "left": 72, "from": [[0, 0, 0]]})
	hud._place(hud.sector)
	t.check(hud.sector.position.y + hud.sector.size.y < 60.0, "in the outer view of a vehicle it ends at %.0f of 1080 px" % (hud.sector.position.y + hud.sector.size.y))
	I18n.language = "en"
	hud.free()
	return true


## The bars of a counter attack (#192): a row stays with its boss, also when another one dies or a third page moves it.
func test_each_boss_keeps_its_bar() -> bool:
	var tree: SceneTree = t
	var bars := BossBars.new()
	tree.root.add_child(bars)
	var glutton := {"id": 4, "name": "The Glutton", "hp": 900.0, "max": 1000.0}
	var brute := {"id": 5, "name": "The Brute", "hp": 300.0, "max": 1000.0}
	var weeper := {"id": 6, "name": "The Weeper", "hp": 500.0, "max": 500.0, "shut": true}
	bars.show_list([glutton, brute, weeper])
	t.equal(bars.get_children().map(func(r: BossBars.Row) -> Array: return [r.title.text, r.part, r.shut]), [["The Glutton", 0.9, false], ["The Brute", 0.3, false], ["The Weeper", 1.0, true]], "three bars in the order of their coming")
	var row := bars.get_child(1)
	brute.hp = 200.0
	weeper.shut = false
	bars.show_list([brute, weeper])
	t.check(bars.get_child_count() == 2 and bars.get_child(0) == row, "the row of the Brute is the same one")
	t.equal([row.part, row.want], [0.3, 0.2], "its bar goes on from its own length, not from that of the Glutton")
	t.check(not bars.get_child(1).shut, "red now")
	bars.show_list([brute], true)
	t.check(row.bar.custom_minimum_size == BossBars.SMALL and row.small, "small in an outer view of a vehicle")
	bars.show_list([])
	t.equal(bars.get_child_count(), 0, "none")
	bars.free()
	return true


## The numbers of the bosses go from the server to the block, and away with the stage.
func test_the_block_knows_the_bosses_of_the_counter_attack() -> bool:
	var s := Ground.open("en")
	var me := Ground.at(s, "manor")
	var block := SectorHud.new()
	var shows := func(stage: Dictionary) -> Array:
		Ground.row(s, "manor", "contested", {"stage": stage})
		s.watch.look(s, me)
		Ground.clock += 400
		block.show_state(s.watch.look(s, me))
		return block.bosses_here()
	t.equal(shows.call({"n": 4, "zombies": 9, "lives": 4}), [], "no boss")
	t.equal(shows.call({"n": 4, "zombies": 9, "lives": 4, "boss": [12, 15]}), [12, 15], "two")
	block.show_bosses([{"id": 12, "name": "The Brute", "hp": 1, "max": 2}, {"id": 15, "name": "The Weeper", "hp": 1, "max": 2}])
	t.equal(shows.call({"n": 4, "zombies": 8, "lives": 4, "boss": [15]}), [15], "one died")
	t.equal(shows.call({"n": 3, "wait": 280}), [], "the stage is lost")
	t.equal(block._bosses.get_child_count(), 0, "no bar stays")
	block.marks.free()
	block.free()
	s.free()
	return true


func test_a_mark_is_at_its_place_and_away_from_the_crosshair() -> bool:
	var view := Vector2(1920, 1080)
	var eye := Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	t.check(SectorMarks.place(eye, 70.0, Vector3(0, 1.6, -40), view).distance_to(view / 2.0) < 0.1, "straight ahead")
	t.check(SectorMarks.place(eye, 70.0, Vector3(30, 1.6, 10), view).x > 1800.0, "behind to the right: at the right rim")
	t.check(SectorMarks.place(eye, 70.0, Vector3(-30, 1.6, 10), view).x < 120.0, "… to the left")
	return true


class Ears:
	extends Node
	var heard: Array[String] = []

	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		heard.append(title)


class Sheet:
	extends Node
	var world_shown := true


## The titles that the HUD gets.
class Titles:
	extends Node
	var sector := SectorHud.new()
	var siege := SiegeHud.new()
	var heard: Array[String] = []

	func areas() -> Array[Rect2]:
		return []

	func title(text: String, _mood := "", _sub := "") -> void:
		heard.append(text)

	func away() -> bool:
		return false


func test_news_of_others_wake_nothing_and_the_end_of_a_war_has_the_last_word() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	world.player = player
	world.add_child(player)
	player.set_physics_process(false)
	var hud := Titles.new()
	var s := Ground.open()
	for row: Array in [[&"hud", hud], [&"sectors", s]]:
		world.modules[row[0]] = row[1]
		world.add_child(row[1])
	s.set_process(false)
	s.setup(world)
	player.position = Ground.at(s, "home")
	Ground.row(s, "home", "assault")
	s._process(0.016)
	s.take({"t": "zhurt", "id": 3})
	s.take({"t": "siege", "st": "wave"})
	t.check(not s._news, "events of others")
	var rows: Array = Ground.welcome().war.rows
	for row: Array in rows:
		row[1] = "held"
	s.take({"t": "war", "n": 1, "why": "lost", "rows": rows})
	t.check(s._news, "an event of the war")
	Ground.clock += 16
	s._process(0.016)
	t.equal(hud.heard, ["Home has fallen"] as Array[String], "one title, and it is that of the war")
	for n: Node in [hud.sector.marks, hud.sector, hud.siege]:
		n.free()
	world.free()
	return true


func test_each_sound_has_its_line_and_a_lost_link_hides_the_block() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	tree.root.add_child(world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	world.player = player
	world.add_child(player)
	player.set_physics_process(false)
	var hud: Node = load("res://hud/hud.gd").new()      # without its setup: only its parts
	var ears := Ears.new()
	var s := Ground.open()
	for row: Array in [[&"hud", hud], [&"audio", ears], [&"sectors", s]]:
		world.modules[row[0]] = row[1]
		world.add_child(row[1])
	s.set_process(false)
	s.setup(world)
	var see := func(ms: int) -> void:
		Ground.clock += ms
		s._process(0.016)
	player.position = Ground.at(s, "manor")
	see.call(16)
	t.check(not hud.sector.visible, "the calm")
	Ground.row(s, "manor", "contested", {"stage": {"n": 2, "holes": [1, 1]}})
	see.call(16)
	t.check(hud.sector.visible and hud.sector.marks.visible, "a stage with its marks")
	s.take({"t": "welcome"})
	see.call(16)
	t.check(not hud.sector.visible and not hud.sector.marks.visible, "a new link to a server without a front: both are gone")
	s.take(Ground.welcome())
	see.call(5000)
	Ground.row(s, "manor", "threatened", {"left": 90})
	see.call(16)
	t.check(ears.heard == ["heavy_hit_metal"] and hud.sector.visible and "They are coming" in hud.sector.words, "the bell with its line: %s, %s" % [ears.heard, hud.sector.words])
	Ground.row(s, "manor", "free")
	Ground.row(s, "strad", "threatened", {"left": 90})
	see.call(16)
	see.call(400)
	t.check(ears.heard.size() == 2 and ears.heard[1] == "light_click" and s.row("strad").name in hud.sector.words, "the tick with its line: %s, %s" % [ears.heard, hud.sector.words])
	Ground.row(s, "manor", "assault")
	var sheet := Sheet.new()
	world.modules[&"map"] = sheet
	see.call(200)
	t.check(not hud.sector.visible, "the world map lies over it")
	sheet.world_shown = false
	see.call(200)
	t.check(hud.sector.visible, "the map is shut")
	world.modules.erase(&"map")
	sheet.free()
	s.lose()
	see.call(4000)
	t.check(hud.sector.visible, "4 s without the link: still there")
	see.call(1500)
	t.check(not hud.sector.visible, "after 5 s it is gone")
	world.free()
	return true
