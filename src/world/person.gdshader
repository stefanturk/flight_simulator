shader_type spatial;
render_mode cull_disabled;
// People on the pavement: the legs and arms swing, clothes, hair and skin differ from one to the next. See folk.gd.
uniform vec3 accent : source_color = vec3(0.1, 0.7, 0.8);
const vec3 CLOTH[10] = {vec3(0.045, 0.055, 0.085), vec3(0.30, 0.29, 0.27), vec3(0.028, 0.028, 0.03), vec3(0.16, 0.10, 0.06), vec3(0.09, 0.11, 0.07), vec3(0.42, 0.40, 0.36), vec3(0.22, 0.045, 0.035), vec3(0.10, 0.15, 0.22), vec3(0.30, 0.22, 0.10), vec3(0.13, 0.13, 0.14)};
varying flat vec4 v_me;
varying vec4 v_col;
varying vec3 v_at;
float h11(float x) { return fract(sin(x * 91.7) * 4371.3); }
void vertex() {
	v_me = INSTANCE_CUSTOM;
	v_col = COLOR;
	float t = TIME * (5.0 + v_me.a * 2.0) + v_me.r * 40.0, side = COLOR.b * 2.0 - 1.0;
	float leg = COLOR.r, arm = step(0.2, abs(COLOR.b - 0.5)) * (1.0 - leg);
	float hip = max(0.88 - VERTEX.y, 0.0), low = max(0.46 - VERTEX.y, 0.0), swing = sin(t) * side;
	VERTEX.z += swing * (leg * hip * 0.48 - arm * max(1.38 - VERTEX.y, 0.0) * 0.42);
	VERTEX.z += leg * low * 0.55 * max(cos(t) * side, 0.0); // the knee bends as the foot comes forward
	VERTEX.y += leg * low * 0.30 * max(-cos(t) * side, 0.0);
	VERTEX.z -= arm * max(1.08 - VERTEX.y, 0.0) * 0.35; // elbows
	VERTEX.y += (1.0 - leg) * abs(cos(t)) * 0.025;
	VERTEX.xz *= 0.92 + 0.2 * v_me.b;
	VERTEX.y *= 0.92 + 0.14 * v_me.g;
	v_at = VERTEX;
}
void fragment() {
	vec3 top = CLOTH[int(v_me.g * 9.99)] * (0.8 + 0.5 * h11(v_me.b));
	if (h11(v_me.r + 3.0) > 0.86) top = accent * 0.35;
	vec3 legs = CLOTH[int(h11(v_me.b + 1.0) * 4.99)] * 0.8;
	vec3 skin = mix(vec3(0.085, 0.042, 0.026), vec3(0.52, 0.32, 0.23), h11(v_me.r * 7.3));
	vec3 hair = mix(vec3(0.012, 0.010, 0.009), h11(v_me.g + 5.0) > 0.8 ? vec3(0.34, 0.22, 0.10) : vec3(0.08, 0.04, 0.02), h11(v_me.b + 9.0));
	vec3 c = mix(mix(top, legs, v_col.r), skin, v_col.g);
	c *= mix(1.0, 0.5, smoothstep(0.90, 0.86, v_at.y) * step(0.82, v_at.y) * (1.0 - v_col.r) * (1.0 - v_col.g)); // the belt
	if (v_col.a < 0.75) c = v_col.a > 0.25 ? hair : vec3(0.03, 0.026, 0.024);
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.6, v_col.g);
	SPECULAR = 0.3;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
