shader_type spatial;
render_mode skip_vertex_transform;
// Scanned boulders on a land tile, placed like the trees. Each is stretched and turned its own way.
uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform float planet_radius = 100000.0;
uniform float reach = 1700.0;
uniform float snow_line = 1500.0;
global uniform float weather_snow;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rock_tint = vec3(1.0);
uniform vec3 flora = vec3(1.0);
instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
varying vec3 v_p;
varying vec3 v_n;
varying float v_up;
varying float v_low;
varying float v_h;
#include "res://src/terrain/holes.gdshaderinc"

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	vec2 uv = id.xy;
	float h = textureLod(heights, vec3((uv * 128.0 + 1.5) / 131.0, tile_center.w), 0.0).r;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 up = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	mat3 rot = mat3(MODEL_MATRIX);
	float z = id.z;
	float size = 0.7 + 7.5 * z * z * z * z * z;
	vec3 base = MODEL_MATRIX[3].xyz + rot * ((d / L1 + c0 * inv) * planet_radius + up * (h - size * 0.22));
	if (hole_count > 0 && in_hole(base, rot * up, 4.0, 90.0, -5.0)) base -= rot * up * 1e6; // not in a tunnel
	float dist = distance(base, CAMERA_POSITION_WORLD);
	float far_ = reach * clamp(size / 5.0, 0.22, 1.0); // small stones vanish sooner
	size *= smoothstep(far_, far_ * 0.8, dist);
	float a = id.w * 97.0;
	mat3 turn = mat3(vec3(cos(a), 0, sin(a)), vec3(0, 1, 0), vec3(-sin(a), 0, cos(a)));
	vec3 fat = vec3(0.85 + 0.5 * fract(id.w * 13.7), 0.55 + 0.6 * fract(id.w * 29.3), 0.85 + 0.4 * fract(id.w * 47.1));
	float t = (fract(id.w * 71.0) - 0.5) * 0.9;
	mat3 tip = mat3(vec3(cos(t), sin(t), 0), vec3(-sin(t), cos(t), 0), vec3(0, 0, 1));
	vec3 v = turn * tip * (VERTEX * fat);
	vec3 n = normalize(turn * tip * (NORMAL / fat));
	vec3 wu = rot * up;
	vec3 wx = normalize(cross(wu, vec3(0.31, 0.12, 0.94)));
	vec3 wz = cross(wx, wu);
	v_p = v * size + id.w * 31.0;
	v_n = n;
	v_up = n.y;
	v_low = v.y;
	v_h = h;
	VERTEX = (VIEW_MATRIX * vec4(base + (wx * v.x + wu * v.y + wz * v.z) * size, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (wx * n.x + wu * n.y + wz * n.z));
}
void fragment() {
	vec3 w = pow(abs(v_n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = v_p / 5.0;
	vec3 g = texture(grain, p.zy).rgb * w.x + texture(grain, p.xz).rgb * w.y + texture(grain, p.xy).rgb * w.z;
	vec3 c = texture(rock, UV).rgb * (0.35 + 1.9 * dot(g, vec3(0.33))); // fine grain, for the big ones
	vec3 t = texture(rock_n, UV).xyz * 2.0 - 1.0;
	float lum = dot(c, vec3(0.33));
	float moss = smoothstep(1.02, 1.25, c.g / max(c.r, 0.001));
	vec3 col = mix(mix(vec3(lum), c, 0.7) * rock_tint, c * flora, moss);
	col = mix(col, vec3(0.75, 0.78, 0.82), smoothstep(0.35, 0.7, v_up) * smoothstep(snow_line * 0.95, snow_line * 1.15, v_h));
	col = mix(col, vec3(0.75, 0.78, 0.82), smoothstep(1.0 - weather_snow * 0.7, 1.2 - weather_snow * 0.7, v_up) * step(0.01, weather_snow));
	ALBEDO = col * mix(0.5, 1.0, smoothstep(-0.1, 0.45, v_low));
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(t.x, 0.0, t.y, 0.0)).xyz * 0.6);
}
