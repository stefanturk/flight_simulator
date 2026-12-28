shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A round in flight: white-hot in the middle and coloured at the edge. Solid, so it shows against the sky.
uniform vec3 tone = vec3(1.0, 0.5, 0.15);
uniform float bright = 12.0;
uniform float core = 0.5;
varying float v_along;
void vertex() { v_along = VERTEX.z; }
void fragment() {
	float face = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	vec3 c = pow(COLOR.rgb * tone, vec3(2.3)) + 0.004;
	// hot in the middle of the front half, coloured toward the edge and the tail
	float hot = smoothstep(0.55, 1.0, face) * smoothstep(0.35, -0.3, v_along) * core;
	ALBEDO = mix(c, vec3(1.0), hot * 0.6) * bright * 0.36;
}
