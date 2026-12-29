class_name Options
extends RefCounted
## The options of the player: `opts` (sound, mouse, screen, keys) and `gfx` (the page Graphics). The menu changes and
## stores them; `menu.options_changed` and `menu.graphics_changed` tell the others.

const OPTS_KEY := "k16.opts"
const GFX_KEY := "k16.gfx"
## Percent: volume, sens, adsSens, hud, shake (of the camera at a blast). splash = dirt on the picture. lessGore = no blood that sprays and no open flesh. crouchToggle, aimToggle: press in place of hold. The front (FrontSigns): palette 0 standard,
## 1 strong, 2 own with the numbers freeColor and heldColor; farWarn 0 all, 1 neighbours, 2 none; still = nothing blinks; hordeVoice (the lines of the commander) 0 on, 1 without its sound, 2 off.
const OPTS := {"volume": 100, "sens": 100, "adsSens": 100, "invertY": false, "crouchToggle": false, "aimToggle": false, "hud": 100, "minimap": true, "hints": true, "perf": false,
	"shake": 100, "splash": true, "lessGore": false, "palette": 0, "freeColor": 0, "heldColor": 4, "farWarn": 0, "still": false, "hordeVoice": 0}
## Off by default: the bloom, the light shafts and the anti-aliasing.
const GFX := {"ao": true, "shadows": true, "bump": true, "bloom": false, "rays": false, "dof": true, "lod": true, "grass": true, "trees3d": true, "aa": false,
	"fxaa": false, "ssr": false, "scale": 100, "dynres": true}
const LOW := {"aa": false, "fxaa": false, "dynres": true, "ao": false, "shadows": false, "bump": false, "lod": true, "grass": false, "trees3d": false, "ssr": false, "bloom": false, "rays": false, "dof": false, "scale": 70}
const HIGH := {"aa": true, "fxaa": false, "dynres": true, "ao": true, "shadows": true, "bump": true, "lod": true, "grass": true, "trees3d": true, "ssr": true, "bloom": true, "rays": true, "dof": true, "scale": 100}

## The style of the picture is no question of a weak or a strong computer: the presets leave it. retroLines = its height in large pixels.
const STYLE := {"retro": false, "retroLines": 270, "retroTexels": true, "retroDither": true}

static var opts: Dictionary = _read(OPTS_KEY, OPTS)
static var gfx: Dictionary = _read(GFX_KEY, GFX.merged(STYLE))


static func store_opts() -> void:
	Prefs.put(OPTS_KEY, JSON.stringify(opts))


static func store_gfx() -> void:
	Prefs.put(GFX_KEY, JSON.stringify(gfx))


static func _read(key: String, defaults: Dictionary) -> Dictionary:
	var out := defaults.duplicate()
	var saved := Prefs.table(key)
	for k: String in out:
		if saved.get(k) is bool and out[k] is bool:
			out[k] = saved[k]
		elif saved.get(k) is float and out[k] is int:      # JSON knows no int
			out[k] = int(saved[k])
	return out
