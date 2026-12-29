shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// What the tornado has picked up, going round it and climbing.
varying float v_i;
float h(float x) { return fract(sin(x * 91.17) * 43758.55); }
void vertex() {
	float i = float(INSTANCE_ID);
	v_i = h(i + 0.5);
	float life = fract(h(i) + TIME * mix(0.05, 0.13, h(i + 2.0)));
	float r = mix(24.0, 95.0, h(i + 1.0)) * (0.7 + life);
	float a = h(i + 3.0) * 6.2832 + TIME * mix(1.2, 2.8, h(i + 4.0)) * 30.0 / r;
	float s = sin(TIME * 5.0 * v_i), c = cos(TIME * 5.0 * v_i);
	VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	VERTEX *= smoothstep(0.0, 0.06, life) * smoothstep(1.0, 0.85, life);
	VERTEX += vec3(cos(a) * r, life * life * 420.0, sin(a) * r);
}
void fragment() {
	ALBEDO = mix(vec3(0.16, 0.11, 0.07), vec3(0.30, 0.29, 0.27), v_i);
	ROUGHNESS = 0.9;
}
