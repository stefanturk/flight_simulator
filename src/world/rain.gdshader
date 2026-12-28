shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
// Rain in a 90 m box around the camera. Each streak has a fixed place in the box, given by its transform, and wraps.
uniform vec3 offset = vec3(0.0);
uniform vec3 way = vec3(0.0, -1.0, 0.0);
uniform float stretch = 1.0;
uniform float much = 1.0;
uniform vec3 tone = vec3(0.3);
varying float keep;
void vertex() {
	vec3 p = fract(vec3(fract(float(INSTANCE_ID) * 0.7548777), fract(float(INSTANCE_ID) * 0.5698403), fract(float(INSTANCE_ID) * 0.4301597 + float(INSTANCE_ID / 97) * 0.13)) + offset / 90.0) * 90.0 - 45.0;
	vec3 up = -way;
	vec3 side = normalize(cross(up, vec3(0.31, 0.12, 0.94)));
	vec3 other = cross(up, side);
	float d = length(p);
	float wide = max(1.0, d / 14.0); // never thinner than a pixel or so
	vec3 v = side * VERTEX.x * wide + up * VERTEX.y * stretch + other * VERTEX.z * wide;
	keep = much * smoothstep(3.0, 7.0, d) * (1.0 - smoothstep(30.0, 45.0, d));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(CAMERA_POSITION_WORLD + p + v, 1.0);
}
void fragment() {
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)) + TIME * 7.0));
	if (dither > keep * 0.45) discard;
	ALBEDO = tone;
}
