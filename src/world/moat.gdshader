shader_type spatial;
render_mode cull_back;
// Still water between stone banks.
varying vec3 v_p;
void vertex() { v_p = VERTEX; }
float h(vec2 p) {
	float t = TIME;
	return sin(p.x * 0.9 + t * 1.1 + sin(p.y * 0.6)) + sin(p.y * 1.3 - t * 0.9 + sin(p.x * 0.7)) + 0.6 * sin((p.x + p.y) * 2.3 + t * 1.9) + 0.4 * sin((p.x - p.y) * 3.7 - t * 2.3);
}
void fragment() {
	vec2 p = v_p.xz;
	float soft = clamp(1.0 - fwidth(p.x) * 0.6, 0.05, 1.0) * 0.022;
	vec3 n = normalize(vec3(-(h(p + vec2(0.1, 0.0)) - h(p)) * soft * 6.0, 1.0, -(h(p + vec2(0.0, 0.1)) - h(p)) * soft * 6.0));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(0.012, 0.05, 0.055);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
