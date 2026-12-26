class_name Shaders
## The programs of the graphics card that compile beside the game (web/src/shaders.js). A draw call of a program that is not
## ready is left out.

static var view: SubViewport                ## the picture of the world (module `environment`): it rests while the driver works
static var _page: JavaScriptObject


## The programs that the driver still makes; 0 without a page.
static func waiting() -> int:
	if not OS.has_feature("web"):
		return 0
	if _page == null:
		_page = JavaScriptBridge.get_interface("kalkune")
	return int(_page.shaders())


## Waits until everything in the view was drawn with its program. `progress` gets the part 0..1 that is ready.
static func settle(tree: SceneTree, progress := Callable()) -> void:
	var quiet := 0
	var most := 1
	while quiet < 3:                      # a new pass (a shadow, a light) asks for its programs one frame later
		await tree.process_frame
		var left := waiting()
		most = maxi(most, left)
		quiet = 0 if left else quiet + 1
		if view:
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED if left else SubViewport.UPDATE_ALWAYS
		if progress.is_valid():
			progress.call(1.0 - float(left) / most)
