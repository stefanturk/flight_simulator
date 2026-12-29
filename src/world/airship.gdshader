shader_type spatial;
// A cargo airship: ribbed cloth over a frame, dark cabins with lit windows, and a lit banner on each side.
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
varying vec3 v_p;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { v_p = VERTEX; }
void fragment() {
	vec3 col, glow = vec3(0.0);
	float rough = 0.5, metal = 0.15;
	if (COLOR.r > 0.5) { // blocks of light that march along like writing
		vec2 q = vec2(UV.x + TIME * 5.0, UV.y);
		vec2 dot_ = abs(fract(q * 1.6) - 0.5);
		float px = max(length(fwidth(q)), 1e-3);
		float led = mix(0.6, 1.0 - smoothstep(0.30, 0.42, max(dot_.x, dot_.y)), clamp(0.35 / px - 0.6, 0.0, 1.0));
		vec2 letter = floor(vec2(q.x / 6.0, 0.0));
		vec2 cell = floor(vec2(fract(q.x / 6.0) * 6.0, q.y / 11.0 * 8.0));
		float on = step(0.45, h21(cell + letter * 17.0)) * step(cell.x, 4.0) * step(1.0, cell.y) * step(cell.y, 6.0) * step(0.18, h21(letter + 3.0));
		col = vec3(0.01);
		glow = mix(trim, vec3(1.0, 0.75, 0.35), step(0.5, h21(floor(letter / 7.0)))) * (0.05 + on * led * 1.5) * mix(1.5, 2.4, night);
	} else if (COLOR.b > 0.25) {
		col = vec3(0.09, 0.095, 0.10);
		if (COLOR.b < 0.75) { float out_ = length(v_p.xy); col = mix(vec3(0.40, 0.41, 0.42), trim * 0.22 + 0.03, step(16.5, out_)) * (0.86 + 0.14 * step(0.08, fract(out_ / 2.6))) * (0.9 + 0.1 * step(0.1, fract(v_p.z / 3.1))); }
		float win = step(0.35, fract(UV.x / 1.6)) * step(1.6, UV.y) * step(UV.y, 3.2) * step(abs(v_p.x), 3.6) * step(2.4, abs(v_p.x)) * step(0.75, COLOR.b);
		glow = vec3(1.0, 0.75, 0.45) * win * mix(0.05, 1.6, night);
		if (COLOR.g > 0.5) glow = v_p.y < -20.0 ? vec3(0.9, 0.95, 1.0) * mix(1.0, 7.0, night) : vec3(8.0, 0.3, 0.2) * smoothstep(0.5, 0.9, sin(TIME * 2.3));
	} else {
		float a = UV.y / 6.2831853 * 18.0;
		float px = fwidth(a) + 1e-4;
		float rib = smoothstep(0.42, 0.5, abs(fract(a) - 0.5)) * clamp(0.4 / px, 0.0, 1.0);
		float hoop = smoothstep(0.46, 0.5, abs(fract(UV.x / 7.5) - 0.5));
		float dirt = vn(vec2(UV.x * 0.10, a * 0.7)) * 0.6 + vn(vec2(UV.x * 0.5, a * 2.0)) * 0.4;
		col = mix(vec3(0.46, 0.47, 0.48), vec3(0.62, 0.61, 0.58), dirt) * (1.0 - 0.22 * rib - 0.12 * hoop);
		col = mix(col, trim * 0.45 + 0.04, step(abs(v_p.z + 52.0), 3.0) + step(abs(v_p.z + 45.0), 0.8));
		col *= mix(0.72, 1.0, smoothstep(-16.0, 4.0, v_p.y));
		glow = col * night * 0.10 * smoothstep(4.0, -14.0, v_p.y); // lit from below by its own lamps
	}
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
}
