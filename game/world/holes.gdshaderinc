// Module `destruction`: true = a hole or a crater took this point. `soot` (1 = clean) darkens what is left.
bool holed(vec3 at, vec3 normal, float cell, inout float soot) {
	return false;
}
// A crater of the ground outside the site: `up` = how high over the ground it takes things away, `cover` = the earth on what is left.
bool dug(vec3 at, float up, inout float cover) {
	return false;
}
vec3 thrown(vec3 at, vec3 tone) {
	return tone;
}
