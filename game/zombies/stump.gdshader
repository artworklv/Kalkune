shader_type spatial;
// The end of a torn limb: INSTANCE_CUSTOM = the row of the body, the number of the cut, the radius.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://zombies/skin.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int holders[5];           // the bone that carries the stump of each cut
uniform vec3 ends[5];             // the way of the limb over the stump, in the rest pose

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	int cut = int(INSTANCE_CUSTOM.y + 0.5);
	vec3 up = ends[cut], side = normalize(abs(up.y) < 0.9 ? cross(up, vec3(0.0, 1.0, 0.0)) : cross(up, vec3(1.0, 0.0, 0.0)));
	mat3 turn = mat3(side, up, cross(side, up));
	mat4 m = bone_of(body_of(int(INSTANCE_CUSTOM.x + 0.5)), holders[cut]);
	VERTEX = (m * vec4(joints[cut] + turn * (VERTEX * INSTANCE_CUSTOM.z), 1.0)).xyz;
	NORMAL = normalize(mat3(m) * (turn * NORMAL));
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 color = texture(albedo_map, UV).rgb;
	vec4 orm = texture(orm_map, UV);
	float roughness = orm.g;
	weather(game_at, game_normal, color, roughness);
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = orm.b;
	EMISSION = lamplight(game_at, game_normal, color);
}
