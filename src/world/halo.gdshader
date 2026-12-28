shader_type spatial;
render_mode diffuse_lambert_wrap;
// The great ring. COLOR.r = 1 on the inner face, where old land and seas still cling. UV = metres along and across.
uniform vec3 flora = vec3(1.0);
uniform vec3 rock_tint = vec3(1.0);
uniform vec3 glow : source_color = vec3(0.25, 0.75, 1.0);
uniform float night = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	float px = max(length(fwidth(UV)), 1e-3);
	// metal: plates in three sizes, with thin light seams
	vec2 p = UV;
	vec3 metal = vec3(0.30, 0.31, 0.33);
	float line = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 s = i == 0 ? vec2(377.0, 150.0) : (i == 1 ? vec2(94.0, 50.0) : vec2(23.5, 12.5));
		vec2 q = p;
		q.x += floor(q.y / s.y) * s.x * 0.5;
		vec2 id = floor(q / s);
		vec2 e = min(fract(q / s), 1.0 - fract(q / s)) * s;
		metal *= 0.86 + 0.28 * h21(id + s);
		float w = i == 0 ? 2.2 : (i == 1 ? 0.7 : 0.25);
		float seam = (1.0 - smoothstep(w, w + px, min(e.x, e.y))) * clamp(w * 2.0 / px, 0.0, 1.0);
		metal *= 1.0 - seam * 0.6;
		if (i == 0) line = seam;
	}
	// land
	vec2 u = UV / 5200.0;
	float n = texture(noise_tex, u).r * 0.55 + texture(noise_tex, u * 3.1 + 0.3).r * 0.28 + texture(noise_tex, u * 9.7 + 0.7).r * 0.17;
	float fine = texture(noise_tex, UV / 140.0).r;
	vec3 stone = texture(rock, UV / 60.0).rgb * mix(vec3(1.0), rock_tint, 0.8);
	vec3 far_stone = vec3(0.34, 0.29, 0.23) * rock_tint;
	stone = mix(stone, far_stone, clamp(px / 14.0, 0.0, 0.8));
	vec3 grass = vec3(0.085, 0.13, 0.045) * flora * (0.7 + fine * 0.7);
	vec3 land = mix(grass, stone, smoothstep(0.56, 0.66, n + (fine - 0.5) * 0.06));
	land = mix(land, vec3(0.80, 0.83, 0.88), smoothstep(0.70, 0.75, n));
	land = mix(vec3(0.46, 0.40, 0.29), land, smoothstep(0.447, 0.462, n));
	float sea = 1.0 - smoothstep(0.440, 0.446, n);
	land = mix(land, vec3(0.012, 0.045, 0.075), sea);
	float across = abs(UV.y) / 450.0;
	float inner = COLOR.r * (1.0 - smoothstep(0.90, 0.93, across + (fine - 0.5) * 0.04));
	ALBEDO = mix(metal, land, inner);
	METALLIC = 0.55 * (1.0 - inner);
	ROUGHNESS = mix(0.42, mix(0.92, 0.12, sea), inner);
	SPECULAR = 0.5;
	EMISSION = glow * line * (1.0 - inner) * mix(0.55, 0.12, night) + glow * COLOR.g * mix(2.2, 0.5, night);
}
