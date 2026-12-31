shader_type spatial;
render_mode unshaded, shadows_disabled;
// A neighbour world, hanging in the sky. The air in front of it is added by air.glsl.
#include "res://src/sky/ring.gdshaderinc"
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float sunlight = 11.0;
uniform float gas = 0.0; // 1: bands of cloud, 0: land and sea, below 0: bare rock
uniform float seed = 0.0;
uniform vec3 low : source_color = vec3(0.3);
uniform vec3 high : source_color = vec3(0.6);
uniform vec3 deep : source_color = vec3(0.05, 0.1, 0.2);
uniform vec3 rim : source_color = vec3(0.4, 0.6, 1.0);
uniform float cities = 0.0;
uniform float ringed = 0.0;
uniform vec3 ring_axis = vec3(0.0, 1.0, 0.0);
varying vec3 v_n;
varying vec3 v_w;

float h3(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * noise(p); p = p * 2.03 + 11.7; a *= 0.5; }
	return s / 0.97;
}
void vertex() {
	v_n = normalize(VERTEX);
	v_w = normalize(mat3(MODEL_MATRIX) * VERTEX);
}
void fragment() {
	vec3 n = normalize(v_n), w = normalize(v_w);
	vec3 s = n + seed;
	vec3 col;
	float bump = 0.0;
	if (gas > 0.5) {
		float swirl = fbm(s * 3.0) - 0.5;
		float lat = n.y * 8.0 + swirl * 1.5;
		float b = noise(vec3(lat, seed, 1.0)) * 0.65 + noise(vec3(lat * 3.1, seed, 5.0)) * 0.35;
		float fine = fbm(vec3(s.x * 5.0, n.y * 34.0 + swirl * 6.0, s.z * 5.0));
		col = mix(low, high, smoothstep(0.25, 0.75, b)) * (0.78 + 0.44 * fine);
		vec3 eye = normalize(vec3(sin(seed * 3.0), -0.35, cos(seed * 3.0)));
		vec3 off = n - eye; off.y *= 1.9;
		col = mix(col, high * vec3(1.15, 0.72, 0.52), smoothstep(0.20, 0.13, length(off) + swirl * 0.06) * 0.8);
	} else {
		float h = fbm(s * 2.3);
		bump = h - fbm(s * 2.3 + 0.03);
		vec3 ground = mix(low, high, smoothstep(0.35, 0.68, fbm(s * 6.0)));
		if (gas < -0.5) {
			float pit = smoothstep(0.62, 0.70, noise(s * 9.0)) * 0.5 + smoothstep(0.66, 0.72, noise(s * 21.0)) * 0.3;
			col = ground * (0.7 + 0.6 * h) * (1.0 - pit * 0.45);
		} else {
			float land = smoothstep(0.495, 0.515, h);
			col = mix(deep * (0.7 + 0.6 * h), ground, land);
			col = mix(col, vec3(0.86, 0.9, 0.94), smoothstep(0.80, 0.86, abs(n.y) + (h - 0.5) * 0.25));
			float cl = smoothstep(0.50, 0.70, fbm(s * 3.2 + vec3(fbm(s * 5.0) * 0.9)));
			col = mix(col, vec3(0.88), cl * 0.85);
		}
	}
	float d = dot(w, sun_dir);
	float lit = max(d + bump * 0.8 * step(gas, 0.5), 0.0) * smoothstep(-0.02, 0.12, d);
	if (ringed > 0.5) { // the rings' shadow
		float k = dot(sun_dir, ring_axis);
		float t = -dot(w, ring_axis) / (abs(k) < 1e-3 ? 1e-3 : k);
		if (t > 0.0) lit *= 1.0 - 0.75 * ring_density(length(w + sun_dir * t));
	}
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float edge = 1.0 - max(dot(w, v), 0.0);
	vec3 c = col * lit;
	if (gas > -0.5) c = mix(c, rim * 1.1 * smoothstep(-0.12, 0.35, d), pow(edge, 3.0) * 0.75);
	c += mix(col, rim, 0.35) * 0.055; // the dark side is never quite black, or it looks like a hole in its own rings
	c *= vec3(1.0, 0.97, 0.92) * sunlight / PI;
	if (cities > 0.0) c += vec3(1.0, 0.66, 0.30) * smoothstep(0.56, 0.74, noise(s * 46.0)) * smoothstep(0.45, 0.6, fbm(s * 4.0)) * smoothstep(0.05, -0.12, d) * cities * 0.5;
	ALBEDO = c;
}
