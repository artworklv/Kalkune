class_name SettingsPage
extends Control
## The settings: the graphics as the breakers of a stair panel with a meter of the frames, sound, mouse, screen,
## language, profile.

signal graphics_changed
signal options_changed
signal language_chosen
signal sign_out
signal forget

const BREAKERS: Array[Array] = [
	["aa", "edge"], ["fxaa", "edge"], ["dynres", "gauge"], ["ao", "ao"], ["shadows", "shadow"], ["bump", "bump"], ["lod", "far"],
	["grass", "grass"], ["trees3d", "tree"], ["ssr", "puddle"], ["bloom", "glow"], ["rays", "rays"], ["dof", "blur"], ["retro", "pixels"],
]
const TABS: Array[Array] = [["gfx", "", "set.gfx"], ["sound", "", "set.sound"], ["mouse", "", "set.mouse"], ["screen", "", "set.screen"], ["front", "", "war.tab"], ["lang", "", "menu.language"], ["profile", "", "profile.title"]]
const MS_MAX := 20.0         ## ms of a frame at the right end of the meter

var set_tab: Callable
var _front_tab: Control
var _pages: Dictionary[String, Control] = {}
var _breakers: Dictionary[String, Breaker] = {}
var _scale: HSlider
var _lines: HSlider
var _presets: Dictionary[WordButton, Dictionary] = {}
var _digits: Array[Label] = []
var _disc: ColorRect
var _ms: Label
var _checks: Dictionary[String, Pill] = {}
var _languages: Dictionary[String, WordButton] = {}
var _profile_name: Label
var _profile_note: Label
var _stats: GridContainer
var _out: WordButton
var _forget: WordButton
var _forget_play: Label
var _forget_ask: Control


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 56)
	Stage.put(self, head, 80, 75)
	var back := Stage.back()
	back.name = "Back"
	head.add_child(back)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 58)
	head.add_child(tabs)
	for t: Array in TABS:
		var page: Control = Control.new() if t[0] == "gfx" else VBoxContainer.new()
		page.mouse_filter = MOUSE_FILTER_IGNORE
		page.add_theme_constant_override("separation", {"lang": 40, "profile": 34}.get(t[0], 50))
		Stage.put(self, page, 80, 246 if t[0] in ["gfx"] else 270)
		_pages[t[0]] = page
	_build_graphics(_pages.gfx)
	_slider(_pages.sound, "set.volume", "volume", 0, 100, 5)
	_slider(_pages.mouse, "set.sens", "sens", 20, 300, 5)
	_slider(_pages.mouse, "set.adsSens", "adsSens", 20, 300, 5)
	_check(_pages.mouse, "set.invertY", "invertY")
	_slider(_pages.screen, "set.hud", "hud", 80, 160, 10)
	_slider(_pages.screen, "set.shake", "shake", 0, 100, 50)
	_check(_pages.screen, "set.splash", "splash")
	_check(_pages.screen, "set.minimap", "minimap")
	_check(_pages.screen, "set.hints", "hints")
	_check(_pages.screen, "set.perf", "perf")
	var front := FrontOptions.new()
	front.changed.connect(options_changed.emit)
	_pages.front.add_child(front)
	for l: Array in I18n.LANGS:
		var b := WordButton.make(l[1], 54, Glyphs.CREAM).as_line()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.pressed.connect(func() -> void:
			I18n.choose(l[0])
			language_chosen.emit())
		_pages.lang.add_child(b)
		_languages[l[0]] = b
	_build_profile(_pages.profile)
	set_tab = Stage.tabs(tabs, TABS, func(id: String) -> void:
		for other in _pages:
			_pages[other].visible = other == id)
	_front_tab = tabs.get_child(TABS.find_custom(func(t: Array) -> bool: return t[0] == "front"))
	show_front(false)
	set_tab.call("gfx")
	_mark_language()
	sync()


## The tab of the front is there only while the server has one.
func show_front(on: bool) -> void:
	_front_tab.visible = on
	if not on and _pages.front.visible:
		set_tab.call("gfx")


func _mark_language() -> void:
	for l in _languages:
		_languages[l].chosen = l == I18n.language


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:      # the first page has the languages too
		_mark_language()


func _slider(box: Control, key: String, option: String, lo: float, hi: float, step: float) -> void:
	var input := Stage.slider(lo, hi, step)
	var n := Stage.slide(key, input, 860)
	input.value = Options.opts[option]
	var output: Label = n.get_meta("output")
	output.text = "%d %%" % input.value
	input.value_changed.connect(func(v: float) -> void:
		output.text = "%d %%" % v
		Options.opts[option] = int(v)
		options_changed.emit())
	box.add_child(n)


func _check(box: Control, key: String, option: String) -> void:
	var n := Pill.make(key, Options.opts[option])
	n.toggled.connect(func(on: bool) -> void:
		Options.opts[option] = on
		options_changed.emit())
	box.add_child(n)
	_checks[option] = n


func _build_graphics(box: Control) -> void:
	var cabinet := Panel.new()
	var steel := Stage.flat(Color("6a6d63"), Color("4a4c45"), 7, 4)
	steel.shadow_color = Color(0, 0, 0, 0.45)
	steel.shadow_size = 16
	cabinet.add_theme_stylebox_override("panel", steel)
	cabinet.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(box, cabinet, 0, 0, 1200, 740)
	for i in BREAKERS.size():
		var name: String = BREAKERS[i][0]
		var b := Breaker.make("gfx.%s" % name, BREAKERS[i][1])
		Stage.put(cabinet, b, 34 + (i % 7) * 163, 32 + (i / 7) * 332)
		b.toggled.connect(func(on: bool) -> void:
			Options.gfx[name] = on
			_changed())
		_breakers[name] = b
	var meter := Panel.new()
	meter.mouse_filter = MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("panel", Stage.flat(Color("1a1c19"), Color("5b5e56"), 6, 8))
	Stage.put(box, meter, 1270, 0, 490, 292)
	var glass := Glyphs.svg("<defs><linearGradient id=\"g\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#050505\"/><stop offset=\"0.5\" stop-color=\"#2b2c29\"/><stop offset=\"1\" stop-color=\"#050505\"/></linearGradient></defs><rect width=\"78\" height=\"104\" rx=\"3\" fill=\"url(#g)\"/>", Vector2(78, 104))
	for i in 3:
		var d := Stage.picture(glass)
		Stage.put(meter, d, 36 + i * 85, 32, 78, 104)
		var digit := Stage.word(d, "-", 88, 0, 4, 78, 600, Color("f4efdc"))
		digit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_digits.append(digit)
	var grey := Color("cfc8b2")
	var unit := Stage.word(meter, "set.fps", 44, 300, 60, 152, 600, grey)
	unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var stripes := "<rect width=\"418\" height=\"38\" rx=\"4\" fill=\"#8f918a\"/>"
	for x in range(5, 418, 10):
		stripes += "<rect x=\"%d\" width=\"5\" height=\"38\" fill=\"#b9bbb3\"/>" % x
	var disc := Stage.picture(Glyphs.svg(stripes, Vector2(418, 38)))
	disc.clip_contents = true
	Stage.put(meter, disc, 36, 164, 418, 38)
	_disc = Stage.rect(disc, Color("b63422"), -13, 0, 26, 38)
	_ms = Stage.word(meter, "set.noFrame", 34, 36, 215, 0, 600, grey)
	_ms.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var limit := Stage.word(meter, "set.limit", 34, 254, 215, 200, 600, grey)
	limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale = Stage.slider(50, 100, 5)
	var slide := Stage.slide("set.scale", _scale, 490)
	Stage.put(box, slide, 1270, 338)
	_scale.value_changed.connect(func(v: float) -> void:
		Options.gfx.scale = int(v)
		_changed())
	_lines = Stage.slider(180, 1080, 30)
	Stage.put(box, Stage.slide("set.retroLines", _lines, 490), 1270, 600)
	_lines.value_changed.connect(func(v: float) -> void:
		Options.gfx.retroLines = int(v)
		_changed())
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 490
	Stage.put(box, row, 1270, 508, 490)
	for p: Array in [["set.low", Options.LOW], ["set.medium", Options.GFX], ["set.high", Options.HIGH]]:
		var b := WordButton.make(p[0], 42, Glyphs.CREAM).as_line()
		b.pressed.connect(func() -> void:
			Options.gfx.merge(p[1], true)
			_changed())
		_presets[b] = p[1]
		if row.get_child_count():
			row.add_spacer(false)
		row.add_child(b)


func _changed() -> void:
	sync()
	graphics_changed.emit()


## The controls show the options.
func sync() -> void:
	for option in _checks:
		_checks[option].button_pressed = Options.opts[option]
	for name in _breakers:
		_breakers[name].set_pressed_no_signal(Options.gfx[name])
		_breakers[name].queue_redraw()
	_scale.set_value_no_signal(Options.gfx.scale)
	(_scale.get_parent().get_meta("output") as Label).text = "%d %%" % Options.gfx.scale
	_lines.set_value_no_signal(Options.gfx.retroLines)
	(_lines.get_parent().get_meta("output") as Label).text = str(Options.gfx.retroLines)
	for b in _presets:
		b.chosen = _presets[b].keys().all(func(k: String) -> bool: return Options.gfx[k] == _presets[b][k])


## Frames in a second and ms of a frame; fps < 0 = the game does not run yet.
func meter(fps: int, ms: float) -> void:
	var text := "---" if fps < 0 else "%03d" % mini(999, fps)
	for i in 3:
		_digits[i].text = text[i]
	_ms.text = I18n.text("set.noFrame") if fps < 0 else I18n.text("set.frame", {"n": roundi(ms)})
	create_tween().tween_property(_disc, ^"position:x", 418.0 * clampf(ms / MS_MAX, 0.0, 1.0) - 13.0, 0.3).set_trans(Tween.TRANS_SINE)


func _build_profile(box: VBoxContainer) -> void:
	_profile_name = Glyphs.label("", 72, 800, Glyphs.PAINT)
	_profile_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	box.add_child(_profile_name)
	_profile_note = _paragraph("", Glyphs.PAINT)
	box.add_child(_profile_note)
	_stats = GridContainer.new()
	_stats.columns = 4
	_stats.add_theme_constant_override("h_separation", 34)
	_stats.add_theme_constant_override("v_separation", 14)
	box.add_child(_stats)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 60)
	box.add_child(row)
	_out = WordButton.make("profile.signOut", 42).as_line()
	_out.pressed.connect(sign_out.emit)
	_forget = WordButton.make("profile.forget", 42).as_line()
	_forget.pressed.connect(func() -> void:
		_forget.visible = false
		_forget_ask.visible = true
		(_forget_ask.get_meta("no") as Button).grab_focus())
	row.add_child(_out)
	row.add_child(_forget)
	_forget_play = _paragraph("profile.forgetPlay", Glyphs.PAINT)
	box.add_child(_forget_play)
	var ask := VBoxContainer.new()
	ask.add_theme_constant_override("separation", 24)
	ask.add_child(_paragraph("profile.forgetAsk", Color("ffb08f")))
	var answers := HBoxContainer.new()
	answers.add_theme_constant_override("separation", 60)
	ask.add_child(answers)
	var no := WordButton.make("profile.forgetNo", 42).as_line()
	no.pressed.connect(func() -> void:
		_forget_ask.visible = false
		_forget.visible = true
		_forget.grab_focus())
	var yes := WordButton.make("profile.forgetYes", 42, Glyphs.RED).as_line()
	yes.pressed.connect(func() -> void:
		_forget_ask.visible = false
		forget.emit())
	answers.add_child(no)
	answers.add_child(yes)
	ask.set_meta("no", no)
	_forget_ask = ask
	box.add_child(ask)


func _paragraph(key: String, color: Color) -> Label:
	var n := Glyphs.label(key, 40, 600, color)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 1100
	return n


## `profile` of the module net or null; `playing` = the pause; `live` = this connection has the profile.
func show_profile(profile: Object, playing: bool, live: bool, alone := false) -> void:
	var on: bool = profile != null and profile.on
	var stats: Dictionary = profile.stats if on and profile.stats else {}
	_profile_name.visible = on
	if on:
		_profile_name.text = " · ".join([profile.name, profile.title].filter(func(s: Variant) -> bool: return s != null and s != ""))
	_profile_note.text = ("" if stats else "profile.noStats") if on else "profile.forgotten" if profile and profile.problem == "forgotten" else "profile.guest"
	if alone:
		_profile_note.text = "net.alone"
	_profile_note.visible = _profile_note.text != ""
	for n in _stats.get_children():
		_stats.remove_child(n)
		n.queue_free()
	for k: String in StartPage.STATS if stats else []:
		_stats.add_child(Glyphs.label("profile.%s" % k, 42, 600, Glyphs.PAINT))
		var value := Glyphs.label(str(int(stats.get(k, 0))), 42, 800, Stage.TEXT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 170
		_stats.add_child(value)
	_stats.visible = not stats.is_empty()
	_out.visible = on and not playing
	_forget.visible = on and live
	_forget_play.visible = on and not live
	_forget_ask.visible = false
