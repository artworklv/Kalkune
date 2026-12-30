extends SceneTree
## Run from tools/specialist_drops.mjs. Use each frame interval six times
## per piece, first on level ground and then on different inclined planes.

const DELTAS := [0.0069, 0.0083, 0.01667, 0.025, 0.0333, 0.04, 0.08, 0.107]

var gib: GDScript
var rng := RandomNumberGenerator.new()
var gap := 0.0
var count := 0
var slowest := 0.0


func _initialize() -> void:
	await process_frame
	# Load these after the game autoloads, as tests/run.gd does.
	gib = load("res://zombies/horde.gd").Gib
	var piece_script: GDScript = load("res://zombies/specialist_piece.gd")
	var roles: Dictionary = load("res://zombies/specialists.gd").ROLES
	var dir := OS.get_cmdline_user_args()[0]
	for incline in [false, true]:
		rng.seed = 20261230
		slowest = 0.0
		for id: String in roles:
			var pack := Pack.open(FileAccess.get_file_as_bytes(dir.path_join(id + ".pack")))
			for entry: Dictionary in pack.doc.fragments:
				var piece: Object = piece_script.new(pack, entry, ShaderMaterial.new())
				for i in 48:
					if not _throw(piece, DELTAS[i % DELTAS.size()], incline):
						printerr("No stable contact for ", id, " piece ", pack.doc.fragments.find(entry), " throw ", i)
						quit(1)
						return
		print("Slope " if incline else "Flat ", "slowest landing ", snappedf(slowest, 0.001), " s, max error ", gap * 1000.0, " mm")
	print("PASS ", count, " drops")
	quit()


func _throw(piece: Object, dt: float, incline: bool) -> bool:
	count += 1
	var g: Object = gib.new()
	if incline:
		g.surface = Plane(Vector3(rng.randf_range(-0.21, 0.21), 1, rng.randf_range(-0.21, 0.21)).normalized(), 0.0)
	g.at = Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)), Vector3(0, 1.9, 0))
	g.velocity = Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(1.0, 3.8), rng.randf_range(-2.5, 2.5))
	g.turn = Vector3(rng.randf_range(-10, 10), rng.randf_range(-10, 10), rng.randf_range(-10, 10))
	var bounced := false
	for i in int(20.0 / dt):
		bounced = piece.move(g, dt) or bounced
		if g.still:
			slowest = maxf(slowest, (i + 1) * dt)
			break
	if not (g.still and bounced and g.at.is_finite()):
		return false
	var lowest := INF
	for v in piece.vertices:
		lowest = minf(lowest, g.surface.distance_to(g.at * v))
	gap = maxf(gap, absf(lowest))
	return gap < 0.0001
