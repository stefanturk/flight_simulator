shader_type spatial;
render_mode unshaded, shadows_disabled;
// Flying cars. They run along the streets at several heights, all moved here so they cost almost nothing.
// INSTANCE_CUSTOM = across, height, start, speed (negative: the other way). COLOR.r > 0.5: along x instead of z.
uniform float span = 1000.0;
uniform float bend = 100000.0;
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
uniform float clock = 0.0; // the same clock as city.gd, which works out who was hit
varying vec3 v_p;
varying float v_way;
void vertex() {
	v_p = VERTEX;
	v_way = sign(INSTANCE_CUSTOM.w);
	float reach = sqrt(max(span * span - INSTANCE_CUSTOM.x * INSTANCE_CUSTOM.x, 1.0));
	float s = fract(INSTANCE_CUSTOM.z + clock * INSTANCE_CUSTOM.w / (2.0 * reach)) * 2.0 - 1.0;
	float small = smoothstep(1.0, 0.94, abs(s));
	vec3 v = VERTEX * small;
	if (v_way < 0.0) v.z = -v.z;
	vec3 at = vec3(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, s * reach);
	v += at;
	if (COLOR.r > 0.5) v = vec3(v.z, v.y, -v.x);
	v.y -= dot(v.xz, v.xz) / (2.0 * bend);
	VERTEX = v;
}
void fragment() {
	float front = smoothstep(2.0, 5.0, v_p.z), back = smoothstep(-2.0, -5.0, v_p.z);
	ALBEDO = vec3(0.03, 0.035, 0.04) + vec3(1.0, 0.9, 0.7) * front * mix(1.2, 4.0, night) + vec3(1.0, 0.06, 0.03) * back * mix(1.0, 3.2, night) + trim * step(v_p.y, -0.5) * mix(0.5, 2.0, night);
}
