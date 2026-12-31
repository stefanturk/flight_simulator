shader_type spatial;
render_mode cull_back, depth_draw_opaque, skip_vertex_transform;

#include "res://addons/tidewater/shaders/include/tidewater_common.gdshaderinc"

uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform sampler2DArray normals : filter_linear, repeat_disable;
uniform sampler2DArray land_cover : filter_linear, repeat_disable; // thickets, dry patches, shrubs, stony places
uniform float planet_radius = 100000.0;
uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float snow_line = 1500.0;
uniform vec3 flora = vec3(1.0); // each world has its own plants and stone
uniform vec3 rock_tint = vec3(1.0);
uniform float dunes = 0.0; // 1 on desert worlds: wind has shaped the open ground
uniform vec3 peak_at; // the volcano, in the world around you
uniform mat3 peak_axes;
uniform float peak_high = 0.0;
global uniform float weather_snow;
global uniform float weather_wet;

instance uniform vec4 tile_center; // cube-space centre, w = layer
instance uniform vec4 tile_du; // cube-space half edge u, w = morph start (m)
instance uniform vec4 tile_dv; // cube-space half edge v, w = morph end (m)
instance uniform vec4 tile_wrap; // planet-space centre modulo the texture period, w = height at centre

const float PERIOD = 1024.0;
const float GRID = 32.0; // quads per tile edge, as in planet_terrain.gd
const int ROCK = 0; const int AERIAL_ROCK = 1; const int SAND = 2; const int GRASS = 3; const int SNOW = 4; const int GROUND = 5; const int FLOOR = 6;

varying vec3 v_pp; // planet-space position modulo PERIOD
varying vec3 v_up;
varying float v_h;
varying vec2 v_uv;
varying vec3 v_world;
varying vec3 v_up_world;

vec2 tex_uv(vec2 uv) { return (uv * 128.0 + 1.5) / 131.0; }

void vertex() {
	// VERTEX.xz: 0..32 grid, VERTEX.y: 1 on the skirt
	vec2 g = VERTEX.xz;
	float layer = tile_center.w;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec2 uv = g / GRID;
	mat3 rot = mat3(MODEL_MATRIX);
	// geomorph toward the parent grid with distance
	vec3 rough_p = MODEL_MATRIX[3].xyz + rot * ((tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0)) * planet_radius / L0);
	float k = clamp((distance(rough_p, CAMERA_POSITION_WORLD) - tile_du.w) / max(tile_dv.w - tile_du.w, 1.0), 0.0, 1.0);
	uv = (g - fract(g * 0.5) * 2.0 * k) / GRID;
	float h = textureLod(heights, vec3(tex_uv(uv), layer), 0.0).r;
	// exact small difference between two points on the sphere (no 100 km numbers involved)
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 n = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	float edge = length(tile_du.xyz) * planet_radius;
	vec3 lp = (d / L1 + c0 * inv) * planet_radius + n * (h - VERTEX.y * edge * 0.06);
	v_pp = tile_wrap.xyz + lp;
	v_up = n;
	v_h = h;
	v_uv = uv;
	v_world = MODEL_MATRIX[3].xyz + rot * lp;
	v_up_world = rot * n;
	VERTEX = (VIEW_MATRIX * vec4(v_world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (rot * n));
}

struct Mat { vec3 alb; vec3 nrm; vec3 arm; };

vec3 oct_decode(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	float t = max(-n.z, 0.0);
	n.x += n.x >= 0.0 ? -t : t;
	n.y += n.y >= 0.0 ? -t : t;
	return normalize(n);
}

// triplanar sample with whiteout-blended normals, in planet space. Far away the pattern is
// flattened toward its average, so it never shows as a grid.
Mat tri(int id, float size, vec3 w, float calm) {
	vec3 p = v_pp / size;
	Mat m; m.alb = vec3(0.0); m.arm = vec3(0.0); m.nrm = vec3(0.0);
	float l = float(id);
	if (w.x > 0.02) { vec3 t = texture(tex_normal, vec3(p.zy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.zy, l)).rgb * w.x; m.arm += texture(tex_arm, vec3(p.zy, l)).rgb * w.x; m.nrm += vec3(0.0, t.y, t.x) * w.x; }
	if (w.y > 0.02) { vec3 t = texture(tex_normal, vec3(p.xz, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xz, l)).rgb * w.y; m.arm += texture(tex_arm, vec3(p.xz, l)).rgb * w.y; m.nrm += vec3(t.x, 0.0, t.y) * w.y; }
	if (w.z > 0.02) { vec3 t = texture(tex_normal, vec3(p.xy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xy, l)).rgb * w.z; m.arm += texture(tex_arm, vec3(p.xy, l)).rgb * w.z; m.nrm += vec3(t.x, t.y, 0.0) * w.z; }
	if (calm > 0.0) {
		m.alb = mix(m.alb, textureLod(tex_albedo, vec3(0.5, 0.5, l), 11.0).rgb, calm);
		m.nrm *= 1.0 - calm;
	}
	return m;
}

Mat tri_off(int id, float size, vec3 w, vec3 off) {
	vec3 p = v_pp / size + off;
	Mat m; m.alb = vec3(0.0); m.arm = vec3(0.0); m.nrm = vec3(0.0);
	float l = float(id);
	if (w.x > 0.08) { vec3 t = texture(tex_normal, vec3(p.zy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.zy, l)).rgb * w.x; m.arm += texture(tex_arm, vec3(p.zy, l)).rgb * w.x; m.nrm += vec3(0.0, t.y, t.x) * w.x; }
	if (w.y > 0.08) { vec3 t = texture(tex_normal, vec3(p.xz, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xz, l)).rgb * w.y; m.arm += texture(tex_arm, vec3(p.xz, l)).rgb * w.y; m.nrm += vec3(t.x, 0.0, t.y) * w.y; }
	if (w.z > 0.08) { vec3 t = texture(tex_normal, vec3(p.xy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xy, l)).rgb * w.z; m.arm += texture(tex_arm, vec3(p.xy, l)).rgb * w.z; m.nrm += vec3(t.x, t.y, 0.0) * w.z; }
	float s = 1.0 / max((w.x > 0.08 ? w.x : 0.0) + (w.y > 0.08 ? w.y : 0.0) + (w.z > 0.08 ? w.z : 0.0), 0.01);
	m.alb *= s; m.arm *= s;
	return m;
}

float cell_hash(vec3 i) { i = mod(i, 64.0); return fract(sin(dot(i, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float patches(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(cell_hash(i), cell_hash(i + vec3(1,0,0)), f.x), mix(cell_hash(i + vec3(0,1,0)), cell_hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(cell_hash(i + vec3(0,0,1)), cell_hash(i + vec3(1,0,1)), f.x), mix(cell_hash(i + vec3(0,1,1)), cell_hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

// Close-up material that never repeats: patches of ground use differently shifted copies, and
// each copy only changes while it is invisible, so no seams show.
Mat tri_near(int id, float size, vec3 w) {
	float k = patches(v_pp / 16.0) * 6.0;
	float even = floor((k + 1.0) * 0.5) * 2.0, odd = floor(k * 0.5) * 2.0 + 1.0;
	float t = smoothstep(0.25, 0.75, abs(mod(k, 2.0) - 0.0) < 1.0 ? fract(k) : 1.0 - fract(k)); // 0 on even, 1 on odd
	if (t < 0.01) return tri_off(id, size, w, sin(vec3(3.1, 7.7, 5.3) * even));
	if (t > 0.99) return tri_off(id, size, w, sin(vec3(3.1, 7.7, 5.3) * odd));
	Mat a = tri_off(id, size, w, sin(vec3(3.1, 7.7, 5.3) * even)), b = tri_off(id, size, w, sin(vec3(3.1, 7.7, 5.3) * odd));
	a.alb = mix(a.alb, b.alb, t); a.nrm = mix(a.nrm, b.nrm, t); a.arm = mix(a.arm, b.arm, t);
	return a;
}

Mat mix_mat(Mat a, Mat b, float t) { a.alb = mix(a.alb, b.alb, t); a.nrm = mix(a.nrm, b.nrm, t); a.arm = mix(a.arm, b.arm, t); return a; }

#ifdef HOLES
uniform int hole_count = 0;
uniform vec3 hole_a[8];
uniform vec3 hole_b[8];
// inside a tunnel? The same arch as Skyway.roof()
bool in_hole(vec3 p, vec3 up) {
	for (int i = 0; i < hole_count; i++) {
		vec3 ab = hole_b[i] - hole_a[i];
		float t = dot(p - hole_a[i], ab) / max(dot(ab, ab), 1.0);
		if (t < 0.0 || t > 1.01) continue;
		vec3 d = p - hole_a[i] - ab * t;
		vec3 side = normalize(cross(ab, up));
		float x = abs(dot(d, side)) - 1.0;
		float y = dot(d, up);
		if (x < 13.0 && y > -0.3 && y < 7.0 + 9.0 * sqrt(max(1.0 - x * x / 169.0, 0.0))) return true;
	}
	return false;
}
#endif

void fragment() {
#ifdef HOLES
	if (in_hole(v_world, normalize(v_up_world))) discard;
#endif
	vec4 nm = textureLod(normals, vec3(tex_uv(v_uv), tile_center.w), 0.0);
	vec3 n = oct_decode(nm.xy);
	float moist = nm.z;
	float erosion = nm.a;
	vec3 up = normalize(v_up);
	float flat_ = dot(n, up);
	float dist = length(VERTEX);
	vec3 w = pow(abs(n), vec3(8.0));
	w /= w.x + w.y + w.z;
	w = max(w - 0.02, 0.0);
	w /= w.x + w.y + w.z;

	float far_k = smoothstep(25.0, 170.0, dist);
	float calm = smoothstep(250.0, 2200.0, dist) * 0.95; // or the repeats of the texture show as stripes on far slopes
	// large irregular variation (two unrelated scales, periods divide 1024 m)
	vec2 bu = v_pp.xz + v_pp.y * vec2(0.7, 0.4);
	float big = texture(tex_arm, vec3(bu / 1024.0, 1.0)).g * 0.6 + texture(tex_arm, vec3(bu.yx / 256.0, 5.0)).g * 0.4;
	float ragged = (big - 0.5) * mix(0.7, 0.25, calm);

	float grass_k = smoothstep(0.76, 0.88, flat_ + ragged * 0.3 + (moist - 0.5) * 0.12) * smoothstep(snow_line * 0.95, snow_line * 0.55, v_h + ragged * 500.0);
	float sand_k = smoothstep(11.0, 5.0, v_h + ragged * 10.0) * smoothstep(0.72, 0.88, flat_);
	float snow_k = smoothstep(snow_line, snow_line * 1.15, v_h + ragged * 600.0 - erosion * 140.0) * smoothstep(0.64, 0.78, flat_);
	float fresh = weather_snow > 0.0 ? smoothstep(1.02 - weather_snow * 0.62, 1.12 - weather_snow * 0.52, flat_ * 0.9 + (big - 0.5) * mix(0.35, 0.05, weather_snow)) * smoothstep(0.5, 3.0, v_h) * 0.97 : 0.0;
	snow_k = max(snow_k, fresh);
	float cover = max(max(grass_k, sand_k), snow_k);

	Mat m; m.alb = vec3(0.0); m.nrm = vec3(0.0); m.arm = vec3(1.0, 0.9, 0.0);
	if (cover < 0.99) {
		if (far_k < 0.99) m = tri_near(ROCK, 8.0, w);
		if (far_k > 0.01) { Mat f = tri(AERIAL_ROCK, 128.0, w, calm); m = far_k < 0.99 ? mix_mat(m, f, far_k) : f; }
		float band = sin((v_h + big * 60.0) * 0.16) * 0.5 + sin((v_h + big * 60.0) * 0.053 + 1.0) * 0.5;
		m.alb *= mix(vec3(1.0), vec3(1.0 + band * 0.2, 1.0 + band * 0.13, 1.0 + band * 0.07), smoothstep(0.92, 0.65, flat_));
		// dry regions weather red-brown, wet ones grey
		m.alb *= mix(vec3(1.16, 0.94, 0.78), vec3(0.88, 0.94, 0.98), smoothstep(0.3, 0.7, moist));
		m.alb *= rock_tint * (1.0 + clamp(erosion, -0.7, 0.7) * 0.3);
	}
	if (grass_k > 0.01) {
		Mat g = far_k < 0.99 ? tri_off(GRASS, 8.0, w, vec3(0.0)) : tri(GROUND, 128.0, w, calm);
		if (far_k > 0.01 && far_k < 0.99) g = mix_mat(g, tri(GROUND, 128.0, w, calm), far_k);
		float wood = smoothstep(0.44, 0.66, moist) * smoothstep(0.80, 0.90, flat_) * smoothstep(14.0, 30.0, v_h) * smoothstep(snow_line * 0.85, snow_line * 0.6, v_h);
		// under the trees: earth, dead leaves and moss in ragged patches
		float bare = far_k < 0.99 ? smoothstep(0.40, 0.62, big * 0.9 + texture(tex_arm, vec3(bu.yx / 64.0, 1.0)).g * 0.45 + wood * 0.35 - 0.42) * (1.0 - far_k) : 0.0;
		if (bare > 0.01) g = mix_mat(g, tri(FLOOR, 8.0, w, 0.0), bare);
		float lum = dot(g.alb, vec3(0.3, 0.6, 0.1));
		float wet_k = clamp(moist + ragged * 0.95 - erosion * 0.12, 0.0, 1.0);
		vec3 dry = vec3(1.85, 1.50, 0.92), mid = vec3(1.22, 1.22, 0.66), lush = vec3(0.74, 0.90, 0.42);
		vec3 tint = wet_k < 0.5 ? mix(dry, mid, wet_k * 2.0) : mix(mid, lush, wet_k * 2.0 - 1.0);
		g.alb = mix(g.alb, tint * lum, mix(0.45, 0.8, far_k) * (1.0 - bare * 0.7));
		g.alb *= 0.78 + 0.5 * big;
		// what makes a hillside read as land from afar: dry meadows, stony ridges, green gullies, heath and thickets
		vec4 lc = textureLod(land_cover, vec3(tex_uv(v_uv), tile_center.w), 0.0);
		float open_k = smoothstep(40.0, 300.0, dist);
		float lum2 = dot(g.alb, vec3(0.3, 0.6, 0.1));
		float dry_k = smoothstep(0.42, 0.66, lc.g + (lc.b - 0.5) * 0.10 - (moist - 0.5) * 0.35 + erosion * 0.10);
		g.alb = mix(g.alb, vec3(1.75, 1.36, 0.70) * lum2, dry_k * 0.72);
		float stony = smoothstep(0.56, 0.70, lc.a + erosion * 0.16 + smoothstep(0.97, 0.84, flat_) * 0.18 + (lc.b - 0.5) * 0.16);
		g.alb = mix(g.alb, vec3(0.245, 0.200, 0.140) * (0.6 + 0.8 * lc.b), stony * 0.62 * open_k);
		g.alb *= mix(1.0, 0.55, smoothstep(0.0, -0.65, erosion) * open_k);
		float thick = smoothstep(0.545, 0.60, lc.r + (lc.b - 0.5) * 0.17 - erosion * 0.09 + (moist - 0.5) * 0.12) * (1.0 - stony);
		float shrub = smoothstep(0.66, 0.74, lc.b + (lc.r - 0.5) * 0.35) * (1.0 - thick);
		g.alb = mix(g.alb, vec3(0.040, 0.055, 0.021) * (0.55 + 0.9 * lc.b), (thick * 0.80 + shrub * 0.55) * open_k);
		// forest floor, and the forest itself where trees are too far away to draw
		g.alb = mix(g.alb, vec3(0.034, 0.052, 0.020) * (0.6 + big), wood * mix(0.35, 0.85, smoothstep(1200.0, 3600.0, dist)));
		if (dunes > 0.0) {
			float bare_k = dunes * dry_k * (1.0 - thick) * (1.0 - stony) * smoothstep(0.90, 0.97, flat_);
			if (bare_k > 0.01) {
				vec2 dq = bu + vec2(big, lc.b) * 34.0;
				float long_ = dq.x * 0.8 + dq.y * 0.6;
				float a1 = long_ * TAU / 64.0 + lc.g * 9.0, a2 = (long_ * 0.94 + dq.y * 0.35) * TAU / 2.6 + lc.b * 14.0;
				float ripple = smoothstep(130.0, 30.0, dist), ridge = smoothstep(5000.0, 1500.0, dist);
				g.nrm += vec3(0.8, 0.0, 0.6) * (cos(a1) * 0.20 * ridge + cos(a2) * 0.26 * ripple) * bare_k;
				g.alb *= 1.0 + (sin(a1 + 0.8) * 0.13 * ridge + sin(a2) * 0.10 * ripple) * bare_k;
			}
			g.alb = mix(g.alb, vec3(dot(g.alb, vec3(0.35, 0.55, 0.10))) * vec3(1.16, 0.98, 0.80), 0.35 * dunes);
		}
		g.alb *= flora;
		m = grass_k > 0.99 ? g : mix_mat(m, g, grass_k);
	}
	if (sand_k > 0.01) m = mix_mat(m, tri(SAND, 16.0, w, max(calm, far_k * 0.8)), sand_k);
	if (snow_k > 0.01) {
		Mat sn = tri(SNOW, 64.0, w, calm);
		sn.alb = min(sn.alb, vec3(0.80)) * vec3(0.74, 0.77, 0.82) * (0.80 + 0.32 * big) * (1.0 + clamp(erosion, -0.6, 0.4) * 0.22); // packed and blown, so the sun does not burn it out
		m = mix_mat(m, sn, snow_k);
	}
	m.alb = mix(m.alb, vec3(0.80, 0.82, 0.84), fresh * 0.88); // new snow is smooth and even
	m.nrm *= 1.0 - fresh * 0.7;

	float wet = max(smoothstep(2.2, 0.3, v_h), step(0.0, v_h) * weather_wet * mix(0.45, 0.9, smoothstep(0.55, 0.40, big)) * (1.0 - snow_k));
	m.alb *= mix(1.0, 0.5, wet);
	vec3 wn = normalize(n + m.nrm * mix(1.0, 0.45, snow_k));
	if (v_h < -8.0) {
		// living crust on the sea floor: thin glowing veins in patches, brighter deeper down
		float near_k = smoothstep(260.0, 60.0, dist);
		if (near_k > 0.0) {
			float zone = smoothstep(0.42, 0.70, patches(v_pp / 32.0));
			float a = patches(v_pp / 8.0) + patches(v_pp / 4.0) * 0.5 + patches(v_pp / 2.0) * 0.22;
			float vein = smoothstep(0.075, 0.0, abs(a - 0.86));
			float beat = 0.6 + 0.4 * sin(TIME * 0.8 + a * 9.0 + patches(v_pp / 16.0) * 12.0);
			vec3 gc = mix(vec3(0.05, 0.75, 0.65), vec3(0.45, 0.2, 1.0), smoothstep(0.35, 0.65, patches(v_pp / 64.0)));
			EMISSION = gc * vein * zone * beat * near_k * smoothstep(-8.0, -30.0, v_h) * 3.0;
		}
	}
	if (peak_high > 0.0) {
		vec3 o = v_world - peak_at;
		vec2 q = vec2(dot(o, peak_axes[0]), dot(o, peak_axes[2]));
		float d = length(q), H = peak_high;
		if (d < H * 2.9 && dot(o, peak_axes[1]) > -500.0) {
			float t = d / (H * 3.0);
			float ash = smoothstep(0.86, 0.42, t + (big - 0.5) * 0.7 - erosion * 0.08);
			vec3 cinder = mix(vec3(0.020, 0.019, 0.020), vec3(0.058, 0.038, 0.032), smoothstep(0.45, 0.75, big + erosion * 0.3)) * (0.6 + 0.6 * m.arm.r);
			m.alb = mix(m.alb, cinder, ash * (1.0 - snow_k * 0.6));
			float ang = atan(q.y, q.x);
			float hot = 0.0, crust = 0.0;
			if (d < H * 0.17) { // the lake: dark plates drifting on fire
				hot = smoothstep(H * 0.150, H * 0.128, d + (big - 0.5) * 40.0);
				vec2 u = q / 95.0 + vec2(sin(TIME * 0.05 + q.y * 0.011), cos(TIME * 0.043 + q.x * 0.013)) * 0.35;
				crust = patches(vec3(u * 4.0, TIME * 0.05)) * 0.6 + patches(vec3(u.yx * 11.0, TIME * 0.09)) * 0.28 + patches(vec3(u * 31.0, 3.0)) * 0.12;
			} else if (t < 0.62) { // streams that wind down the slopes
				for (int i = 0; i < 4; i++) {
					float a = float(i) * 1.7 + 0.4 + sin(d / 330.0 + float(i) * 2.0) * 0.17 + sin(d / 118.0 + float(i)) * 0.05;
					float gap = abs(mod(ang - a + PI, TAU) - PI) * d;
					float w = mix(58.0, 24.0, t / 0.62) * (0.75 + 0.5 * big);
					float k = smoothstep(w, w * 0.45, gap) * smoothstep(0.46 + 0.05 * float(i), 0.38 + 0.05 * float(i), t);
					if (k > hot) {
						hot = k;
						crust = patches(vec3(gap / 13.0, (d - TIME * 9.0) / 34.0, float(i) * 5.0)) * 0.6 + patches(vec3(gap / 4.0, (d - TIME * 6.0) / 9.0, 9.0)) * 0.4 + gap / w * 0.22;
					}
				}
			}
			if (hot > 0.0) {
				float fire = smoothstep(0.66, 0.30, crust) * hot;
				m.alb = mix(m.alb, vec3(0.012), hot);
				EMISSION += mix(vec3(1.1, 0.06, 0.004), vec3(13.0, 3.6, 0.42), fire * fire) * hot * (0.12 + fire);
			}
		}
	}
	ALBEDO = m.alb;
	ROUGHNESS = clamp(mix(m.arm.g, 0.22, wet * 0.75), 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	AO = m.arm.r * clamp(1.0 + min(erosion, 0.0) * 0.45, 0.45, 1.0);
	AO_LIGHT_AFFECT = 0.15;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * wn));
}
