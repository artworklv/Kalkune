extends Node3D
## The page: loads the site, then starts the modules in their order (docs/modules.md).

const MODULES: Array[StringName] = [&"net", &"environment", &"lamps", &"audio", &"fx", &"territory", &"plants", &"destruction", &"glass",
	&"players", &"weapons", &"vehicles", &"garages", &"zombies", &"people", &"hud", &"map", &"menu"]

@onready var player: Player = $Player
@onready var hint: Label = $Hud/Hint

var world: World
var _aimed := -1


func _ready() -> void:
	var began := Time.get_ticks_msec()
	hint.text = "…"
	var pack := Pack.open(await Files.fetch("models", Files.SITE))
	if pack == null:
		hint.text = "The model did not load. Load the page again."
		return
	world = World.new()
	world.name = "World3D"
	world.player = player
	player.world = world
	world.meta = await Files.json("models/k16_meta.json")
	world.kv = await Files.json("models/kvartal.json")
	add_child(world)
	world.site = Site.new()
	world.add_child(world.site)
	await world.site.build(pack)
	var spawn: Dictionary = world.meta.spawn
	player.ladders = Player.ladders_of(world.meta, world.kv)
	player.place(Vector3(spawn.x, spawn.y + 0.05, spawn.z), PI)
	player.site = world.site
	player.active = true
	for title in MODULES:
		var path := "res://%s/%s.gd" % [title, title]
		if not ResourceLoader.exists(path):
			continue
		var node: Node = load(path).new()
		node.name = title
		world.modules[title] = node
		world.add_child(node)
		await node.setup(world)
	world.built.emit()
	hint.text = ""
	Probe.open(world)
	print("site: ready in %d ms" % (Time.get_ticks_msec() - began))


func _process(_delta: float) -> void:
	if world == null or not player.active:
		return
	_aimed = player.aimed_door()
	var land := world.module(&"territory")
	var eye := player.camera.global_position
	hint.text = "E" if _aimed >= 0 or land and not land.usable(eye, eye - player.camera.global_basis.z * Player.REACH).is_empty() else ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("use") and _aimed >= 0:
		world.site.use(_aimed, player.camera.global_position)
