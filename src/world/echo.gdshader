shader_type spatial;
render_mode unshaded, shadows_disabled;
// A plane from a time that no longer happened: thin lines of light, with pieces missing.
void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	float line = step(0.5, fract(FRAGCOORD.y * 0.25 - TIME * 6.0));
	float tear = fract(sin(floor(FRAGCOORD.y / 14.0) * 12.7 + floor(TIME * 9.0) * 3.1) * 43758.5);
	if (edge + line * 0.35 < 0.42 || tear > 0.90) discard;
	ALBEDO = mix(vec3(0.1, 0.55, 1.0), vec3(0.8, 1.0, 1.0), edge) * (0.7 + edge * 2.2);
}
