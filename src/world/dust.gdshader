shader_type spatial;
// Soft points of light: the stars and gas of the galaxy.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float near = smoothstep(0.03, 0.35, -VERTEX.z); // nothing blinds you when you fly through it
	ALBEDO = COLOR.rgb * COLOR.a * pow(max(1.0 - d, 0.0), 2.2) * near;
}
