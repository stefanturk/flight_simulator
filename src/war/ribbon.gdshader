shader_type spatial;
render_mode cull_disabled, depth_draw_always, blend_mix, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// Smoke and vapour trails. COLOR.rgb = smoke color, COLOR.a = thickness, UV.x runs along, UV.y across.
// CUSTOM0-free: UV2.x = heat near the motor.
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
varying vec4 v_c;
void vertex() { v_c = COLOR; }
void fragment() {
	float n = vn(vec2(UV.x * 0.16, UV.y * 2.0)) * 0.6 + vn(vec2(UV.x * 0.4, UV.y * 5.0 + 3.0)) * 0.4;
	float edge = 1.0 - abs(UV.y * 2.0 - 1.0);
	float a = smoothstep(0.0, 0.75, edge + (n - 0.5) * 0.9) * v_c.a;
	if (a < 0.004) discard;
	ALBEDO = v_c.rgb * mix(0.7, 1.1, n);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.6));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = vec3(1.0, 0.42, 0.10) * UV2.x * edge * 9.0;
	// Over land the smoke blends as usual and softens where it meets the ground. Over the sky it is made of solid
	// specks, because the air is painted later onto everything that has no depth.
	float behind = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (behind > FRAGCOORD.z) discard;
	if (behind <= 0.0) {
		if (a <= fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588 * mod(floor(TIME * 60.0), 64.0), vec2(0.06711056, 0.00583715))))) discard;
		ALPHA = 1.0;
		DEPTH = FRAGCOORD.z;
	} else {
		vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, behind, 1.0);
		ALPHA = a * clamp((VERTEX.z - q.z / q.w) * 0.35, 0.0, 1.0);
		DEPTH = behind;
	}
}
