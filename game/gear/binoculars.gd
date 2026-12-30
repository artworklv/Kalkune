class_name Binoculars
extends CanvasLayer
## The binoculars that each player has (#285): the camera of the player has a narrow field, and one pass of the canvas lays the two round fields,
## the scale in mils, the distance and the bearing over it. A helper of `Combat`: while they are up the hands have no gun.

## He pressed fire with something solid in the middle, at `position`.
signal called(position: Vector3)

const LEAST := 4.0
const USUAL := 8.0
const MOST := 12.0
const NOTCH := 1.0               ## of the power for a notch of the wheel
const RISE := 0.38               ## s from the gun to the eyes
const FALL := 0.24
const WALK := 0.55               ## of the speed: as with a gun in the sights
const SWAY := 0.0017             ## rad of a man who stands
const REACH := 1200.0            ## m: so far the camera sees
const STRIDE := 8.0              ## m between two looks at the ground where nothing is solid
const LOOK := 0.1                ## s between two looks at the distance
const RADIUS := 0.46             ## of a field, in heights of the view
const APART := 0.78              ## from the middle to that of a field, in radii: the middle of the picture lies in both
const WHOLE := 2.0               ## more than the half diagonal of the view: no part of the picture has the blur of the sights
const INK := Color(0.02, 0.03, 0.025, 0.92)
const HALO := Color(0.945, 0.925, 0.867, 0.34)      ## round the ink: the scale can be read before a dark wood too

var combat: Combat
var up := false                  ## at the eyes, or on the way there
var power := USUAL
var sway := Vector2.ZERO         ## rad (yaw, pitch) for the view
var busy: bool:                  ## the hands are not back at the gun
	get:
		return up or _way > 0.0

var _want := USUAL
var _way := 0.0                  ## 0 = the gun is up .. 1 = they are at the eyes
var _near := 0.0                 ## … the part of it with the picture
var _life := 0
var _gun := Arsenal.NONE
var _shake := 0.0
var _low := Transform3D(Basis.from_euler(Vector3(-0.9, 0.3, 0.2)), Vector3(0.02, -0.5, 0.12))      ## the gun out of the view
var _t := 0.0
var _look_in := 0.0
var _seen := {}                  ## the last `target`
var _drawn := []
var _warm := 3                   ## frames without a pixel of it on the screen: the driver compiles the shader while the game loads
var _glass := ColorRect.new()
var _scale := Control.new()


func _init(weapons: Combat) -> void:
	combat = weapons
	layer = 5                    # over the world, under the HUD
	_glass.material = ShaderMaterial.new()
	_glass.material.shader = preload("res://gear/binoculars.gdshader")
	_glass.material.set_shader_parameter("near", 0.0)
	_scale.draw.connect(_draw_scale)
	for part: Control in [_glass, _scale]:
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)


# ---------------------------------------------------------------- up and down

## The key: held or pressed, as the sights.
func key(down: bool) -> void:
	if not Options.opts.aimToggle:
		if down:
			raise()
		else:
			lower()
	elif down:
		if up:
			lower()
		else:
			raise()


func raise() -> void:
	if up or _stopped():
		return
	combat.lend(null)            # no burst, no aim
	if combat._reload:
		combat._reload = {}
		combat.hands.stop_reload()
	combat.blade.cancel()
	up = true
	_life = combat.hp + combat.armor
	_gun = combat.current
	_look_in = 0.0
	_seen = {}
	combat.sound(&"play", ["cloth"])
	combat._act("Glass")


func lower() -> void:
	if not up:
		return
	up = false
	combat._show_hands()
	combat.sound(&"play", ["cloth"])
	combat._act("Unglass")


## The left mouse button.
func fire() -> void:
	var at := target()
	if at:
		called.emit(at.position)


## The wheel of the mouse changes the power. A key of a gun puts them away and goes on to the gun: false.
func press(event: InputEvent) -> bool:
	var by := int(event.is_action("previous_weapon")) - int(event.is_action("next_weapon"))
	if by:
		_want = clampf(_want + NOTCH * by, LEAST, MOST)
		return true
	for i in 6:
		if event.is_action("weapon_%d" % (i + 1)):
			lower()
	return false


## The hands or the eyes have something else to do.
func _stopped() -> bool:
	var player := combat.world.player
	var works := combat.world.module(&"works")
	return _gone() or not combat._is_active() or combat.page_open or combat.wheel.open or combat.throw_view.active or combat.lent != null or combat._push > 0.0 \
		or player.swims or player.on_ladder or not player._vault.is_empty() or not player.blind.is_empty() or true in combat._on_the_way().values() \
		or works != null and works.builder != null and works.builder.mode != WorksBuilder.OFF


## No way back for the hands: he is dead or sits.
func _gone() -> bool:
	return not combat.alive or not combat.seat().is_empty()


## Once in a frame, after `Combat._move_aim` and the hands: it takes the view and the hands from them.
func step(dt: float) -> void:
	if up and (_stopped() or combat.hp + combat.armor < _life or combat.current != _gun):
		lower()
	_life = combat.hp + combat.armor
	if _warm > 0:
		_warm -= 1
		visible = _warm > 0
	if not busy:
		return
	if _gone():
		_end()
		return
	_way = move_toward(_way, 1.0 if up else 0.0, dt / (RISE if up else FALL))
	power = lerpf(power, _want, 1.0 - exp(-14.0 * dt))
	_near = smoothstep(0.35, 1.0, _way)
	_move_gun(smoothstep(0.0, 0.5, _way))
	_move_view()
	_move_sway(dt)
	_show(dt)


func _move_gun(low: float) -> void:
	var hands := combat.hands
	if up and low >= 1.0:
		if hands.shown:
			hands.shown = false
	elif hands.visible:
		hands.transform = Transform3D.IDENTITY.interpolate_with(_low, low) * hands.transform


## `m` times larger than without them.
static func field(hip: float, m: float) -> float:
	return 2.0 * rad_to_deg(atan(tan(deg_to_rad(hip / 2.0)) / m))


func _move_view() -> void:
	var camera := combat.world.player.camera
	var m := pow(power, _near)
	camera.fov = field(combat._hip_fov, m)
	combat.sensitivity = lerpf(Options.opts.sens, Options.opts.adsSens, _near) / 100.0 / m
	combat.move_factor *= WALK
	combat.aiming = up                      # no sprint
	if _near < 0.5:
		return
	var environment := combat.world.module(&"environment")
	if environment:
		environment.set_aim(1.0, true, WHOLE)
	var plants := combat.world.module(&"plants")
	if plants:
		plants.set_sight(deg_to_rad(camera.fov) / 2.0)


func _move_sway(dt: float) -> void:
	var player := combat.world.player
	var stance := 0.25 if player.prone or player.mounted else 0.55 if player.crouched else 1.0
	var speed := minf(4.0, Vector2(player.velocity.x, player.velocity.z).length())
	_shake = lerpf(_shake, SWAY * stance * (1.0 + speed / 1.5), 1.0 - exp(-4.0 * dt))
	_t += dt
	sway = _near * _shake * Vector2(0.6 * sin(1.3 * _t) + 0.4 * sin(0.7 * _t + 1.0) + 0.08 * sin(8.3 * _t), 0.5 * sin(1.9 * _t + 0.5) + 0.3 * sin(0.9 * _t) + 0.08 * sin(9.7 * _t))


## Away without the way of the hands.
func _end() -> void:
	_way = 0.0
	_near = 0.0
	sway = Vector2.ZERO
	visible = false
	combat.world.player.camera.fov = combat._hip_fov
	# the seat took the narrow field for the usual one as he got in
	var vehicles := combat.world.module(&"vehicles")
	if vehicles and vehicles.get("seats") and vehicles.seats._hip_fov > 0.0:
		vehicles.seats._hip_fov = combat._hip_fov
	combat._show_hands()


# ---------------------------------------------------------------- what is in the middle

## The first solid thing in the middle of the picture, or the ground: {position, distance (m)}, {} = nothing within REACH.
func target() -> Dictionary:
	var from := combat.view.origin
	var way := -combat.view.basis.z.normalized()
	var hit := combat.trace.reach(from, way, REACH)
	var far: float = hit.dist if hit else REACH
	var land := _land_at(from, way, far)
	if land < far:
		return {"position": from + way * land, "distance": land}
	return {"position": hit.position, "distance": hit.dist} if hit else {}


## The way to the ground where its collision is not loaded, INF = the view goes over it.
func _land_at(from: Vector3, way: Vector3, far: float) -> float:
	var territory := combat.world.module(&"territory")
	if territory == null:
		return INF
	var battles := combat.world.module(&"battles")
	var relief: BattleRelief = battles.relief if battles else null
	var t := STRIDE
	while t < far:
		var p := from + way * t
		if not territory.ready_at(p.x, p.z) and _top(territory, relief, p) >= p.y:
			var before := t - STRIDE
			for i in 8:
				var middle := (before + t) / 2.0
				p = from + way * middle
				if _top(territory, relief, p) >= p.y:
					t = middle
				else:
					before = middle
			return t
		t += STRIDE
	return INF


## The ground of a tile; farther than the tiles the relief of the whole map with its houses.
static func _top(territory: Node, relief: BattleRelief, p: Vector3) -> float:
	var y: float = territory.ground(p.x, p.z)
	if not is_nan(y):
		return y
	return relief._top(p.x, p.z) if relief else -INF


## Degrees from the north, clockwise.
static func bearing(way: Vector3) -> int:
	return posmod(roundi(rad_to_deg(atan2(way.z, way.x) - WorldMap.NORTH)), 360)


# ---------------------------------------------------------------- the picture

## The radius of a field and its distance from the middle, px: also in a narrow window both are whole.
static func fields(view: Vector2) -> Vector2:
	var r := minf(RADIUS * view.y, 0.485 * view.x / (1.0 + APART))
	return Vector2(r, r * APART)


## The fields in heights of the view when the binoculars are at the eyes: all outside of them is black. ZERO = they are not.
func open_fields() -> Vector2:
	return fields(_scale.size) / _scale.size.y if _near == 1.0 and _glass.is_visible_in_tree() else Vector2.ZERO


func _show(dt: float) -> void:
	visible = _near > 0.0 or _warm > 0
	if _near == 0.0:
		return
	var view := _scale.size
	var f := fields(view)
	var m: ShaderMaterial = _glass.material
	m.set_shader_parameter("view", view)
	m.set_shader_parameter("radius", f.x)
	m.set_shader_parameter("side", f.y)
	m.set_shader_parameter("near", _near)
	_scale.modulate.a = smoothstep(0.75, 1.0, _near)
	_look_in -= dt
	if _look_in <= 0.0 and _near > 0.5:
		_look_in = LOOK
		_seen = target()
	var now := [view, snappedf(power, 0.01), roundi(_seen.distance) if _seen else -1, bearing(-combat.view.basis.z)]
	if now != _drawn:
		_drawn = now
		_scale.queue_redraw()


func _draw_scale() -> void:
	if _drawn.is_empty():
		return
	var view: Vector2 = _drawn[0]
	var middle := (view / 2.0).round()
	var mil := 0.001 * view.y / 2.0 / tan(deg_to_rad(field(combat._hip_fov, _drawn[1]) / 2.0))
	var u := view.y / 1080.0
	var lines: Array[Rect2] = []
	for s: int in [-1, 1]:
		var from := middle.x + s * 2.0 * mil
		var to := middle.x + s * 50.0 * mil
		lines.append(Rect2(minf(from, to), middle.y - 1.0, absf(to - from), 2.0))
		for i in range(1, 11):
			var long := (13.0 if i % 2 == 0 else 7.0) * u
			lines.append(Rect2(roundf(middle.x + s * 5.0 * i * mil) - 1.0, middle.y - long, 2.0, long))
	for i in range(1, 5):                    # up: the height of a house or a man
		var wide := (11.0 if i % 2 == 0 else 6.0) * u
		lines.append(Rect2(middle.x - wide, roundf(middle.y - 5.0 * i * mil) - 1.0, 2.0 * wide, 2.0))
	for r in lines:
		_scale.draw_rect(r.grow(1.5), HALO)
	for r in lines:
		_scale.draw_rect(r, INK)
	var small := roundi(20.0 * u)
	for i in range(1, 6):
		for s: int in [-1, 1]:
			_word(str(10 * i), Vector2(middle.x + s * 10.0 * i * mil, middle.y - 18.0 * u), small, 0.5)
	var big := roundi(38.0 * u)
	var below := middle.y + 0.36 * fields(view).x
	_word(I18n.text("map.m", {"n": _drawn[2]}) if _drawn[2] >= 0 else "—", Vector2(middle.x - 22.0 * u, below), big, 1.0)
	_word("%03d°" % _drawn[3], Vector2(middle.x + 22.0 * u, below), big, 0.0)
	_word("%d×" % roundi(_drawn[1]), Vector2(middle.x, below + 36.0 * u), roundi(26.0 * u), 0.5)


## `text` on the line `at.y`; `side`: 0 = it begins at `at.x`, 1 = it ends there.
func _word(text: String, at: Vector2, px: int, side: float) -> void:
	var font := Glyphs.font(800)
	at.x -= side * font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_scale.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, roundi(px * 0.2)), Color(0, 0, 0, 0.85))
	_scale.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Glyphs.CREAM)
