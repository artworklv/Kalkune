class_name Access
## What the system of the player gives to a person who sees or bears less: the wish for less motion, and a screen reader.
## The page asks the browser and has an element for the words (`web/src/loader.js`); a run without a page asks Godot (AccessKit).

const ASK := -2

## For a test: the answer of the system in a run without a page. 1 = less motion, 0 = motion, −1 = the system does not say; ASK = ask it.
static var system := ASK
static var _said: Label


## The system asks for less motion: nothing sways, slides or pulses by itself.
static func less_motion() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("matchMedia('(prefers-reduced-motion: reduce)').matches", true))
	return (DisplayServer.accessibility_should_reduce_animation() if system == ASK else system) == 1


## The words of a note, a title or a person for a screen reader: the 3D picture says nothing to it. The reader waits for the
## end of what it says now, as with `role="status"` of the page.
static func say(words: String) -> void:
	if words == "":
		return
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").say(words)
		return
	said().text = words


## The line that a screen reader reads when it changes; nobody sees it. Only in a run without a page.
static func said() -> Label:
	if not is_instance_valid(_said):
		_said = Label.new()
		_said.name = "Said"
		_said.accessibility_live = AccessibilityServer.LIVE_POLITE
		_said.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_said.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_said.clip_text = true
		_said.size = Vector2.ONE
		_said.self_modulate.a = 0.0
		(Engine.get_main_loop() as SceneTree).root.add_child(_said)
	return _said
