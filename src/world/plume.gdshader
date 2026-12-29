shader_type spatial;
render_mode cull_disabled, shadows_disabled, unshaded, skip_vertex_transform;
// The ash cloud over a volcano: soft balls that rise, spread and drift. Solid specks, so the sky never paints over it.
#include "res://addons/tidewater/shaders/include/tidewater_common.gdshaderinc"
uniform float tall = 3600.0;
uniform float wide = 260.0;
uniform float fury = 0.0; // 1 while it erupts
varying flat float v_up;
varying flat float v_id;
varying vec2 v_q;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	float id = float(INSTANCE_ID);
	float r1 = h21(vec2(id, 3.7)), r2 = h21(vec2(id, 9.1));
	float k = fract((id + r1 * 0.6) / 64.0 + TIME * 0.0085);
	float a = r2 * TAU + k * 2.0;
	float up = pow(k, 0.72);
	vec3 at = vec3(cos(a) * wide * (0.25 + k * 2.6), up * tall, sin(a) * wide * (0.25 + k * 2.6)) + vec3(0.72, 0.0, 0.45) * tall * k * k * 1.3;
	float size = wide * (0.55 + 3.4 * pow(k, 0.8)) * (0.75 + 0.5 * r1);
	vec3 mid = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	v_q = VERTEX.xy * 2.0;
	VERTEX = mid + vec3(VERTEX.xy * 2.0 * size, 0.0);
	v_up = k; v_id = id + r1;
}
void fragment() {
	float r = length(v_q);
	float roll = TIME * 0.045;
	float n = vn(v_q * 1.7 + v_id * 13.0 + vec2(0.0, -roll)) * 0.55 + vn(v_q * 4.1 + v_id * 7.0 + vec2(0.0, -roll * 2.0)) * 0.3 + vn(v_q * 9.7 + v_id) * 0.15;
	float solid = smoothstep(0.92, 0.66, r + (0.5 - n) * 0.85) * smoothstep(1.0, 0.55, v_up) * smoothstep(0.0, 0.03, v_up) * mix(0.88, 1.0, fury);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy + mod(TIME * 60.0, 64.0) * 5.588238, vec2(0.06711056, 0.00583715))));
	if (grain > solid) discard;
	vec3 nv = normalize(vec3(v_q + (n - 0.5) * 0.9, sqrt(max(1.0 - r * r, 0.05))));
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	float sun = clamp(dot(nw, tw_sun_direction) * 0.65 + 0.35, 0.0, 1.0);
	vec3 ash = mix(vec3(0.10, 0.092, 0.088), vec3(0.34, 0.33, 0.33), smoothstep(0.0, 0.8, v_up)) * (0.55 + 0.9 * n);
	ALBEDO = ash * (tw_sun_color * sun * 0.30 + tw_sky_irradiance * (0.55 + 0.35 * nw.y))
		+ vec3(3.2, 0.62, 0.06) * smoothstep(0.07 + 0.09 * fury, 0.0, v_up) * n * n * (0.45 + 1.3 * fury); // lit from below by the lava
}
