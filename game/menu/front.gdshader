shader_type canvas_item;
// A layer of the first page (front.gd). Its pixels stay sharp and all of one size while the layer moves by parts of a pixel: the
// texture is read linearly, but only on the last screen pixel before the next texel it mixes the two.
uniform vec2 far = vec2(0.0);       // px of the picture: the shift at the row `horizon` …
uniform vec2 near = vec2(0.0);      // … and at the lowest row. The ground is a plane, so each row has its own
uniform float horizon = 0.0;

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE, p = UV * size;
	vec2 wide = max(fwidth(p), vec2(1e-4));
	p -= mix(far, near, clamp((p.y - horizon) / (size.y - horizon), 0.0, 1.0));
	vec2 cell = floor(p) + 0.5, part = p - cell;
	COLOR = texture(TEXTURE, (cell + clamp((abs(part) - 0.5) / wide + 0.5, 0.0, 0.5) * sign(part)) / size);
}
