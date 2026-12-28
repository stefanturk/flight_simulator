shader_type spatial;
// Giant growths and rock forms: scanned rock wrapped from three sides, moss or snow on top, glow in the cracks.
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 body : source_color = vec3(0.6, 0.55, 0.5);
uniform vec3 top : source_color = vec3(0.2, 0.3, 0.1);
uniform vec3 glow : source_color = vec3(0.1, 0.8, 0.9);
uniform float glow_on = 0.0;
uniform float glassy = 0.0;
varying vec3 v_p;
varying vec3 v_n;
varying vec3 v_up;
void vertex() {
	v_p = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz + float(INSTANCE_ID) * 17.0; // real metres at any size
	v_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_p = VERTEX * length(MODEL_MATRIX[0].xyz) + float(INSTANCE_ID) * 17.0;
	v_up = NORMAL;
}
void fragment() {
	vec3 w = pow(abs(v_up), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 p = v_p / 22.0;
	vec3 c = texture(rock, p.zy).rgb * w.x + texture(rock, p.xz).rgb * w.y + texture(rock, p.xy).rgb * w.z;
	vec3 big = texture(rock, p.zy * 0.17).rgb * w.x + texture(rock, p.xz * 0.17).rgb * w.y + texture(rock, p.xy * 0.17).rgb * w.z;
	vec3 t = (texture(rock_n, p.zy).xyz * w.x + texture(rock_n, p.xz).xyz * w.y + texture(rock_n, p.xy).xyz * w.z) * 2.0 - 1.0;
	float lum = dot(c, vec3(0.33)), lb = dot(big, vec3(0.33));
	vec3 col = body * (lum * 1.5 + 0.18) * (lb * 1.6 + 0.45);
	float moss = smoothstep(0.35, 0.75, v_up.y + (lb - 0.3) * 0.9) * (1.0 - glassy);
	col = mix(col, top * (0.35 + lum * 1.3), moss);
	ALBEDO = mix(col, body * 0.35, glassy * 0.7);
	ROUGHNESS = mix(0.9 - lum * 0.15, 0.10, glassy);
	SPECULAR = mix(0.3, 0.9, glassy);
	float crack = smoothstep(0.24, 0.10, lum) * (1.0 - moss);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	EMISSION = glow * glow_on * (crack * 1.4 + glassy * (0.10 + rim * 0.55));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(t.x, 0.0, t.y, 0.0)).xyz * 0.55 * (1.0 - glassy * 0.7));
}
