shader_type spatial;
// Flat little mirrors on a ball, each looking its own way.
varying vec3 n;
float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
void vertex() { n = NORMAL; }
void fragment() {
	vec3 d = normalize(n);
	float rows = 44.0;
	float row = floor(acos(clamp(d.y, -1.0, 1.0)) / PI * rows);
	float lat = (row + 0.5) / rows * PI;
	float many = max(floor(sin(lat) * rows * 2.0), 3.0);
	float a = atan(d.z, d.x) / TAU + 0.5;
	float col = floor(a * many);
	float lon = ((col + 0.5) / many - 0.5) * TAU;
	vec2 e = vec2(fract(a * many), fract(acos(clamp(d.y, -1.0, 1.0)) / PI * rows));
	vec2 g = min(e, 1.0 - e);
	float px = length(fwidth(e));
	float seam = 1.0 - smoothstep(0.03, 0.06 + min(px, 0.3), min(g.x, g.y));
	float r = h21(vec2(row, col));
	vec3 face = vec3(cos(lon) * sin(lat), cos(lat), sin(lon) * sin(lat));
	face = normalize(face + (vec3(r, fract(r * 7.0), fract(r * 13.0)) - 0.5) * 0.10);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
	ALBEDO = mix(vec3(0.95), vec3(0.03), seam);
	METALLIC = 1.0 - seam;
	ROUGHNESS = mix(0.06, 0.8, seam);
	float flash = step(0.93, fract(r * 91.0 + TIME * 0.35));
	EMISSION = (0.5 + 0.5 * cos(TAU * (r + vec3(0.0, 0.33, 0.67)))) * flash * 2.5 * (1.0 - seam);
}
