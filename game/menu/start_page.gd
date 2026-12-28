class_name StartPage
extends Control
## The door of a flat: the look behind the peephole, the name and the code word on brass plates, the list painted on the
## wall. In the pause the list stands alone over the picture of the game.

signal play(name: String, code: String)
signal spectate
signal pressed(what: String)      ## resume, kit, siege, restore, page:<id>, sign_out, page:settings:profile
signal look_changed

const LEFT := Vector2(1150, 646)
const REFUSED := 0.4              ## s
const STATS: Array[String] = ["kills", "heads", "deaths", "waves", "sieges", "quests", "best"]

var name_input: LineEdit
var code_input: LineEdit
var looks: Array = []             ## the Russian names of chars_meta.json
var look := 0:
	set(value):
		look = posmod(value, faces.size()) if faces else value
		if faces:
			_face.texture = faces[look]
			_face.tooltip_text = I18n.named(looks[look]) if look < looks.size() else ""
var faces: Array[Texture2D] = []

var _scene := Control.new()
var _back := TextureRect.new()
var _fields := Control.new()
var _face := TextureRect.new()
var _peephole := ShaderMaterial.new()
var _number: Label
var _bar: ColorRect
var _bar_box: ColorRect
var _name_box := Control.new()
var _code_box: Control
var _alone: Label                 ## in place of the name and the code word
var _eye: Button
var _about: Label
var _problem: Label
var _signed: VBoxContainer
var _signed_name: Label
var _list := Lines.new()
var _langs := Lines.new()
var _join := Lines.new()
var _net_status: Label
var _status: Label
var _buttons: Dictionary[String, WordButton] = {}
var _paused_only: Array[Control] = []
var _part := 0.0                  ## of the load
var _refused := 0.0               ## s: the plate of the name still shakes


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(self, _scene, 0, 0, 1920, 1080)
	_scene.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_scene, _back, 0, 0, 1920, 1080)
	var green := Color("1f3d28")
	var street := Stage.word(_scene, "Kalkūnes iela", 56, 1150, 521, 0, 600, green)
	street.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_number = Stage.word(_scene, "16", 420, 1480, 0, 0, 800, green)
	_bar_box = Stage.rect(_scene, Color.TRANSPARENT, 1086, 617, 834, 14)
	_bar = Stage.rect(_scene, Glyphs.BRASS, 1086, 617, 0, 14)
	_build_door()
	_build_list()
	Stage.put(self, _langs, LEFT.x, 668)
	_langs.visible = false


func _build_door() -> void:
	var door := Control.new()
	door.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_scene, door, 453, 278, 604, 802)
	_peephole.shader = load("res://menu/peephole.gdshader")
	_face.material = _peephole
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.texture = Glyphs.svg("<rect width=\"4\" height=\"4\" fill=\"#1a100b\"/>", Vector2(4, 4))
	Stage.put(door, _face, 147, -8, 300, 300)
	_fields.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(door, _fields, 0, 0, 604, 802)
	for side: int in [-1, 1]:
		var b := Stage.icon_button("left", 60, Color("d8b56c"))
		b.icon = Glyphs.svg("<path d=\"%s\" fill=\"none\" stroke=\"#fff\" stroke-width=\"8\"/>" % ("M28 6L8 31l20 25" if side < 0 else "M6 6l20 25L6 56"), Vector2(34, 62))
		b.add_theme_color_override("icon_hover_color", Color("fff0c8"))
		b.tooltip_text = "menu.lookPrev" if side < 0 else "menu.lookNext"
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var pad := StyleBoxEmpty.new()
			pad.set_content_margin_all(20)
			b.add_theme_stylebox_override(state, pad)
		Stage.put(_fields, b, 92 if side < 0 else 438, 92, 74, 102)
		b.pressed.connect(func() -> void:
			look += side
			look_changed.emit())
	_name_box.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_fields, _name_box, 112, 292, 380, 124)
	Stage.put(_name_box, Stage.plate(380, 124, true), 0, 0, 380, 124)
	name_input = Stage.field("menu.name", 60, 16)
	Stage.put(_name_box, name_input, 0, 0, 380, 124)
	_code_box = Control.new()
	_code_box.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_fields, _code_box, 112, 440, 380, 88)
	Stage.put(_code_box, Stage.plate(380, 88, false), 0, 0, 380, 88)
	code_input = Stage.field("profile.code", 42, 64)
	code_input.secret = true
	code_input.secret_character = "•"
	for state: String in ["normal", "read_only", "focus"]:      # the letters stay beside the eye, the frame goes round the plate
		var box := code_input.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_left = 68
		box.content_margin_right = 68
		code_input.add_theme_stylebox_override(state, box)
	Stage.put(_code_box, code_input, 0, 0, 380, 88)
	_eye = Stage.icon_button("eye", 44, Color("2c1c08"))
	_eye.tooltip_text = "profile.show"
	_eye.modulate.a = 0.55
	Stage.put(_code_box, _eye, 322, 22, 44, 44)
	_eye.pressed.connect(func() -> void:
		show_code(code_input.secret)
		code_input.grab_focus())
	_problem = _note(36, Color("ffb08f"))
	_about = _note(30, Color("ecd9ae"))
	_about.text = "profile.about"
	_alone = _note(40, Color("ecd9ae"))
	_alone.text = "net.alone"
	_alone.position.y = 330
	_alone.visible = false
	_signed = VBoxContainer.new()
	_signed.add_theme_constant_override("separation", 14)
	Stage.put(_fields, _signed, 52, 440, 500)
	_signed_name = Glyphs.label("", 34, 600, Color("ecd9ae"))
	_signed_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_signed_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_signed_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_signed_name.custom_minimum_size.x = 500
	_signed.add_child(_signed_name)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	_signed.add_child(row)
	for what: Array in [["profile.title", "page:settings:profile"], ["profile.signOut", "sign_out"]]:
		var b := WordButton.make(what[0], 34, Color("ecd9ae")).as_line()
		b.pressed.connect(pressed.emit.bind(what[1]))
		row.add_child(b)
	_signed.visible = false
	name_input.text_submitted.connect(func(_t: String) -> void: _submit())
	code_input.text_submitted.connect(func(_t: String) -> void: _submit())


func _note(px: int, color: Color) -> Label:
	var n := Glyphs.label("", px, 600, color, true)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Stage.put(_fields, n, 52, 550, 500, 200)
	return n


func _build_list() -> void:
	Stage.put(self, _list, LEFT.x, LEFT.y, 700)
	_net_status = _line(Color("ffb08f"))
	_status = _line(Glyphs.PAINT)
	_add("resume", "menu.resume", true, _list)
	_list.add_child(_join)
	_add("play", "menu.play", true, _join).pressed.connect(_submit)
	_add("spectate", "menu.spectate", false, _join).pressed.connect(spectate.emit)
	_add("kit", "menu.kit", false, _list)
	_add("page:controls", "menu.controls", false, _list)
	_add("page:settings", "menu.settings", false, _list)
	_add("page:envpage", "menu.env", false, _list)
	_add("siege", "siege.start", false, _list)
	_add("restore", "menu.restore", false, _list)
	_paused_only = [_buttons["kit"], _buttons["page:envpage"]]


func _line(color: Color) -> Label:
	var n := Glyphs.label("", 35, 600, color)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 700
	n.visible = false
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.add_child(n)
	return n


func _add(id: String, key: String, first: bool, box: Container) -> WordButton:
	var b := WordButton.make(key, 104 if first else 56, Stage.TEXT if first else Glyphs.PAINT, 800 if first else 600).as_list()
	_buttons[id] = b
	box.add_child(b)
	if id not in ["play", "spectate"]:
		b.pressed.connect(pressed.emit.bind(id))
	return b


## The pictures of ui/ and the names of the looks.
func dress(door: Texture2D, pictures: Array[Texture2D], names: Array, chosen: int) -> void:
	_back.texture = door
	faces = pictures
	looks = names
	look = chosen if chosen < faces.size() else 0


## The door covers the window from its bottom; it and the list stay in the window. In a pause there is no door: only the list counts.
func fit(view: Vector2, paused: bool) -> void:
	var cover := minf(view.x / 840.0, view.y / 1080.0) if paused else maxf(view.x / 1920.0, view.y / 1080.0)
	scale = Vector2(cover, cover)
	position = Vector2.ZERO if paused else Vector2(minf(0.0, maxf(view.x - 1920.0 * cover, view.x / 2.0 - 1050.0 * cover)), view.y - 1080.0 * cover)
	var wide := view.x / view.y
	var px := 230 if wide >= 2.0 else 420
	_number.add_theme_font_size_override("font_size", px)
	_number.size = Vector2.ZERO
	_number.position = Vector2(1610 if wide >= 2.0 else 1300 if wide <= 1.5 else 1480, (330 if wide >= 2.0 else 150) + (0.8 * px - _number.get_minimum_size().y) / 2.0)
	_scene.visible = not paused
	_list.position = Vector2(130, 270) if paused else LEFT
	for id: String in _buttons:
		var b := _buttons[id]
		var base := 64 if paused else 56
		b.add_theme_font_size_override("font_size", roundi(1.85 * base) if b.heavy else base)
		b.set_meta("line", 1.85 * base * 0.98 + 8.0 if b.heavy else base * (1.28 if paused else 1.16))
	for n in _paused_only:
		n.visible = paused
	if not paused:
		_buttons["siege"].visible = false
		_buttons["restore"].visible = false


## The buttons of this moment of the game.
func show_buttons(resume: String, joinable: bool, kit: bool, siege: String, restore: bool) -> void:
	_buttons["resume"].visible = resume != ""
	if resume:
		_buttons["resume"].text = resume
	_join.visible = joinable
	for n: LineEdit in [name_input, code_input]:
		n.editable = joinable and not (n == name_input and _signed.visible)
		n.focus_mode = FOCUS_ALL if n.editable else FOCUS_NONE
	_buttons["kit"].disabled = not kit
	_buttons["siege"].visible = siege != ""
	_buttons["siege"].text = "siege.stop" if siege == "stop" else "siege.start"
	_buttons["restore"].visible = restore


## A message over the list: `net` = red, of the connection.
func say(key: String, params: Dictionary = {}, net := false) -> void:
	var n := _net_status if net else _status
	n.text = I18n.text(key, params) if key else ""
	n.visible = key != ""
	n.set_meta("said", [key, params])


func progress(part: float) -> void:
	_bar.custom_minimum_size.x = 0
	_part = clampf(part, 0.0, 1.0)


func _process(delta: float) -> void:
	_bar.size.x = lerpf(_bar.size.x, 834.0 * _part, 1.0 - exp(-15.0 * delta))
	if _refused > 0.0:
		_refused = maxf(0.0, _refused - delta)
		_name_box.position.x = 112.0 + 14.0 * _refused / REFUSED * sin(_refused * 45.0)


func show_code(on: bool) -> void:
	code_input.secret = not on
	_eye.modulate.a = 1.0 if on else 0.55


## The profile on the door: `profile` of the module net, or null. `alone` = no server can check a name or a code word.
func show_profile(profile: Object, alone := false) -> void:
	_alone.visible = alone
	_name_box.visible = not alone
	if alone:
		_code_box.visible = false
		_signed.visible = false
		_problem.visible = false
		_about.visible = false
		return
	var on: bool = profile != null and profile.on
	var problem: String = profile.problem if profile else ""
	if on:
		name_input.text = profile.name
	name_input.editable = not on
	name_input.focus_mode = FOCUS_NONE if on else FOCUS_ALL      # after a sign-out he can type another name at once
	_code_box.visible = not on
	_signed.visible = on
	_signed_name.text = I18n.text("profile.signedIn", {"name": name_input.text}) if on else ""
	complain("profile.%s" % problem if problem else "")
	_about.visible = not on and problem == ""


## Play without a name: the plate shakes, and the line over Play says why.
func refuse_name() -> void:
	say("menu.noName", {}, true)
	_refused = REFUSED
	name_input.grab_focus()


func complain(key: String) -> void:
	_problem.text = key
	_problem.visible = key != ""
	_about.visible = key == "" and not _signed.visible and not _alone.visible


func _submit() -> void:
	play.emit(name_input.text.strip_edges(), code_input.text)


## The first page of a new player: only the languages on the wall.
func ask_language(done: Callable) -> void:
	_fields.visible = false
	_list.visible = false
	_peephole.set_shader_parameter("shut", true)
	_langs.visible = true
	for l: Array in I18n.LANGS:
		var b := WordButton.make(l[1], 92, Stage.TEXT, 800).as_list()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.set_meta("line", 92 * 1.16)
		b.pressed.connect(func() -> void:
			I18n.choose(l[0])
			_fields.visible = true
			_list.visible = true
			_langs.visible = false
			_peephole.set_shader_parameter("shut", false)
			for n in _langs.get_children():
				n.queue_free()
			done.call())
		_langs.add_child(b)
		if l[0] == I18n.language:
			b.grab_focus.call_deferred()


func first() -> Control:
	for id: String in ["resume", "play"]:
		if _buttons[id].is_visible_in_tree():
			return name_input if id == "play" and name_input.text == "" and _name_box.visible else _buttons[id]
	return _buttons["page:controls"]


func button(id: String) -> WordButton:
	return _buttons[id]


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _status:
		for n: Label in [_status, _net_status]:
			var said: Array = n.get_meta("said", ["", {}])
			n.text = I18n.text(said[0], said[1]) if said[0] else ""
		look = look
		if _signed.visible:
			_signed_name.text = I18n.text("profile.signedIn", {"name": name_input.text})
