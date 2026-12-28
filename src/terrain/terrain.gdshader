shader_type spatial;
render_mode cull_back, depth_draw_opaque, skip_vertex_transform;

#include "res://addons/tidewater/shaders/include/tidewater_common.gdshaderinc"

uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform sampler2DArray normals : filter_linear, repeat_disable;
uniform float planet_radius = 100000.0;
uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float snow_line = 1500.0;

instance uniform vec4 tile_center; // cube-space centre, w = layer
instance uniform vec4 tile_du; // cube-space half edge u, w = morph start (m)
instance uniform vec4 tile_dv; // cube-space half edge v, w = morph end (m)
instance uniform vec4 tile_wrap; // planet-space centre modulo the texture period, w = height at centre

const float PERIOD = 1024.0;
const int ROCK = 0; const int AERIAL_ROCK = 1; const int SAND = 2; const int GRASS = 3; const int SNOW = 4; const int GROUND = 5;

varying vec3 v_pp; // planet-space position modulo PERIOD
varying vec3 v_up;
varying float v_h;
varying vec2 v_uv;
varying vec3 v_world;

vec2 tex_uv(vec2 uv) { return (uv * 128.0 + 1.5) / 131.0; }

void vertex() {
	// VERTEX.xz: 0..64 grid, VERTEX.y: 1 on the skirt
	vec2 g = VERTEX.xz;
	float layer = tile_center.w;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec2 uv = g / 64.0;
	mat3 rot = mat3(MODEL_MATRIX);
	// geomorph toward the parent grid with distance
	vec3 rough_p = MODEL_MATRIX[3].xyz + rot * ((tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0)) * planet_radius / L0);
	float k = clamp((distance(rough_p, CAMERA_POSITION_WORLD) - tile_du.w) / max(tile_dv.w - tile_du.w, 1.0), 0.0, 1.0);
	uv = (g - fract(g * 0.5) * 2.0 * k) / 64.0;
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
	VERTEX = (VIEW_MATRIX * vec4(v_world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (rot * n));
}

struct Mat { vec3 alb; vec3 nrm; vec3 arm; };

// triplanar sample with whiteout-blended normals, in planet space
Mat tri(int id, float size, vec3 n, vec3 w) {
	vec3 p = v_pp / size;
	vec3 s = sign(n);
	Mat m; m.alb = vec3(0.0); m.arm = vec3(0.0); m.nrm = vec3(0.0);
	float l = float(id);
	if (w.x > 0.01) { vec3 t = texture(tex_normal, vec3(p.zy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.zy, l)).rgb * w.x; m.arm += texture(tex_arm, vec3(p.zy, l)).rgb * w.x; m.nrm += vec3(0.0, t.y, t.x) * w.x; }
	if (w.y > 0.01) { vec3 t = texture(tex_normal, vec3(p.xz, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xz, l)).rgb * w.y; m.arm += texture(tex_arm, vec3(p.xz, l)).rgb * w.y; m.nrm += vec3(t.x, 0.0, t.y) * w.y; }
	if (w.z > 0.01) { vec3 t = texture(tex_normal, vec3(p.xy, l)).xyz * 2.0 - 1.0; m.alb += texture(tex_albedo, vec3(p.xy, l)).rgb * w.z; m.arm += texture(tex_arm, vec3(p.xy, l)).rgb * w.z; m.nrm += vec3(t.x, t.y, 0.0) * w.z; }
	return m;
}

Mat mix_mat(Mat a, Mat b, float t) { a.alb = mix(a.alb, b.alb, t); a.nrm = mix(a.nrm, b.nrm, t); a.arm = mix(a.arm, b.arm, t); return a; }

void fragment() {
	vec4 nm = textureLod(normals, vec3(tex_uv(v_uv), tile_center.w), 0.0);
	vec3 n = normalize(nm.xyz);
	float erosion = nm.a;
	vec3 up = normalize(v_up);
	float flat_ = dot(n, up);
	float dist = length(VERTEX);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;

	// periods divide 1024 m so the wrapped coordinates tile without seams
	float far_k = smoothstep(150.0, 1500.0, dist);
	Mat near_rock = tri(ROCK, 8.0, n, w);
	Mat far_rock = tri(AERIAL_ROCK, 128.0, n, w);
	Mat rock = mix_mat(near_rock, far_rock, 0.35 + 0.65 * far_k);
	float big = texture(tex_arm, vec3(v_pp.xz / 1024.0 + v_pp.y / 1024.0, 1.0)).g;

	Mat m = rock;
	// strata: soft bands by height, bent by the large noise, visible on cliffs
	float band = sin((v_h + big * 60.0) * 0.16) * 0.5 + sin((v_h + big * 60.0) * 0.053 + 1.0) * 0.5;
	m.alb *= mix(vec3(1.0), vec3(1.0 + band * 0.16, 1.0 + band * 0.11, 1.0 + band * 0.06), smoothstep(0.9, 0.65, flat_));

	float ragged = (big - 0.5) * 0.5 + (rock.arm.r - 0.5) * 0.25;
	float grass_k = smoothstep(0.80, 0.90, flat_ + ragged * 0.22) * smoothstep(snow_line * 0.85, snow_line * 0.5, v_h + ragged * 500.0);
	Mat grass = mix_mat(tri(GRASS, 16.0, n, w), tri(GROUND, 128.0, n, w), 0.25 + 0.5 * far_k);
	grass.alb *= mix(vec3(0.72, 0.86, 0.55), vec3(1.05, 0.98, 0.75), clamp(big * 1.6 - 0.3, 0.0, 1.0));
	m = mix_mat(m, grass, grass_k);

	float scree = smoothstep(-0.05, -0.45, erosion) * smoothstep(0.62, 0.8, flat_) * (1.0 - grass_k * 0.6);
	m = mix_mat(m, tri(GROUND, 64.0, n, w), scree * 0.7);

	float sand_k = smoothstep(11.0, 5.0, v_h + ragged * 8.0) * smoothstep(0.72, 0.88, flat_);
	m = mix_mat(m, tri(SAND, 16.0, n, w), sand_k);

	float snow_k = smoothstep(snow_line, snow_line * 1.18, v_h + ragged * 700.0 - erosion * 120.0) * smoothstep(0.66, 0.80, flat_);
	Mat snow = tri(SNOW, 64.0, n, w);
	m = mix_mat(m, snow, snow_k);

	// wet stone and sand at the waterline
	float wet = smoothstep(2.2, 0.3, v_h);
	float rough = mix(m.arm.g, 0.22, wet * 0.75);
	m.alb *= mix(1.0, 0.5, wet);

	float ao = m.arm.r * clamp(1.0 + min(erosion, 0.0) * 0.45, 0.45, 1.0);
	float bump = mix(1.0, 0.45, snow_k);
	vec3 wn = normalize(n + m.nrm * bump);
	ALBEDO = m.alb;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.4;
	AO = ao;
	AO_LIGHT_AFFECT = 0.15;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * wn));
}
