shader_type spatial;
// People on the pavement: the legs and arms swing, clothes and skin differ from one to the next.
varying vec4 v_me;
varying vec3 v_col;
void vertex() {
	v_me = INSTANCE_CUSTOM;
	v_col = COLOR.rgb;
	float swing = sin(TIME * (5.0 + v_me.a * 2.0) + v_me.r * 40.0) * (COLOR.b * 2.0 - 1.0);
	float leg = COLOR.r;
	float arm = step(0.2, abs(COLOR.b - 0.5)) * (1.0 - leg);
	VERTEX.z += swing * (leg * (0.85 - VERTEX.y) * 0.45 + arm * (1.38 - VERTEX.y) * 0.4);
}
void fragment() {
	vec3 top = 0.10 + 0.55 * (0.5 + 0.5 * cos(6.283 * (v_me.g + vec3(0.0, 0.33, 0.67)))) * v_me.b;
	vec3 legs = mix(vec3(0.03, 0.04, 0.08), vec3(0.22, 0.17, 0.12), v_me.r);
	vec3 skin = mix(vec3(0.10, 0.05, 0.03), vec3(0.62, 0.40, 0.29), fract(v_me.r * 7.3));
	ALBEDO = mix(mix(top, legs, v_col.r), skin, v_col.g);
	ROUGHNESS = 0.85;
}
