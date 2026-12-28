shader_type spatial;
// A swollen, glowing weak spot: dark veined skin, bright inside, beating.
uniform vec3 glow : source_color = vec3(1.0, 0.42, 0.08);
varying vec3 o;
void vertex() {
	o = normalize(VERTEX);
	float beat = pow(0.5 + 0.5 * sin(TIME * 4.2), 4.0);
	VERTEX *= 1.0 + 0.10 * beat + 0.06 * sin(o.x * 7.0 + o.y * 5.0) * sin(o.z * 6.0);
}
void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float vein = 0.0;
	vec3 q = o * 3.0;
	for (int i = 0; i < 3; i++) {
		q += 0.7 * sin(q.zxy * 1.7 + float(i));
		vein = max(vein, 1.0 - smoothstep(0.03, 0.22, abs(sin(q.x) * cos(q.y))));
	}
	float beat = 0.6 + 0.4 * pow(0.5 + 0.5 * sin(TIME * 4.2), 4.0);
	ALBEDO = glow * 0.25;
	ROUGHNESS = 0.18;
	EMISSION = glow * (0.18 + 2.3 * pow(face, 2.2) * beat) * mix(1.0, 0.18, vein);
	RIM = 0.5;
}
