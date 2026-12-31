shader_type spatial;
render_mode cull_disabled, shadows_disabled, unshaded, depth_draw_always, blend_mix;
// The mist that forms over the wings in a hard pull: thickest over the root, combed into fine threads by the air,
// and gone a wing's length behind. Several thin sheets lie over each other, so it has some depth.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
#include "res://addons/tidewater/shaders/include/tidewater_common.gdshaderinc"
uniform float amount = 0.0;
// UV.x = 0 at the body, 1 at the tip; UV.y = 0 at the front of the wing, 1 where it has blown away. UV2.x: which sheet, 0 to 1.
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	float roll = vn(vec2(UV.x * 4.0 + UV2.x * 9.0, UV.y * 3.0 - TIME * 7.0)) - 0.5;
	VERTEX.y += roll * 0.5 * UV.y * (0.4 + UV2.x);
	VERTEX.x += roll * 0.12 * UV.y;
}
void fragment() {
	float s = UV2.x * 17.0;
	float bend = vn(vec2(UV.x * 3.0 + s, UV.y * 2.0 - TIME * 5.0)) - 0.5;
	float across = UV.x + bend * 0.10 * UV.y;
	float cloud = vn(vec2(across * 4.0 + s, UV.y * 1.6 - TIME * 5.5)) * 0.6 + vn(vec2(across * 9.0 - s, UV.y * 3.4 - TIME * 11.0)) * 0.4;
	float threads = vn(vec2(across * 34.0 + s, UV.y * 1.3 - TIME * 4.5)) * 0.6 + vn(vec2(across * 71.0 - s, UV.y * 2.2 - TIME * 8.0)) * 0.4;
	float n = mix(cloud, threads, 0.30 + 0.25 * UV.y);
	float reach = mix(1.0, 0.45, UV.x) * (0.55 + 0.45 * amount); // short at the tip, long at the root
	float along = UV.y / reach;
	float shape = smoothstep(0.0, 0.28, along) * pow(clamp(1.0 - along, 0.0, 1.0), 1.4) * smoothstep(1.0, 0.55, UV.x) * smoothstep(0.0, 0.14, UV.x);
	float a = smoothstep(0.62 - amount * 0.45, 1.15 - amount * 0.35, n + shape * 0.35) * shape;
	a *= smoothstep(0.02, 0.35, abs(dot(normalize(NORMAL), VIEW))); // a sheet seen from its edge would be a line
	a = clamp(a * 0.62 * smoothstep(0.0, 0.2, amount), 0.0, 0.6);
	if (a < 0.003) discard;
	float behind = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (behind > FRAGCOORD.z) discard;
	ALPHA = a; // over the sky too: air.glsl paints the sky behind it
	DEPTH = behind;
	ALBEDO = vec3(0.80) * (tw_sun_color * 0.22 * max(tw_sun_direction.y + 0.25, 0.0) * mix(0.8, 1.15, n) + tw_sky_irradiance * 0.55);
}
