shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Anything that flaps: birds and giant sky rays. COLOR.r = how far out on the wing, COLOR.g = along the tail.
uniform vec3 back : source_color = vec3(0.10, 0.10, 0.11);
uniform vec3 belly : source_color = vec3(0.75, 0.73, 0.70);
uniform vec3 glow : source_color = vec3(0.2, 0.8, 1.0);
uniform float glow_on = 0.0;
uniform float beat = 9.0;
uniform float lift = 0.5;
uniform float fright = 0.0;
uniform float wander = 1.0;
varying float v_side;
varying vec3 v_o;
float r1(float n) { return fract(sin(n * 78.233) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	float a = r1(id + 1.0), b = r1(id + 7.0);
	v_o = VERTEX;
	float glide = smoothstep(-0.2, 0.4, sin(TIME * (0.3 + a * 0.3) + b * 20.0) + fright * 2.0); // flap, then glide
	float w = COLOR.r;
	VERTEX.y += sin(TIME * beat * (0.85 + a * 0.3) + b * 6.28 - w * 1.1) * w * w * lift * mix(0.12, 1.0, glide) + w * lift * 0.12;
	VERTEX.x += sin(TIME * beat * 0.4 + COLOR.g * 4.0) * COLOR.g * COLOR.g * lift * 0.5;
	VERTEX += vec3(sin(TIME * (0.5 + a) + b * 9.0), sin(TIME * (0.4 + b) + a * 9.0) * 0.6, cos(TIME * (0.45 + a) + b * 5.0)) * wander * (1.0 + fright * 2.0);
	v_side = NORMAL.y;
}
void fragment() {
	bool up = FRONT_FACING;
	NORMAL = up ? NORMAL : -NORMAL;
	float spots = smoothstep(0.80, 0.9, sin(v_o.x * 0.55) * sin(v_o.z * 0.42 + v_o.x * 0.2));
	ALBEDO = up ? back : belly;
	EMISSION = glow * glow_on * spots * (up ? 1.0 : 0.3);
	ROUGHNESS = 0.7;
	BACKLIGHT = vec3(0.12);
}
