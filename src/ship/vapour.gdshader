shader_type spatial;
render_mode cull_disabled, shadows_disabled, unshaded, depth_draw_always, blend_mix;
// The white cloud that jumps off the wings in a hard pull.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// UV.x = 0 at the body, 1 at the tip; UV.y = 0 at the front of the wing, 1 where it has blown away.
#include "res://addons/tidewater/shaders/include/tidewater_common.gdshaderinc"
uniform float amount = 0.0;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	VERTEX.y += (vn(vec2(UV.x * 5.0, UV.y * 4.0 - TIME * 9.0)) - 0.4) * 0.45 * UV.y;
}
void fragment() {
	float n = vn(vec2(UV.x * 5.0, UV.y * 2.0 - TIME * 8.0)) * 0.6 + vn(vec2(UV.x * 13.0, UV.y * 4.0 - TIME * 15.0)) * 0.4;
	float shape = smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.25, UV.y) * smoothstep(1.0, 0.72, UV.x) * smoothstep(0.0, 0.08, UV.x);
	float solid = clamp((n * 1.5 - 1.15 + amount * 1.15) * shape, 0.0, 0.85) * smoothstep(0.0, 0.15, amount);
	solid *= 0.62; // three sheets lie over each other
	if (solid < 0.004) discard;
	// smooth over anything solid, specks over the sky: see src/war/ribbon.gdshader
	float behind = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (behind > FRAGCOORD.z) discard;
	if (behind <= 0.0) {
		if (solid <= fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588 * mod(floor(TIME * 60.0), 64.0), vec2(0.06711056, 0.00583715))))) discard;
		ALPHA = 1.0;
		DEPTH = FRAGCOORD.z;
	} else {
		ALPHA = solid;
		DEPTH = behind;
	}
	ALBEDO = vec3(0.80) * (tw_sun_color * 0.22 * max(tw_sun_direction.y + 0.25, 0.0) + tw_sky_irradiance * 0.55);
}
