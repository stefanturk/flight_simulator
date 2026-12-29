shader_type spatial;
// The skin and the shell of something very old and very large. COLOR.r = shell, COLOR.g = eye.
uniform vec3 skin : source_color = vec3(0.20, 0.30, 0.22);
uniform vec3 shell : source_color = vec3(0.30, 0.24, 0.15);
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 v_p;
varying vec3 v_n;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec3 cells(vec2 p) { // distance to the nearest edge, its number, distance to the middle
	vec2 i = floor(p), f = fract(p);
	float a = 9.0, b = 9.0, id = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float me = h21(i + g);
		float d = length(g + 0.5 + 0.32 * (vec2(me, h21(i + g + 9.0)) - 0.5) - f);
		if (d < a) { b = a; a = d; id = me; } else if (d < b) b = d;
	}
	return vec3(b - a, id, a);
}
void vertex() { v_p = VERTEX; v_n = NORMAL; }
void fragment() {
	vec3 w = pow(abs(v_n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 t = texture(rock, v_p.zy / 26.0).rgb * w.x + texture(rock, v_p.xz / 26.0).rgb * w.y + texture(rock, v_p.xy / 26.0).rgb * w.z;
	float g = dot(t, vec3(0.5));
	vec2 q = v_n.y > 0.6 ? v_p.xz : vec2(atan(v_p.z, v_p.x) * 420.0, v_p.y * 1.6);
	vec3 big = cells(q / 105.0), small = cells((v_n.y > 0.5 ? v_p.xz : v_p.xy + v_p.zy * vec2(1.0, 0.0)) / 11.0);
	float ridge = smoothstep(0.0, 0.10, big.x);
	float rings = 0.5 + 0.5 * sin(big.z * 38.0 + g * 3.0);
	vec3 horn = shell * (0.55 + 0.9 * g) * (0.72 + 0.5 * big.y) * mix(0.35, 1.0, ridge) * (0.86 + 0.16 * rings);
	float moss = smoothstep(0.55, 0.85, g + v_n.y * 0.25 - big.z * 0.35);
	horn = mix(horn, vec3(0.055, 0.085, 0.025) * (0.6 + g), moss * 0.8);
	vec3 hide = skin * (0.5 + 0.9 * g) * (0.75 + 0.4 * small.y) * mix(0.55, 1.0, smoothstep(0.0, 0.16, small.x));
	hide = mix(hide, vec3(0.55, 0.52, 0.38) * (0.5 + g * 0.8), smoothstep(-0.1, -0.7, v_n.y)); // pale below
	vec3 col = mix(hide, horn, COLOR.r);
	float wet = smoothstep(16.0, -4.0, (MODEL_MATRIX * vec4(v_p, 1.0)).y);
	col *= mix(1.0, 0.55, wet);
	ALBEDO = COLOR.g > 0.5 ? vec3(0.012, 0.010, 0.006) : col;
	ROUGHNESS = COLOR.g > 0.5 ? 0.04 : mix(0.78, 0.28, wet);
	SPECULAR = 0.5;
}
