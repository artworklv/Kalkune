// The place of a vertex of the own arms and gun (`v` in view space): over the world, also when a wall is nearer than the
// muzzle, and down to 1 cm from the eye. The world has the depth 0.05 / z, so all of it from 10 cm on is behind.
vec4 first_person(vec3 v, mat4 projection) {
	vec4 c = projection * vec4(v, 1.0);
	c.z = 0.01 / -v.z * c.w;
	return c;
}
