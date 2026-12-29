shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
// Small clouds that hang under things that float. Each is a card that faces you, bulging like cotton.
// Grains instead of glass, because the air pass draws the sky over anything see-through.
uniform sampler2D grain : hint_default_white, repeat_enable, filter_linear_mipmap;
varying flat vec2 v_own;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float cotton(vec2 p) { return vn(p) * 0.52 + vn(p * 2.1 + 7.0) * 0.27 + vn(p * 4.3 + 3.0) * 0.14 + vn(p * 9.0) * 0.07; }
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	v_own = vec2(h21(vec2(float(INSTANCE_ID), 3.1)), h21(vec2(float(INSTANCE_ID), 9.7)));
	vec3 mid = MODEL_MATRIX[3].xyz + normalize(MODEL_MATRIX[0].xyz) * sin(TIME * 0.05 + v_own.x * 6.28) * size * 0.12;
	vec3 at = (VIEW_MATRIX * vec4(mid, 1.0)).xyz + vec3(VERTEX.xy * size * vec2(1.0, 0.62 + 0.25 * v_own.y), 0.0);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	VERTEX = (INV_VIEW_MATRIX * vec4(at, 1.0)).xyz;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	UV = VERTEX.xy;
	UV = vec2(float(VERTEX_ID % 4 == 1 || VERTEX_ID % 4 == 2), float(VERTEX_ID % 4 >= 2)) * 2.0 - 1.0;
}
void fragment() {
	vec2 p = UV;
	float c = cotton(p * 2.2 + v_own * 40.0 + TIME * 0.012);
	float edge = 1.0 - length(p) + (c - 0.5) * 0.95;
	float thick = smoothstep(0.16, 0.42, edge) * 1.02;
	float dust = fract(52.9829189 * fract(dot(FRAGCOORD.xy + float(int(TIME * 60.0) % 8) * 5.588, vec2(0.06711056, 0.00583715))));
	if (thick < dust + 0.001) discard;
	vec2 slope = vec2(cotton(p * 2.2 + v_own * 40.0 + vec2(0.12, 0.0) + TIME * 0.012) - c, cotton(p * 2.2 + v_own * 40.0 + vec2(0.0, 0.12) + TIME * 0.012) - c);
	NORMAL = normalize(vec3(p * 0.75 - slope * 3.0, 0.75));
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
	ALBEDO = mix(vec3(0.17, 0.19, 0.23), vec3(0.50, 0.50, 0.51), smoothstep(0.15, 0.95, up + (c - 0.5) * 0.5));
	ROUGHNESS = 1.0;
}
