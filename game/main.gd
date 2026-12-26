extends Node3D
## The page: loads the site, then starts the modules in their order (docs/modules.md).

const MODULES: Array[StringName] = [&"net", &"environment", &"lamps", &"audio", &"fx", &"territory", &"plants", &"destruction", &"glass",
	&"players", &"weapons", &"vehicles", &"garages", &"zombies", &"people", &"hud", &"map", &"menu"]

@onready var player: Player = $Player
@onready var hint: Label = $Hud/Hint

var world: World
var _aimed := -1                    ## the door on the view
var _other := {}                    ## another thing that key E uses (`usable` of a module)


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
	_aim()


## What key E uses: the nearest of a door and of the things that the modules find on the view (`usable`).
func _aim() -> void:
	var from := player.camera.global_position
	var to := from - player.camera.global_basis.z * Player.REACH
	var hit := world.ray(from, to)
	_aimed = hit.door if hit else -1
	_other = {}
	var nearest := from.distance_to(hit.position) if hit else Player.REACH
	for title in world.modules:
		var node := world.modules[title]
		if node.has_method("usable"):
			var found: Dictionary = node.usable(from, to)
			if found and found.get("dist", 0.0) <= nearest + 0.1:
				nearest = found.get("dist", 0.0)
				_other = found
				_aimed = -1
	hint.text = "E  %s" % _other.get("text", "") if _other else "E" if _aimed >= 0 else ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and player.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif player.active and event.is_action_pressed("use"):
		if _aimed >= 0:
			world.site.use(_aimed, player.camera.global_position)
		elif _other.get("use") is Callable and not _other.get("wait", false):
			_other.use.call()
