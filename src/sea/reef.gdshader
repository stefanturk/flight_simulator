shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// Things growing on the sea floor, placed like the trees. Tips and pores glow.
uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform float planet_radius = 100000.0;
uniform float reach = 420.0;
uniform float size_min = 5.0;
uniform float size_max = 14.0;
uniform float sway = 0.0;
uniform vec3 flesh : source_color = vec3(0.2, 0.1, 0.2);
uniform vec3 glow_a : source_color = vec3(0.1, 0.9, 0.8);
uniform vec3 glow_b : source_color = vec3(0.7, 0.2, 1.0);
uniform float glow = 2.0;
instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
varying float v_rnd;
varying vec3 v_obj;
varying float v_dist;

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
	vec3 lp = (d / L1 + c0 * inv) * planet_radius + up * (h - 0.5);
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 base = MODEL_MATRIX[3].xyz + rot * lp;
	v_dist = distance(base, CAMERA_POSITION_WORLD);
	float size = mix(size_min, size_max, id.z * id.z) * smoothstep(reach, reach * 0.75, v_dist);
	size = min(size, max((-h - 3.0) / 1.05, 0.5)); // never through the surface
	float a = id.w * 97.0;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec3 v = VERTEX;
	v_obj = v;
	v.xz = turn * v.xz;
	vec3 nn = NORMAL;
	nn.xz = turn * nn.xz;
	float bend = v.y * v.y * sway;
	v.x += sin(TIME * 0.7 + a + v.y * 3.0) * bend * 0.16 + bend * 0.12;
	v.z += cos(TIME * 0.53 + a * 1.7 + v.y * 2.3) * bend * 0.13;
	vec3 wu = rot * up;
	vec3 wx = normalize(cross(wu, vec3(0.31, 0.12, 0.94)));
	vec3 wz = cross(wx, wu);
	v_rnd = fract(id.w * 41.7 + id.z * 13.1);
	vec3 w = base + (wx * v.x + wu * v.y + wz * v.z) * size;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (wx * nn.x + wu * nn.y + wz * nn.z));
}

float h3(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }

void fragment() {
	vec3 g = mix(glow_a, glow_b, smoothstep(0.3, 0.7, v_rnd));
	// pores: small bright dots scattered over the skin
	vec3 q = v_obj * 26.0;
	vec3 c = floor(q);
	float dotk = smoothstep(0.42, 0.12, length(fract(q) - 0.5)) * step(0.72, h3(c)) * smoothstep(90.0, 30.0, v_dist);
	float tip = COLOR.r * COLOR.r;
	float pulse = 0.65 + 0.35 * sin(TIME * (0.6 + v_rnd) + v_rnd * 40.0 - v_obj.y * 4.0);
	ALBEDO = mix(flesh * (0.5 + 0.8 * h3(floor(v_obj * 60.0))), g * 0.5, tip * 0.6);
	EMISSION = g * glow * (tip * pulse * 3.0 + dotk * 2.6 + 0.03);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	AO = mix(0.4, 1.0, COLOR.g);
}
