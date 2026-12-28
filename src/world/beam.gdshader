shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// A column of light. It is solid, not see-through: the air is painted over anything see-through in front of the sky.
uniform vec3 glow : source_color = vec3(1.0, 0.7, 0.3);
instance uniform float lit = 1.0;
void fragment() {
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float run = 0.85 + 0.15 * sin(UV.y * 260.0 + TIME * 14.0);
	ALBEDO = (glow * (0.7 + 1.6 * f) + vec3(1.0) * pow(f, 5.0) * 1.1) * run * lit;
}
