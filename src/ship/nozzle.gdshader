shader_type spatial;
render_mode unshaded;
// looking up the engine: white-hot ring, darker blades in the middle
uniform float heat = 1.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	vec2 q = vec2(abs(p.x) - 1.42, p.y - 0.02) / 0.335;
	float r = length(q);
	float ring = smoothstep(0.25, 0.8, r) * (1.0 - smoothstep(0.88, 1.0, r) * 0.5);
	float blades = 0.75 + 0.25 * sin(atan(q.y, q.x) * 18.0);
	float fire = smoothstep(0.3, 3.0, heat); // at idle you look into a dark pipe with a dull glow at the bottom
	ALBEDO = mix(vec3(0.30, 0.10, 0.03) * (0.25 + 0.6 * exp(-r * r * 5.0)) * (0.35 + 0.65 * blades), mix(vec3(0.05, 0.12, 0.3), vec3(0.5, 0.78, 1.0), ring) * mix(blades, 1.0, ring) * heat + vec3(0.8, 0.9, 1.0) * heat * 0.25 * exp(-r * r * 9.0), fire);
}
