shader_type spatial;
render_mode unshaded, skip_vertex_transform, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The zombies of a battle far away: flat cards that look at the eye, dark, in the fog of the world. figures.webp comes from tools/figures.mjs.
#include "res://world/weather.gdshaderinc"

uniform sampler2D walks : filter_linear_mipmap, repeat_disable;      // red = the light on the body, alpha = its outline

varying vec2 at;
varying vec4 mist;
varying flat vec3 day;
varying flat float part;

void vertex() {
	// INSTANCE_CUSTOM: the picture 0..7, the walk 0..2, the alpha, how far it fell
	vec3 foot = MODEL_MATRIX[3].xyz, up = vec3(0.0, 1.0, 0.0), right = normalize(cross(up, CAMERA_POSITION_WORLD - foot) + vec3(1e-6, 0.0, 0.0));
	vec2 q = vec2(VERTEX.x * MODEL_MATRIX[0].x, (VERTEX.y + 0.5) * 2.0) * MODEL_MATRIX[1].y;
	float a = -1.45 * INSTANCE_CUSTOM.w * sign(MODEL_MATRIX[0].x), s = sin(a), c = cos(a);      // it leans or falls: the feet stay
	q = vec2(q.x * c - q.y * s, q.x * s + q.y * c);
	vec3 p = foot + right * q.x + up * max(q.y, 0.02);
	at = (vec2(VERTEX.x + 0.5, 0.5 - VERTEX.y) + INSTANCE_CUSTOM.xy) * vec2(0.125, 0.25);
	part = INSTANCE_CUSTOM.z;
	day = 0.045 * MODEL_MATRIX[2].z * (env_ambient(up, 1.0) + env_sun_color * 0.3);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	mist = env_fog_at(p, CAMERA_POSITION_WORLD, -VERTEX.z);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec4 body = texture(walks, at);
	ALBEDO = env_srgb(mix(day * body.r, mist.rgb, mist.a));
	ALPHA = body.a * part;
}
