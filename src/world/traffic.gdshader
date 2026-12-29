shader_type spatial;
render_mode shadows_disabled;
// Flying cars. They run along the streets at several heights, all moved here so they cost almost nothing.
// INSTANCE_CUSTOM = across, height, start, speed (negative: the other way). COLOR.r > 0.5: along x instead of z.
// UV.x says what a part is: 0 paint, 1 glass, 2 head lamps, 3 tail lamps, 4 the glow underneath.
uniform float span = 1000.0;
uniform float bend = 100000.0;
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
uniform float clock = 0.0; // the same clock as city.gd, which works out who was hit
varying flat vec3 v_paint;
varying flat float v_part;
void vertex() {
	v_part = UV.x;
	float way = sign(INSTANCE_CUSTOM.w);
	float reach = sqrt(max(span * span - INSTANCE_CUSTOM.x * INSTANCE_CUSTOM.x, 1.0));
	float s = fract(INSTANCE_CUSTOM.z + clock * INSTANCE_CUSTOM.w / (2.0 * reach)) * 2.0 - 1.0;
	float small = smoothstep(1.0, 0.94, abs(s));
	vec3 v = VERTEX * small, n = NORMAL;
	if (way < 0.0) { v.xz = -v.xz; n.xz = -n.xz; }
	vec3 at = vec3(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y + sin(clock * 1.3 + INSTANCE_CUSTOM.z * 90.0) * 0.25, s * reach);
	v += at;
	if (COLOR.r > 0.5) { v = vec3(v.z, v.y, -v.x); n = vec3(n.z, n.y, -n.x); }
	v.y -= dot(v.xz, v.xz) / (2.0 * bend);
	VERTEX = v;
	NORMAL = n;
	float r = fract(INSTANCE_CUSTOM.z * 57.31), r2 = fract(INSTANCE_CUSTOM.z * 191.7);
	v_paint = r < 0.30 ? vec3(0.62) : (r < 0.52 ? vec3(0.03) : (r < 0.68 ? vec3(0.30, 0.31, 0.33) : (r < 0.84 ? trim * 0.45 : (r2 < 0.5 ? vec3(0.45, 0.04, 0.03) : vec3(0.55, 0.33, 0.03)))));
}
void fragment() {
	bool glass = v_part > 0.5 && v_part < 1.5;
	ALBEDO = glass ? vec3(0.012, 0.016, 0.02) : (v_part > 1.5 ? vec3(0.02) : v_paint);
	METALLIC = glass ? 0.0 : 0.35;
	ROUGHNESS = glass ? 0.08 : 0.32;
	if (v_part > 3.5) EMISSION = trim * mix(1.0, 3.0, night);
	else if (v_part > 2.5) EMISSION = vec3(1.0, 0.05, 0.02) * mix(1.4, 4.0, night);
	else if (v_part > 1.5) EMISSION = vec3(1.0, 0.92, 0.78) * mix(1.8, 6.0, night);
}
