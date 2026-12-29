shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform float power = 0.2;
uniform vec3 tint = vec3(0.12, 0.35, 1.0);
varying vec3 p;
void vertex() { p = VERTEX; } // cylinder, y from -0.5 (tail) to 0.5 (nozzle)
void fragment() {
	float along = 0.5 - p.y;
	float facing = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float fade = pow(1.0 - along, 2.2);
	float shock = 0.7 + 0.5 * pow(abs(cos(along * 26.0)), 6.0) * smoothstep(0.9, 0.05, along);
	float flick = 0.94 + 0.06 * sin(TIME * 91.0 + along * 20.0);
	vec3 hot = mix(mix(vec3(1.0), tint, 0.25), tint, smoothstep(0.0, 0.55, along));
	ALBEDO = hot * facing * fade * shock * flick * (0.4 + power * 9.0) * smoothstep(0.10, 0.45, power);
}
