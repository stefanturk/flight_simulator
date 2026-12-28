shader_type spatial;
// Hollow moon and its rocks. COLOR.r = 1 on the inside, where crystal veins glow.
uniform vec3 rock_tint = vec3(1.0);
uniform vec3 glow : source_color = vec3(0.6, 0.35, 1.0);
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 nn;
void vertex() {
	p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz));
	nn = NORMAL;
}
vec3 tri_rock(vec3 q, vec3 w) { return texture(rock, q.zy).rgb * w.x + texture(rock, q.xz).rgb * w.y + texture(rock, q.xy).rgb * w.z; }
vec3 tri_bumps(vec3 q, vec3 w) { return texture(bumps, q.zy).rgb * w.x + texture(bumps, q.xz).rgb * w.y + texture(bumps, q.xy).rgb * w.z; }
vec3 tri_noise_tex(vec3 q, vec3 w) { return texture(noise_tex, q.zy).rgb * w.x + texture(noise_tex, q.xz).rgb * w.y + texture(noise_tex, q.xy).rgb * w.z; }
void fragment() {
	vec3 w = pow(abs(normalize(nn)), vec3(4.0));
	w /= w.x + w.y + w.z;
	float px = length(fwidth(p));
	vec3 near = tri_rock(p / 42.0, w);
	vec3 wide = tri_rock(p / 390.0, w);
	float n = tri_noise_tex(p / 1500.0, w).r;
	vec3 c = mix(near, wide, clamp(px / 1.2, 0.35, 1.0)) * mix(vec3(1.0), rock_tint, 0.7);
	c *= 0.55 + 0.75 * n;
	vec3 b = tri_bumps(p / 390.0, w) * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + TANGENT * b.x * 0.7 + BINORMAL * b.y * 0.7);
	ALBEDO = c;
	ROUGHNESS = 0.93;
	SPECULAR = 0.3;
	float v = abs(tri_noise_tex(p / 620.0 + 0.37, w).r - 0.5);
	float vein = (1.0 - smoothstep(0.004, 0.022, v)) * smoothstep(0.52, 0.64, n);
	AO = mix(1.0, 0.16, COLOR.r); // little daylight gets in
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = glow * COLOR.r * (vein * 1.3 + 0.004);
}
