shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Paper lanterns that rise from a town, drift, and go out high up. Each never gets smaller than about a pixel.
uniform float clock = 0.0;
varying float v_y;
varying float v_on;
varying vec4 v_c;
void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_y = VERTEX.y / 3.2 + 0.5;
	float k = fract(INSTANCE_CUSTOM.x + clock * (0.007 + 0.004 * INSTANCE_CUSTOM.y));
	v_on = smoothstep(0.0, 0.03, k) * (1.0 - smoothstep(0.85, 1.0, k));
	vec3 at = vec3(sin(clock * 0.13 + INSTANCE_CUSTOM.z * 40.0) * 14.0 + k * 170.0, k * 820.0 + 4.0, cos(clock * 0.11 + INSTANCE_CUSTOM.w * 40.0) * 14.0);
	float far = distance((MODEL_MATRIX * vec4(at, 1.0)).xyz, CAMERA_POSITION_WORLD);
	VERTEX = VERTEX * v_on * max(1.0, far * 0.0011) + at;
}
void fragment() {
	float flick = 0.85 + 0.15 * sin(TIME * (7.0 + v_c.y * 5.0) + v_c.x * 60.0);
	vec3 paper = mix(vec3(1.0, 0.36, 0.08), vec3(1.0, 0.58, 0.20), v_c.z);
	ALBEDO = paper * mix(3.4, 0.9, v_y) * flick;
}
