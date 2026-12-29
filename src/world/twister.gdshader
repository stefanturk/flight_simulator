shader_type spatial;
render_mode cull_disabled, shadows_disabled, unshaded;
// The funnel of a tornado. Drawn as solid specks, so the sky never paints over it.
uniform float grown = 1.0;
uniform float day = 0.5;
instance uniform float cloak = 0.0;
varying float v_y;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p, float wrap) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, wrap), x1 = mod(i.x + 1.0, wrap);
	return mix(mix(h21(vec2(x0, i.y)), h21(vec2(x1, i.y)), f.x), mix(h21(vec2(x0, i.y + 1.0)), h21(vec2(x1, i.y + 1.0)), f.x), f.y); }
void vertex() {
	v_y = UV.y;
	// it bends and snakes, but stands still where it touches the ground
	VERTEX.x += (sin(TIME * 0.55 + UV.y * 5.0) * 34.0 + sin(TIME * 1.3 + UV.y * 11.0) * 9.0) * UV.y;
	VERTEX.z += (cos(TIME * 0.47 + UV.y * 4.2) * 34.0 + cos(TIME * 1.1 + UV.y * 9.0) * 9.0) * UV.y;
}
void fragment() {
	float spin = TIME * mix(1.5, 0.55, v_y);
	float twist = v_y * 3.0;
	float a = UV.x + twist;
	float n = vn(vec2((a + spin) * 8.0, v_y * 16.0 - TIME * 1.1), 8.0) * 0.5 + vn(vec2((a + spin * 1.0) * 24.0, v_y * 46.0 - TIME * 2.0), 24.0) * 0.32 + vn(vec2((a + spin) * 64.0, v_y * 120.0 - TIME * 3.0), 64.0) * 0.18;
	float rim = abs(dot(normalize(NORMAL), VIEW));
	float solid = mix(0.62 + 0.55 * smoothstep(0.05, 0.6, rim), 0.02 + 0.55 * smoothstep(0.1, 0.9, rim), cloak);
	solid *= grown * smoothstep(1.02, 0.86, v_y);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy + mod(TIME * 60.0, 64.0) * 5.588238, vec2(0.06711056, 0.00583715))));
	if (n * 0.75 + grain * 0.35 > solid) discard;
	vec3 dust = mix(vec3(0.40, 0.33, 0.25), vec3(0.46, 0.47, 0.50), smoothstep(0.0, 0.45, v_y));
	ALBEDO = dust * (0.25 + 1.25 * n) * (0.5 + 0.5 * rim) * (day * 4.6 + 0.04);
}
