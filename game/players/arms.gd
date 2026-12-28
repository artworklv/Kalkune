class_name Arms
extends Puppet
## The hands and the sleeves that the own player sees. The module `weapons` places them, gives the clip and puts the gun
## into the hand: the origin is between the feet, the face looks to +z.

## How far the fingers of the left hand open in a reload: they were made for a wider magazine and came out through this one.
const OPENS: Dictionary[String, float] = {"val": 0.9}
const FINGERS: Array[String] = ["index_02_l", "index_03_l", "middle_02_l", "middle_03_l", "ring_02_l", "ring_03_l", "pinky_02_l", "pinky_03_l"]

var look := 0
var _idle: Act
var _still: Act
var _clip: Act
var _gun := ""


func _init(bodies: Bodies, which: int) -> void:
	look = which if which >= 0 and which < bodies.looks.size() else 0
	var from := bodies.of(look)
	super(from, from.arms[str(look)])
	name = "Arms"
	for title in meshes:
		meshes[title].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meshes[title].extra_cull_margin = 100.0      # the shader draws them at another depth


## The idle clip of the gun at `idle_t`, toward its still aim pose by `still` (0..1), then the clip `clip` ("" = none) at
## `clip_t` with the part `w`. The lower body holds the first frame of Idle: its hips would move the sights.
func pose(gun: String, idle_t: float, still: float, clip: String, clip_t: float, w: float) -> void:
	if gun != _gun:
		_gun = gun
		stop_all()
		_clip = null
		_idle = null
		_still = null
		if gun:
			play("Idle_lower", false, 1.0).speed = 0.0
			_still = play("Aim_" + gun)
			if has_clip("FP_%s_idle" % gun):
				_idle = play("FP_%s_idle" % gun)
				_idle.speed = 0.0
	if gun.is_empty():
		return
	var title := "FP_%s_%s" % [gun, clip] if clip else ""
	if (_clip == null and title) or (_clip and String(_clip.clip) != title):
		stop(_clip)
		_clip = play(title, true) if title and has_clip(title) else null
		if _clip:
			_clip.speed = 0.0
	var part := w if _clip else 0.0
	if _clip:
		_clip.time = clip_t
		_clip.weight = part
	_still.weight = (1.0 - part) * (still if _idle else 1.0)
	if _idle:
		_idle.time = idle_t
		_idle.weight = (1.0 - part) * (1.0 - still)
	advance(0.0)
	share_twist(part == 0.0)
	if OPENS.has(gun) and clip.begins_with("reload"):
		for finger in FINGERS:
			var bone := bones[finger]
			var straight := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(straight, OPENS[gun] * part))
