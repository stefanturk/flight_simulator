shader_type spatial;
// Black glass, with slow lines of light under it.
varying vec3 v_p;
void vertex() { v_p = normalize(VERTEX); }
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float a = atan(v_p.z, v_p.x);
	float line = 0.0;
	for (int i = 0; i < 4; i++) {
		float f = float(i);
		float w = v_p.y * (3.0 + f * 2.0) + sin(a * (2.0 + f) + TIME * (0.13 + 0.05 * f)) * 0.6 + f;
		line += smoothstep(0.05 + fwidth(w), 0.0, abs(fract(w) - 0.5)) * step(0.55, fract(a * (1.5 + f) / 6.2832 + f * 0.37 + TIME * 0.02));
	}
	ALBEDO = vec3(0.004);
	METALLIC = 0.4;
	ROUGHNESS = 0.06;
	EMISSION = vec3(1.0, 0.5, 0.18) * line * 0.9 + vec3(0.35, 0.2, 0.9) * rim * 0.8;
}
