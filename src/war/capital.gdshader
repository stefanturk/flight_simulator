shader_type spatial;
// Skin of the big ship: plates of several sizes, small lit windows, and light strips inside the tunnel.
uniform vec3 paint : source_color = vec3(0.20, 0.205, 0.22);
uniform vec3 glow : source_color = vec3(1.0, 0.16, 0.06);
uniform float inside = 0.0;
uniform float marks = 0.955; // how rare the painted plates are
uniform float alarm = 0.0; // the core is about to blow
varying vec3 v_p;
varying vec3 v_n;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_p = VERTEX * sc + float(INSTANCE_ID) * vec3(13.7, 5.1, 9.3);
	v_n = NORMAL;
}
float plates(vec2 p, vec2 size, out float tone, float px) {
	p.x += floor(p.y / size.y) * size.x * 0.37;
	vec2 id = floor(p / size);
	vec2 e = min(fract(p / size), 1.0 - fract(p / size)) * size;
	tone = h21(id + size);
	return (1.0 - smoothstep(0.10, 0.22 + px, min(e.x, e.y))) * clamp(0.4 / px, 0.0, 1.0);
}
void fragment() {
	vec3 a = abs(v_n);
	vec2 p = a.y > 0.6 ? v_p.xz : (a.x > a.z ? v_p.zy : v_p.xy);
	if (inside > 0.5) p = vec2(v_p.z, atan(v_p.y, v_p.x) * 36.0);
	float px = max(length(fwidth(p)), 1e-3);
	float t1, t2, t3;
	float s1 = plates(p, vec2(34.0, 21.0), t1, px);
	float s2 = plates(p, vec2(9.0, 5.5), t2, px);
	float s3 = plates(p, vec2(110.0, 63.0), t3, px);
	vec3 c = paint * (0.62 + t1 * 0.45 + (t2 - 0.5) * 0.25 + (t3 - 0.5) * 0.35);
	c *= 1.0 - max(s1 * 0.7, s2 * 0.45);
	c = mix(c, glow * 0.22, step(marks, t1) * (1.0 - inside)); // a few painted plates
	ALBEDO = c;
	METALLIC = 0.35;
	ROUGHNESS = 0.45 + t2 * 0.25;
	vec2 cell = p / vec2(2.6, 4.2);
	vec2 f = fract(cell);
	float win = step(0.3, f.x) * step(f.x, 0.7) * step(0.4, f.y) * step(f.y, 0.62) * step(0.80, h21(floor(cell))) * step(0.72, t1);
	win *= clamp(1.4 - px * 0.7, 0.0, 1.0) * (1.0 - inside) * step(a.y, 0.6);
	EMISSION = vec3(1.0, 0.78, 0.5) * win * 2.2;
	if (inside > 0.5) {
		float ring = smoothstep(1.1, 0.5, abs(fract(v_p.z / 40.0) - 0.5) * 40.0);
		float strip = smoothstep(0.75, 0.35, abs(fract(p.y / 56.55) - 0.5) * 56.55);
		float pulse = mix(1.0, 0.35 + 1.6 * step(0.5, fract(TIME * 2.6)), alarm);
		EMISSION += mix(glow, vec3(1.0, 0.02, 0.0), alarm) * (ring * 5.0 + strip * 1.6) * pulse + c * glow * 0.9 * pulse;
	}
}
