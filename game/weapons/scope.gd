class_name Scope
extends SubViewport
## The magnifying sights (PSO-1, ACOG, NSPU) as a picture in the picture (scope.js): a second camera at the eye lens draws
## the world, lens.gdshader shows it on the lens. It draws only while the scope is at the eye.

const NIGHT_GAIN := 12.0
const VIEW_FIELD := 24.0          ## degrees: a field of 6 degrees counts as 4 times

var camera := Camera3D.new()
var material := ShaderMaterial.new()
var lens: Node3D
var active := false:
	set(on):
		if on and not active:
			_dress()
		active = on
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
var zoom := VIEW_FIELD / 6.0
var radius := 0.25                ## of the lens on the screen, in heights of the view: sharp inside

var _reticles: Dictionary[String, Texture2D] = {}


func _init() -> void:
	size = Vector2i(512, 512)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	use_hdr_2d = true      # the code of the main view (light x 8): without it all above 1/8 is white
	# near 0.25: below the radius of the player (a muzzle at a wall does not see through it), and no z-fighting far away
	camera.near = 0.25
	camera.far = 1200.0
	camera.fov = 6.0
	camera.cull_mask = 0xFFFFF & ~GunModels.LAYER_OWN
	add_child(camera)
	material.shader = preload("res://weapons/lens.gdshader")
	material.render_priority = 3


func _ready() -> void:
	material.set_shader_parameter("picture", get_texture())


## The sight in the hand: its id, `def` = {field (degrees), relief (m), night}, the radius of the lens.
func configure(id: String, def: Dictionary, r: float) -> void:
	camera.fov = def.field
	zoom = VIEW_FIELD / float(def.field)
	radius = minf(0.42, r / float(def.relief) / (2.0 * tan(deg_to_rad(55.0 / 2.0))))
	material.set_shader_parameter("relief", def.relief)
	material.set_shader_parameter("night", NIGHT_GAIN if def.get("night", false) else 0.0)
	if not _reticles.has(id):
		_reticles[id] = load("res://weapons/reticle_%s.webp" % id)
	material.set_shader_parameter("reticle", _reticles[id])


## The picture has no tone curve of its own: the lens is a part of the main view, which has one.
func _dress() -> void:
	# The same samples as the main view: a card makes each program anew for another kind of target, on a Mac 4 s in one frame at the first look
	msaa_3d = get_parent().get_viewport().msaa_3d
	var env := get_parent().get_viewport().find_world_3d().environment
	if env == null:
		return
	camera.environment = env.duplicate()
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	camera.environment.glow_enabled = false


## The camera goes to the lens; `view` = the camera of the player as it is drawn.
func update(view: Transform3D, main: Camera3D) -> void:
	if not active or lens == null:
		return
	var at := view * main.global_transform.affine_inverse() * lens.global_transform
	camera.global_transform = at
	material.set_shader_parameter("eye", at.affine_inverse() * view.origin)
	material.set_shader_parameter("clock", fmod(Time.get_ticks_msec() / 1000.0, 10.0))
	# the picture follows the size of the lens on the screen
	var height := float(main.get_viewport().get_visible_rect().size.y) * main.get_viewport().get_screen_transform().get_scale().y
	var r: float = (lens as MeshInstance3D).mesh.get_aabb().size.x / 2.0
	var pixels := 2.0 * r / maxf(at.origin.distance_to(view.origin), 0.01) / tan(deg_to_rad(main.fov / 2.0)) * height / 2.0
	var want := clampi(ceili(pixels / 64.0) * 64, 256, 1024)
	if want != size.x:
		size = Vector2i(want, want)

