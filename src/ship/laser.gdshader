shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// A laser: one solid line, white inside and coloured outside, never thinner than a few pixels however far away.
// Solid, so it shows against the sky. The mesh is a cylinder of radius 1 and height 1.
uniform vec3 tone = vec3(0.1, 1.0, 0.45);
uniform float wide = 0.16;
uniform float heat = 0.0;
varying float v_far;
void vertex() {
	vec3 axis = (MODEL_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	v_far = distance(axis, CAMERA_POSITION_WORLD);
	VERTEX.xz *= max(wide, v_far * 0.0017) * (1.0 + 0.16 * sin(TIME * 90.0));
}
void fragment() {
	float face = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	vec3 c = mix(pow(tone, vec3(2.2)), vec3(1.0, 0.12, 0.02), heat * heat * 0.8);
	float hot = smoothstep(0.45, 0.95, face);
	ALBEDO = mix(c * 5.0, vec3(5.5), hot * 0.75);
}
