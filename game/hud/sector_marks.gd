class_name SectorMarks
extends Control
## The marks of a stage over the picture: the open holes near the player, the places of its task and the strongpoint, at the rim when they are out of the view. The
## commander of the horde has marks of his own: a cut road, a nest, a probe.
## Near the crosshair a mark fades away.

const SIDE := 24.0
const CLEAR := Vector2(36.0, 150.0)      ## px from the crosshair: invisible, whole
const ICONS: Dictionary[String, String] = {"hole": "hole", "flag": "flag", "cut": "roadblock", "nest": "nest", "post": "post", "probe": "eye", "folk": "people", "gate": "gate", "switch": "panel"}

var _points: Array = []            ## [kind, Vector3]
var _drawn: Array[Array] = []      ## [kind, px, alpha, text]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false


## `parts` = the parts of the HUD, which stay free (`Hud.areas`).
func show_points(points: Array, camera: Camera3D, parts: Array[Rect2] = []) -> void:
	_points = points
	visible = not points.is_empty()
	if not visible:
		return
	_drawn.clear()
	var view := get_viewport_rect().size
	for p: Array in _points:
		var at: Vector3 = p[1] + Vector3.UP * 1.2
		var far := Vector2(at.x - camera.global_position.x, at.z - camera.global_position.z).length()
		var px := place(camera.global_transform, camera.fov, at, view)
		var text := WorldMap.metres(far)
		var half := maxf(SIDE * 0.78, Glyphs.font(800).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / 2.0 + 3.0)
		px = MarkPlace.clear_of(px, Rect2(-half, -SIDE * 0.78, 2.0 * half, SIDE * 0.78 + 44.0), parts, view)
		_drawn.append([p[0], px, clampf(inverse_lerp(CLEAR.x, CLEAR.y, px.distance_to(view / 2.0)), 0.0, 1.0), text])
	queue_redraw()


## Where a place of the world lies in a picture of the size `view`; out of it or behind the eye = at the rim.
static func place(eye: Transform3D, fov: float, at: Vector3, view: Vector2) -> Vector2:
	var p := eye.affine_inverse() * at
	var depth := maxf(0.01 * at.distance_to(eye.origin), -p.z)
	var f := 1.0 / tan(deg_to_rad(fov) / 2.0)
	var x := clampf(f * view.y / view.x * p.x / depth, -0.95, 0.95)
	var y := clampf(f * p.y / depth, -0.55, 0.6)
	return Vector2(1.0 + x, 1.0 - y) * view / 2.0


func _draw() -> void:
	var font := Glyphs.font(800)
	for d in _drawn:
		if d[2] <= 0.0:
			continue
		var box := Rect2(d[1] - Vector2(SIDE, SIDE) / 2.0, Vector2(SIDE, SIDE))
		draw_circle(d[1], SIDE * 0.78, Color(FrontSigns.DARK, 0.72 * d[2]), true, -1.0, true)
		draw_texture_rect(Glyphs.texture("ink." + ICONS[d[0]]), box, false, Color(Glyphs.CREAM, d[2]))
		var from: Vector2 = d[1] + Vector2(-font.get_string_size(d[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / 2.0, 38)
		draw_string_outline(font, from, d[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.7 * d[2]))
		draw_string(font, from, d[3], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Glyphs.CREAM, d[2]))
