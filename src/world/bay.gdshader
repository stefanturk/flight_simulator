shader_type spatial;
// Still water on a ball: the waves are laid out along whichever way the ground faces.
varying vec3 v_p;
varying vec3 v_n;
void vertex() { v_p = VERTEX; v_n = NORMAL; }
float h(vec2 p) {
	float t = TIME;
	return sin(p.x * 0.5 + t * 0.9 + sin(p.y * 0.3)) + sin(p.y * 0.7 - t * 0.8 + sin(p.x * 0.4)) + 0.6 * sin((p.x + p.y) * 1.3 + t * 1.5) + 0.4 * sin((p.x - p.y) * 2.4 - t * 2.0);
}
void fragment() {
	vec3 a = abs(v_n);
	vec2 p = a.y > a.x && a.y > a.z ? v_p.xz : (a.x > a.z ? v_p.zy : v_p.xy);
	float soft = clamp(1.0 - fwidth(p.x) * 0.4, 0.04, 1.0) * 0.10;
	vec2 s = vec2(h(p + vec2(0.1, 0.0)) - h(p), h(p + vec2(0.0, 0.1)) - h(p)) * soft;
	vec3 tilt = a.y > a.x && a.y > a.z ? vec3(-s.x, 0.0, -s.y) : (a.x > a.z ? vec3(0.0, -s.y, -s.x) : vec3(-s.x, -s.y, 0.0));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(v_n) + tilt, 0.0)).xyz);
	ALBEDO = vec3(0.012, 0.05, 0.06);
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
}
