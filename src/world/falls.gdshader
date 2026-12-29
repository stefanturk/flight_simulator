shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert_wrap;
// Water that falls off a floating garden and turns to mist. Drawn as solid drops, so the sky never paints over it.
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { VERTEX.x += sin(TIME * 0.9 + UV.y * 5.0) * UV.y * 1.6; }
void fragment() {
	float down = sqrt(UV.y);
	float n = vn(vec2(UV.x * 9.0, down * 14.0 - TIME * 1.9)) * 0.6 + vn(vec2(UV.x * 26.0, down * 34.0 - TIME * 4.4)) * 0.4;
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	if (n * edge < mix(0.12, 0.62, UV.y)) discard;
	ALBEDO = mix(vec3(0.55, 0.68, 0.74), vec3(0.93), n);
	ROUGHNESS = 0.35;
	BACKLIGHT = vec3(0.4);
}
