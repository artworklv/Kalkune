extends Node3D
## The page: loads the site and puts the player into the yard.

@onready var player: Player = $Player
@onready var hint: Label = $Hud/Hint

var site: Site
var _aimed := -1


func _ready() -> void:
	var began := Time.get_ticks_msec()
	hint.text = "…"
	var data := await Files.fetch("models", Files.SITE)
	var pack := Pack.open(data)
	if pack == null:
		hint.text = "The model did not load. Load the page again."
		return
	var meta: Dictionary = await Files.json("models/k16_meta.json")
	var kv: Dictionary = await Files.json("models/kvartal.json")
	site = Site.new()
	add_child(site)
	await site.build(pack)
	player.ladders = Player.ladders_of(meta, kv)
	player.place(Vector3(meta.spawn.x, meta.spawn.y + 0.05, meta.spawn.z), PI)
	player.site = site
	player.active = true
	hint.text = ""
	print("site: ready in %d ms" % (Time.get_ticks_msec() - began))


func _process(_delta: float) -> void:
	if site == null or not player.active:
		return
	_aimed = player.aimed_door()
	hint.text = "E" if _aimed >= 0 else ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("use") and _aimed >= 0:
		site.use(_aimed, player.camera.global_position)
