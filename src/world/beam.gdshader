shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// A column of light. UV.y = 0 at the far end, 1 at the near end.
uniform vec3 glow : source_color = vec3(1.0, 0.7, 0.3);
uniform float fade_end = 1.0;
instance uniform float lit = 1.0;
void fragment() {
	float f = abs(dot(normalize(NORMAL), VIEW));
	float core = pow(f, 2.5);
	float along = mix(1.0, smoothstep(0.0, 0.9, UV.y), fade_end);
	float run = 0.8 + 0.2 * sin(UV.y * 90.0 + TIME * 9.0);
	ALBEDO = (glow * core + vec3(1.0) * pow(f, 14.0) * 0.6) * along * run * lit;
	ALPHA = 1.0;
}
