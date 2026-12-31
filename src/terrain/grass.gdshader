shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, shadows_disabled;
// Real blades of grass on the finest pieces of ground, only close to you. Every blade looks up how high the ground is
// and takes its colour from the ground below it. VERTEX = place in the patch (x, z: 0..1), y = how far up the blade;
// UV = side of the blade (-1..1), its own number; UV2 = two more numbers.

uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform sampler2DArray normals : filter_linear, repeat_disable;
uniform sampler2DArray land_cover : filter_linear, repeat_disable;
uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_arm : filter_linear_mipmap, repeat_enable;
uniform float planet_radius = 100000.0;
uniform float snow_line = 1500.0;
uniform vec3 flora = vec3(1.0);
uniform float dunes = 0.0;
uniform float reach = 75.0;
uniform vec3 jet_at; // your ship
uniform vec3 jet_way; // where its exhaust blows
uniform float jet = 0.0;
uniform vec3 town_at; // the nearest town: nothing grows on its runway or its streets
uniform mat3 town_axes;
uniform vec4 town_one; // its outline, see layout.gd
uniform vec4 town_two;
uniform vec3 town; // radius, half the runway, 1 in a great city
global uniform float weather_snow;

instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
instance uniform vec4 tile_wrap;
instance uniform vec4 patch_at; // corner in the tile (0..1), size, width of a blade

#include "res://src/terrain/holes.gdshaderinc"
varying vec3 v_col;
varying float v_up;

vec2 tex_uv(vec2 uv) { return (uv * 128.0 + 1.5) / 131.0; }
vec3 oct_decode(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	float t = max(-n.z, 0.0);
	n.x += n.x >= 0.0 ? -t : t;
	n.y += n.y >= 0.0 ? -t : t;
	return normalize(n);
}

void vertex() {
	vec2 uv = patch_at.xy + VERTEX.xz * patch_at.z;
	float layer = tile_center.w, up = VERTEX.y;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	float h = textureLod(heights, vec3(tex_uv(uv), layer), 0.0).r;
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 n = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	vec3 lp = (d / L1 + c0 * inv) * planet_radius + n * h;
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 at = MODEL_MATRIX[3].xyz + rot * lp;
	vec3 sky = rot * n;
	float dist = distance(at, CAMERA_POSITION_WORLD);
	// where grass grows: the same rules as in terrain.gdshader
	vec4 nm = textureLod(normals, vec3(tex_uv(uv), layer), 0.0);
	vec4 lc = textureLod(land_cover, vec3(tex_uv(uv), layer), 0.0);
	vec3 gn = oct_decode(nm.xy);
	float moist = nm.z, erosion = nm.a, flat_ = dot(gn, n);
	vec3 pp = tile_wrap.xyz + lp;
	vec2 bu = pp.xz + pp.y * vec2(0.7, 0.4);
	float big = textureLod(tex_arm, vec3(bu / 1024.0, 1.0), 0.0).g * 0.6 + textureLod(tex_arm, vec3(bu.yx / 256.0, 5.0), 0.0).g * 0.4;
	float ragged = (big - 0.5) * 0.7;
	float grow = smoothstep(0.80, 0.90, flat_ + ragged * 0.3 + (moist - 0.5) * 0.12) * smoothstep(snow_line * 0.9, snow_line * 0.5, h + ragged * 500.0);
	grow *= smoothstep(6.0, 11.5, h + ragged * 10.0) * (1.0 - weather_snow * 0.75);
	float dry_k = smoothstep(0.42, 0.66, lc.g + (lc.b - 0.5) * 0.10 - (moist - 0.5) * 0.35 + erosion * 0.10);
	float stony = smoothstep(0.56, 0.70, lc.a + erosion * 0.16 + smoothstep(0.97, 0.84, flat_) * 0.18 + (lc.b - 0.5) * 0.16);
	float clump = textureLod(tex_arm, vec3(bu.yx / 23.0, 1.0), 1.0).g;
	grow *= (1.0 - stony * 0.8) * (1.0 - dunes * dry_k) * smoothstep(0.30, 0.62, clump + 0.12 * moist);
	if (town.x > 0.0) {
		vec3 o = at - town_at;
		vec2 q = vec2(dot(o, town_axes[0]), dot(o, town_axes[2]));
		float x = abs(q.x);
		bool strip = x < 22.0 && abs(q.y) < town.y + 8.0;
		bool field = x > 24.0 && x < (town.z > 0.5 ? 30.0 : 54.0) && !(q.x < -29.0 && q.y > -72.0 && q.y < 92.0) && abs(q.y) > 7.0;
		if (strip || (min(length((q - town_one.xy) / town_one.zw), length((q - town_two.xy) / town_two.zw)) < 1.0 && !field && x > 22.0)) grow = 0.0;
	}
	if (hole_count > 0 && in_hole(at, sky, 0.5, 0.5, -2.0)) grow = 0.0; // nothing grows in a tunnel
	float cut = 1.0;
	if (town.x > 0.0) { // mown beside the runway
		vec3 o = at - town_at;
		float x = abs(dot(o, town_axes[0]));
		cut = mix(0.42, 1.0, smoothstep(24.0, 42.0, x)) * smoothstep(54.0, 46.0, x + step(town.x, length(o)) * -99.0);
		if (length(o) > town.x) cut = 1.0;
	}
	float tall = cut * mix(0.26, 0.78, UV2.x * UV2.x) * mix(0.55, 1.15, moist) * mix(0.75, 1.2, clump) * grow;
	tall *= smoothstep(reach, reach * mix(0.35, 0.8, UV.y), dist);
	if (tall < 0.05) { VERTEX = vec3(0.0, 0.0, 1e6); NORMAL = vec3(0.0, 1.0, 0.0); }
	else {
		float turn = UV.y * 6.2832;
		vec3 e1 = normalize(cross(sky, vec3(0.37, 0.11, 0.92))), e2 = cross(sky, e1);
		vec3 face = e1 * cos(turn) + e2 * sin(turn), side = cross(sky, face);
		// wind in long waves, and the blast behind the ship
		float wave = sin(TIME * 1.7 + dot(pp.xz, vec2(0.11, 0.07)) * 1.0) * 0.5 + sin(TIME * 3.9 + UV.y * 20.0 + pp.x * 0.4) * 0.22;
		vec3 lean = face * (UV2.y * 0.95 - 0.1) + (e1 * 0.8 + e2 * 0.5) * (0.18 + wave * 0.20);
		if (jet > 0.01) {
			vec3 o = at - jet_at;
			float back = dot(o, jet_way);
			float off = length(o - jet_way * clamp(back, -4.0, 60.0));
			float gust = jet * exp(-off * off / 170.0) * (0.75 + 0.45 * sin(TIME * 31.0 + UV.y * 50.0));
			lean += (normalize(o - sky * dot(o, sky) + jet_way * 6.0) * 1.9) * gust;
		}
		float bend = up * up;
		vec3 p = at + sky * tall * up / sqrt(1.0 + dot(lean, lean) * bend) + lean * tall * bend / sqrt(1.0 + dot(lean, lean) * bend);
		float wide = patch_at.w * mix(1.0, 2.2, smoothstep(15.0, reach, dist)) * (1.0 - up * 0.85);
		p += side * UV.x * wide - sky * 0.03;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(sky + face * 0.35));
		// the colour of the ground here
		vec3 tex = textureLod(tex_albedo, vec3(pp.xz / 8.0, 3.0), 4.0).rgb;
		float lum = dot(tex, vec3(0.3, 0.6, 0.1));
		float wet_k = clamp(moist + ragged * 0.95 - erosion * 0.12, 0.0, 1.0);
		vec3 dry = vec3(1.85, 1.50, 0.92), mid = vec3(1.22, 1.22, 0.66), lush = vec3(0.74, 0.90, 0.42);
		vec3 tint = wet_k < 0.5 ? mix(dry, mid, wet_k * 2.0) : mix(mid, lush, wet_k * 2.0 - 1.0);
		vec3 c = mix(tex, tint * lum, 0.6) * (0.78 + 0.5 * big);
		c = mix(c, vec3(1.75, 1.36, 0.70) * dot(c, vec3(0.3, 0.6, 0.1)), max(dry_k * 0.72, step(0.90, UV2.y) * 0.4));
		v_col = c * flora * mix(0.42, 0.72, UV2.x);
	}
	v_up = up;
}

void fragment() {
	ALBEDO = v_col * mix(0.40, 1.30, v_up);
	ROUGHNESS = 0.75;
	SPECULAR = 0.08;
	BACKLIGHT = v_col * 0.30 * v_up;
}
