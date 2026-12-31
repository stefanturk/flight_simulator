shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// Plants from nowhere on Earth (strange.gd), standing on the ground like the trees do.
uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform float planet_radius = 100000.0;
uniform float reach = 2300.0;
uniform float size_min = 10.0;
uniform float size_max = 30.0;
uniform float limp = 0.3; // how much the wind moves it
uniform float thin = 0.5; // how much light comes through the flesh
uniform float spots = 0.5;
uniform float stripes = 0.5;
uniform float night = 0.0;
uniform vec4 wash = vec4(0.0, -1e6, 0.0, 0.0); // where your plane is, and how hard its air pushes
uniform vec3 stem : source_color = vec3(0.4, 0.35, 0.3);
uniform vec3 flesh : source_color = vec3(0.5, 0.2, 0.3);
uniform vec3 second : source_color = vec3(0.8, 0.7, 0.6);
uniform vec3 glow : source_color = vec3(0.2, 0.9, 0.8);
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // scanned roughness
instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
varying float v_rnd;
varying float v_size;
varying float v_woke; // 1 while you fly close by
varying vec3 v_obj;
varying vec3 v_tex; // how much each side of the wrapped texture shows
varying vec2 v_big; // broad patches and spots
varying vec3 v_loc; // 1 tall, before it is turned

float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn3(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

#include "res://src/terrain/holes.gdshaderinc"

void vertex() {
	vec4 id = INSTANCE_CUSTOM; // u, v, size, random
	vec2 uv = id.xy;
	float h = textureLod(heights, vec3((uv * 128.0 + 1.5) / 131.0, tile_center.w), 0.0).r;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 up = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	mat3 rot = mat3(MODEL_MATRIX);
	v_size = mix(size_min, size_max, id.z);
	vec3 base = MODEL_MATRIX[3].xyz + rot * ((d / L1 + c0 * inv) * planet_radius + up * (h - 0.35 - v_size * 0.012));
	if (hole_count > 0 && in_hole(base, rot * up, 4.0, 90.0, -5.0)) base -= rot * up * 1e6; // not in a tunnel
	float size = v_size * smoothstep(reach, reach * 0.82, distance(base, CAMERA_POSITION_WORLD));
	float a = id.w * 97.0;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec3 v = VERTEX, nn = NORMAL;
	v_obj = VERTEX * v_size + id.w * 50.0;
	v_loc = VERTEX;
	v_tex = pow(abs(NORMAL), vec3(4.0));
	v_tex /= v_tex.x + v_tex.y + v_tex.z;
	v_big = vec2(vn3(v_obj * 0.35), vn3(v_obj * 0.9 + 9.0));
	v.xz = turn * v.xz * mix(0.85, 1.15, fract(id.w * 13.7)); // no two quite the same
	nn.xz = turn * nn.xz;
	float bend = v.y * v.y * limp;
	v.x += (sin(TIME * 0.9 + a + v.y * 2.0) * 0.022 + 0.012) * bend;
	v.z += cos(TIME * 0.7 + a * 1.7 + v.y * 1.6) * 0.020 * bend;
	vec3 wu = rot * up;
	vec3 wx = normalize(cross(wu, vec3(0.31, 0.12, 0.94)));
	vec3 wz = cross(wx, wu);
	vec3 w = base + (wx * v.x + wu * v.y + wz * v.z) * size;
	// it leans away from the air your plane pushes aside, and lights up
	vec3 off = base + wu * size * 0.6 - wash.xyz;
	v_woke = wash.w * smoothstep(110.0, 25.0, length(off));
	w += normalize(off - wu * dot(off, wu) + wx * 0.01) * v_woke * v.y * v.y * size * 0.20 * (0.25 + limp);
	v_rnd = fract(id.w * 41.7 + id.z * 13.1);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (wx * nn.x + wu * nn.y + wz * nn.z));
}

void fragment() {
	float body = COLOR.b;
	// the one side of the wrapped texture that faces out most, dithered where two meet
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))) + mod(floor(TIME * 60.0), 64.0) * 0.61803);
	vec3 q = v_obj * vec3(0.16, 0.10, 0.16);
	vec2 at = n < v_tex.x ? q.zy : (n < v_tex.x + v_tex.y ? q.xz : q.xy);
	vec2 dx = dFdx(q.xy + q.zy) * 0.5, dy = dFdy(q.xy + q.zy) * 0.5;
	float real = dot(textureGrad(grain, at, dx, dy).rgb, vec3(0.8));
	float real2 = dot(textureGrad(grain, at * 4.3, dx * 4.3, dy * 4.3).rgb, vec3(0.8));
	float big = v_big.x, mid = clamp(real * 0.6, 0.0, 1.0), fine = clamp(real2 * 0.6, 0.0, 1.0);
	vec3 bark_ = stem * (0.55 + 0.75 * mid) * (0.8 + 0.4 * fine);
	vec3 skin = mix(flesh, flesh.gbr, (v_rnd - 0.5) * 0.22);
	skin = mix(skin, second, stripes * 0.45 * smoothstep(0.35, 0.75, 0.5 + 0.5 * sin(v_obj.y * 2.2 + big * 6.0)) * (1.0 - COLOR.r));
	skin = mix(skin, second, smoothstep(0.55, 0.70, v_big.y + (mid - 0.5) * 0.3) * step(0.35, spots) * spots);
	skin *= 0.62 + 0.55 * big;
	// fibres that run out from the stem, like the gills and veins of real plants, finer the closer you are
	float ang = atan(v_loc.z, v_loc.x) / TAU + 0.5;
	float out_ = length(v_loc.xz);
	float px = length(fwidth(v_loc)) / max(out_, 0.02);
	float vein = 0.5, thread = 0.5;
	if (out_ > 0.015) {
		vein = mix(0.5, abs(fract(ang * 34.0 + (big - 0.5) * 0.9) - 0.5) * 2.0, smoothstep(0.10, 0.02, px));
		thread = mix(0.5, abs(fract(ang * 132.0 + (mid - 0.5) * 1.6) - 0.5) * 2.0, smoothstep(0.028, 0.007, px));
	}
	skin *= mix(0.66, 1.16, smoothstep(0.0, 0.55, vein)) * mix(0.80, 1.12, thread);
	skin = mix(skin, stem * 0.55, 0.55 * smoothstep(0.50, 0.72, big * 0.6 + mid * 0.5) * (1.0 - COLOR.r)); // weathered patches
	skin = mix(vec3(dot(skin, vec3(0.3, 0.6, 0.1))), skin, 0.80);
	vec3 col = mix(bark_, skin, body) * mix(1.0, real * (0.45 + 0.55 * real2), 0.75);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// skin that is not perfectly smooth
	vec3 dn = vec3(mid - 0.5, fine - 0.5, big - 0.5) + vec3(real - 1.0, real2 - 1.0, real2 - real) * 0.35;
	NORMAL = normalize(NORMAL + dn * 0.55);
	float open_ = COLOR.g;
	ALBEDO = col * mix(0.55, 1.05, open_);
	BACKLIGHT = skin * body * thin * (0.35 + 0.45 * vein);
	AO = mix(0.4, 1.0, open_);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(0.9, 0.52 + 0.25 * fine, body);
	SPECULAR = 0.35;
	float pulse = 0.75 + 0.25 * sin(TIME * (0.5 + v_rnd) + v_rnd * 40.0 - v_obj.y * 0.3);
	float pores = smoothstep(0.62, 0.80, fine) * body * 0.4;
	EMISSION = glow * (COLOR.r * COLOR.r + pores * (0.15 + v_woke)) * pulse * (mix(0.22, 0.30, night) + v_woke * 0.5);
}
