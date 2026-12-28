shader_type spatial;
// Old black stone with carved, glowing writing: the gates and the Warden.
// UV = metres along and across a face. COLOR.r = 1 on faces that carry writing, COLOR.g = random per block.
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 stone : source_color = vec3(0.36, 0.35, 0.38);
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.22);
uniform float cell = 11.0; // size of one letter
instance uniform float lit = 0.0;
varying vec3 p;
varying vec3 nn;
float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
float stroke(vec2 q, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(q - a - d * clamp(dot(q - a, d) / max(dot(d, d), 1e-4), 0.0, 1.0));
}
void vertex() { p = VERTEX; nn = NORMAL; }
void fragment() {
	vec3 w = pow(abs(normalize(nn)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 q = p / 26.0;
	vec3 near = texture(rock, q.zy).rgb * w.x + texture(rock, q.xz).rgb * w.y + texture(rock, q.xy).rgb * w.z;
	q *= 0.21;
	vec3 wide = texture(rock, q.zy).rgb * w.x + texture(rock, q.xz).rgb * w.y + texture(rock, q.xy).rgb * w.z;
	q = p / 34.0;
	vec3 b = (texture(bumps, q.zy).rgb * w.x + texture(bumps, q.xz).rgb * w.y + texture(bumps, q.xy).rgb * w.z) * 2.0 - 1.0;
	float lum = dot(near, vec3(0.33)), big = dot(wide, vec3(0.33));
	vec3 col = stone * (0.25 + lum * 1.3) * (0.5 + big * 1.5) * (0.8 + 0.4 * COLOR.g);
	// letters: a few strokes between nine points of each cell, different in every cell
	vec2 u = UV / cell;
	vec2 id = floor(u);
	vec2 f = fract(u) * 1.5 - 0.25;
	float d = 1.0;
	for (int i = 0; i < 4; i++) {
		float r = h21(id + float(i) * 7.31), s = h21(id.yx + float(i) * 3.17 + 0.5);
		vec2 a = floor(vec2(r, fract(r * 17.0)) * 3.0) * 0.5;
		vec2 e = floor(vec2(s, fract(s * 13.0)) * 3.0) * 0.5;
		d = min(d, stroke(f, a, e));
	}
	float px = max(length(fwidth(u)) * 1.5, 1e-4);
	float mark = (1.0 - smoothstep(0.055, 0.055 + px, d)) * COLOR.r * clamp(0.35 / px, 0.0, 1.0);
	// thin lines along both edges of the writing
	ALBEDO = col * (1.0 - mark * 0.7);
	NORMAL = normalize(NORMAL + TANGENT * b.x * 0.5 + BINORMAL * b.y * 0.5);
	ROUGHNESS = mix(0.45, 0.8, lum);
	SPECULAR = 0.5;
	float beat = 0.75 + 0.25 * sin(TIME * 1.7 + UV.x * 0.02 + COLOR.g * 6.0);
	float worn = smoothstep(0.12, 0.35, big + h21(id) * 0.2);
	EMISSION = glow * mark * beat * mix(0.25, 1.0, worn) * lit;
}
