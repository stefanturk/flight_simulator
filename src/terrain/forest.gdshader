shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// The trees of one land tile, as listed by terrain_gen.glsl. Each reads the tile's own height
// data to stand on the ground.
uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform float planet_radius = 100000.0;
uniform float reach = 4500.0;
uniform vec3 flora = vec3(1.0);
instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
varying float v_top;
varying float v_rnd;
varying float v_leaf;
varying vec3 v_obj;

vec2 tex_uv(vec2 uv) { return (uv * 128.0 + 1.5) / 131.0; }

void vertex() {
	vec4 id = INSTANCE_CUSTOM; // u, v, size, random
	vec2 uv = id.xy;
	float layer = tile_center.w;
	float h = textureLod(heights, vec3(tex_uv(uv), layer), 0.0).r;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 up = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	vec3 lp = (d / L1 + c0 * inv) * planet_radius + up * (h - 0.6);
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 base = MODEL_MATRIX[3].xyz + rot * lp;
	float dist = distance(base, CAMERA_POSITION_WORLD);
	float keep = smoothstep(reach, reach * 0.8, dist);
	float size = mix(8.0, 21.0, id.z * id.z) * keep;
	float a = id.w * 97.0;
	v_leaf = COLOR.g;
	v_obj = VERTEX * mix(8.0, 21.0, id.z * id.z) + id.w * 50.0;
	vec3 v = VERTEX;
#ifdef NEAR
	v.xz += vec2(sin(TIME * 1.3 + id.w * 40.0), cos(TIME * 1.1 + id.w * 60.0)) * 0.008 * v.y * v.y;
#endif
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	vec3 nn = NORMAL;
	nn.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * nn.xz;
	// stand along the local up
	vec3 wu = rot * up;
	vec3 wx = normalize(cross(wu, vec3(0.31, 0.12, 0.94)));
	vec3 wz = cross(wx, wu);
	v_top = VERTEX.y;
	v_rnd = fract(id.w * 41.7 + id.z * 13.1);
	vec3 w = base + (wx * v.x + wu * v.y + wz * v.z) * size;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (wx * nn.x + wu * nn.y + wz * nn.z));
}

void fragment() {
	float streak = 1.0;
#ifdef NEAR
	if (v_leaf > 0.5 && COLOR.b < 0.5) {
		// clumps of leaves with sky between them at the rim
		vec3 c = floor(v_obj * 2.6), g = floor(v_obj * 6.5);
		float n = fract(sin(dot(c, vec3(12.99, 78.23, 37.72))) * 43758.5) * 0.45 + fract(sin(dot(g, vec3(39.3, 11.1, 83.2))) * 24634.6) * 0.55;
		float rim = abs(dot(normalize(NORMAL), VIEW));
		if (n > 0.25 + rim * 1.5) discard;
		streak = 0.55 + 0.75 * n;
	} else if (v_top > 0.09 && v_leaf < 0.5) {
		// branches: hanging fingers with needles, gaps between them
		float a = UV.x * 2.5 + sin(v_top * 90.0) * 0.12;
		float finger = abs(fract(a) - 0.5) * 2.0;
		float needles = abs(fract(UV.x * 17.0 + UV.y * 5.0) - 0.5) * 2.0;
		if (UV.y > 0.5 + 0.5 * finger + (needles - 0.5) * 0.22) discard;
		streak = mix(0.45, 1.25, needles) * mix(0.6, 1.1, finger);
	}
#endif
	vec3 dark = vec3(0.018, 0.034, 0.014), light = mix(vec3(0.075, 0.12, 0.035), vec3(0.13, 0.13, 0.04), v_rnd * v_rnd);
	bool bark = v_leaf > 0.5 ? COLOR.b > 0.5 : v_top < 0.09;
	if (v_leaf > 0.5) { // brighter than pines, and now and then one in bloom
		dark = vec3(0.014, 0.030, 0.008);
		light = mix(vec3(0.060, 0.115, 0.022), vec3(0.115, 0.125, 0.026), v_rnd * v_rnd);
		if (v_rnd > 0.975) { dark = vec3(0.06, 0.022, 0.012); light = vec3(0.26, 0.10, 0.035); }
	}
	ALBEDO = bark ? vec3(0.07, 0.05, 0.035) : mix(dark, light, clamp(COLOR.r * 0.75 + v_top * 0.35, 0.0, 1.0)) * flora * streak;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	AO = mix(0.35, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.5;
}
