shader_type spatial;
// Buildings: weathered plates and rows of windows that light up when the sun is low.
// UV = metres around and up the wall. COLOR.r = 1 on walls that carry windows, COLOR.g = trim that glows.
uniform vec3 wall : source_color = vec3(0.5, 0.48, 0.45);
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
uniform float floor_h = 4.0;
varying float v_id;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.1 + 7.0) * 0.28 + vn(p * 4.3 + 3.0) * 0.15 + vn(p * 9.1) * 0.07; }
void vertex() { v_id = float(INSTANCE_ID) * 7.31; }
void fragment() {
	float px = max(length(fwidth(UV)), 1e-3);
	vec2 cell = vec2(UV.x / 3.2, UV.y / floor_h);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float win = COLOR.r * step(0.16, f.x) * step(f.x, 0.84) * step(0.34, f.y) * step(f.y, 0.80);
	win *= step(0.22, h21(id + v_id));
	float far = clamp(1.6 - px * 0.55, 0.0, 1.0); // windows melt into an even tone far away
	win = mix(0.30 * COLOR.r, win, far);
	vec2 e = min(f, 1.0 - f) * vec2(3.2, floor_h);
	float seam = (1.0 - smoothstep(0.03, 0.05 + px, min(e.x, e.y))) * clamp(0.12 / px, 0.0, 1.0);
	float dirt = fbm(vec2(UV.x * 0.5, UV.y * 0.07) + v_id);
	float fine = fbm(UV * 1.3 + v_id);
	vec3 col = wall * (0.82 + 0.3 * h21(id * 0.5 + v_id)) * mix(1.05, 0.55, smoothstep(0.4, 0.85, dirt)) * (0.85 + fine * 0.3);
	col *= 1.0 - seam * 0.5;
	col = mix(col, vec3(0.055, 0.056, 0.06) * (0.7 + fine * 0.6), COLOR.b); // asphalt
	col *= mix(0.55, 1.0, smoothstep(0.0, 9.0, UV.y)); // splashed and dusty near the ground
	ALBEDO = mix(col, vec3(0.02, 0.028, 0.035), win);
	ROUGHNESS = mix(0.82 - fine * 0.15, 0.08, win);
	METALLIC = 0.0;
	SPECULAR = mix(0.4, 0.8, win);
	float lit = step(0.45, h21(id * 1.7 + v_id + 3.0));
	vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.75, 0.85, 1.0), step(0.8, h21(id + 19.0)));
	EMISSION = warm * win * mix(0.55, lit, far) * night * 0.16 + trim * COLOR.g * mix(1.2, 0.25, night);
}
