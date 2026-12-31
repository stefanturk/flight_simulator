shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap;
// Scanned plants. Each is one card that shows photographs of the real thing from the nearest of 48
// sides (tools/photograph_plant.py), moved by their depth so it stays solid as you fly past.
global uniform float weather_snow;
uniform sampler2DArray heights : filter_linear, repeat_disable;
uniform sampler2DArray plant_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray plant_shape : filter_linear_mipmap, repeat_disable;
uniform vec4 dims[16]; // width and height of a photograph, for a plant 1 m tall
uniform float planet_radius = 100000.0;
uniform float reach = 3800.0;
uniform vec3 flora = vec3(1.0);
global uniform vec3 tw_sun_direction;
uniform int kind = 0; // 0 firs, 1 leafy trees, 2 undergrowth, 3 desert trees
instance uniform vec4 tile_center;
instance uniform vec4 tile_du;
instance uniform vec4 tile_dv;
varying vec3 v_o; // point on the card, in the plant's own axes, 1 = its height, 0 = its middle
varying flat vec3 v_cam; // camera in the same axes, or the light's direction
varying flat vec4 v_id; // layer, level of blur, size (m), random
varying flat vec2 v_view; // which photographs: around, up
varying flat vec3 v_x;
varying flat vec3 v_y;
varying flat vec3 v_z;
varying flat vec3 v_mid; // middle of the plant, world

float rnd(float a, float b) { return fract(sin(a * 127.1 + b * 311.7) * 43758.5453); }

#include "res://src/terrain/holes.gdshaderinc"

void vertex() {
	bool sun = PROJECTION_MATRIX[3][3] > 0.5; // drawing the shadow
#ifdef CROWN // a cluster of leaves on a giant tree, placed by hand: layer, blur, -, random
	vec4 id = INSTANCE_CUSTOM;
	float layer = id.x, far_ = 1e9;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 wu = MODEL_MATRIX[1].xyz / size;
	vec3 base = MODEL_MATRIX[3].xyz;
#else
	vec4 id = INSTANCE_CUSTOM; // u, v, size, random
	vec2 uv = id.xy;
	float size, layer;
	float far_ = reach;
	if (kind == 2) { // several small plants around each tree or stone
		float k = VERTEX.z;
		float a = rnd(id.w, k) * 6.2832, r = mix(2.5, 15.0, sqrt(rnd(id.w + 3.1, k)));
		uv = clamp(uv + vec2(cos(a), sin(a)) * r / (2.0 * length(tile_du.xyz) * planet_radius), 0.0, 1.0);
		float s = rnd(id.w + 7.7, k);
		id.w = fract(id.w * 17.3 + k * 0.377);
		if (k < 1.5) { layer = 10.0 + floor(s * 3.999); size = mix(1.1, 3.4, fract(s * 91.3)); far_ = min(reach, 600.0); }
		else { layer = s < 0.4 ? 14.0 : 15.0; size = mix(0.5, 1.1, fract(s * 91.3)); far_ = 200.0; }
	} else {
		size = mix(8.0, 21.0, id.z * id.z);
#ifdef THIN
		size *= 1.22; // half as many, a little larger
#endif
		float s = rnd(id.w, 1.0);
		if (kind == 0) layer = id.z < 0.5 ? 3.0 + floor(s * 1.999) : floor(min(s * 2.6, 2.0));
		else if (kind == 3) layer = 9.0;
		else layer = id.z > 0.62 ? (s < 0.65 ? 8.0 : 7.0) : 5.0 + floor(s * 2.999);
	}
	float h = textureLod(heights, vec3((uv * 128.0 + 1.5) / 131.0, tile_center.w), 0.0).r;
	vec3 c0 = tile_center.xyz;
	float L0 = length(c0);
	vec3 d = tile_du.xyz * (uv.x * 2.0 - 1.0) + tile_dv.xyz * (uv.y * 2.0 - 1.0);
	float L1 = length(c0 + d);
	vec3 up = (c0 + d) / L1;
	float inv = -(2.0 * dot(c0, d) + dot(d, d)) / (L0 * L1 * (L0 + L1));
	mat3 rot = mat3(MODEL_MATRIX);
	vec3 base = MODEL_MATRIX[3].xyz + rot * ((d / L1 + c0 * inv) * planet_radius + up * (h - min(size * 0.03, 0.4)));
	if (hole_count > 0 && in_hole(base, rot * up, 4.0, 90.0, -5.0)) base -= rot * up * 1e6; // not in a tunnel
	float dist = distance(base, CAMERA_POSITION_WORLD);
	if (!sun) size *= smoothstep(far_, far_ * 0.82, dist);
	vec3 wu = rot * up;
#endif
	vec3 e = normalize(cross(wu, vec3(0.31, 0.12, 0.94)));
	float a = id.w * 97.0;
	v_x = e * cos(a) + cross(e, wu) * sin(a);
	v_y = wu;
	v_z = cross(v_x, wu);
	v_mid = base + wu * size * 0.5;
	mat3 own = mat3(v_x, v_y, v_z);
	vec3 to = sun ? INV_VIEW_MATRIX[2].xyz * 1000.0 : INV_VIEW_MATRIX[3].xyz - v_mid;
	v_cam = (to * own) / max(size, 0.01);
	vec3 dir = normalize(v_cam);
	float el = degrees(asin(clamp(dir.y, -1.0, 1.0))), az = atan(dir.x, dir.z);
	v_view = vec2(fract(az / 6.2831853 + 1.0) * 12.0, el < 50.0 ? max(el, 0.0) / 25.0 : min(2.0 + (el - 50.0) / 28.0, 3.0));
	vec2 wv = dims[int(layer)].xy;
	float ce = max(abs(cos(radians(el))), 0.0), se = abs(sin(radians(el)));
	vec3 r = vec3(cos(az), 0.0, -sin(az)), u = cross(dir, r);
	v_o = r * VERTEX.x * wv.x * 1.04 + u * VERTEX.y * min(ce + wv.x * se + 0.05, wv.y);
	float texel = wv.y * size / 256.0;
	float pixel = 2.0 / PROJECTION_MATRIX[1][1] / VIEWPORT_SIZE.y * (sun ? 1.0 : distance(v_mid, INV_VIEW_MATRIX[3].xyz));
	v_id = vec4(layer, clamp(log2(max(pixel / max(texel, 1e-4), 1e-3)) - (sun ? 0.0 : 1.3), 0.0, sun ? 2.0 : 5.0), size, fract(id.w * 41.7 + id.z * 13.1));
	VERTEX = (VIEW_MATRIX * vec4(v_mid + own * v_o * size, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * wu);
}

void fragment() {
	bool sun = PROJECTION_MATRIX[3][3] > 0.5;
	// neighbouring photographs are mixed pixel by pixel; the temporal upscaler turns that into a blend
	vec2 px = FRAGCOORD.xy;
	float n = sun ? 0.5 : fract(fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715)))) + mod(floor(TIME * 60.0), 64.0) * 0.61803);
	vec2 part = smoothstep(0.36, 0.64, fract(v_view)); // mostly one photograph, a quick change between two
	float ia = mod(floor(v_view.x) + step(1.0 - n, part.x), 12.0), ie = min(floor(v_view.y) + step(1.0 - fract(n * 7.13 + 0.31), part.y), 3.0);
	float turn = ia * 0.52359878, tip = radians(ie < 2.5 ? ie * 25.0 : 78.0);
	vec3 br = vec3(cos(turn), 0.0, -sin(turn)), bb = vec3(cos(tip) * sin(turn), sin(tip), cos(tip) * cos(turn)), bu = cross(bb, br);
	vec2 wv = dims[int(v_id.x)].xy;
	vec3 ray = normalize(v_cam - v_o);
	float along = max(dot(bb, ray), 0.25), start = dot(bb, v_o);
	vec3 p = v_o - ray * start / along;
	vec2 q = vec2(dot(br, p) / wv.x, dot(bu, p) / wv.y);
	vec2 cell = vec2(ia, ie), grid = vec2(12.0, 4.0);
	float edge = 0.5 - exp2(v_id.y) / 256.0;
	float depth = 0.0;
#define AT(c) vec3((cell + 0.5 + vec2(c.x, -c.y)) / grid, v_id.x)
#ifndef FAR
	if (!sun && v_id.y < 1.0) {
		for (int i = 0; i < 2; i++) {
			depth = (textureLod(plant_shape, AT(clamp(q, -edge, edge)), 3.0).b * 2.0 - 1.0) * wv.y * 0.5;
			p = v_o + ray * (depth - start) / along;
			q = vec2(dot(br, p) / wv.x, dot(bu, p) / wv.y);
		}
	}
#endif
	if (max(abs(q.x), abs(q.y)) > edge) discard;
	vec4 c = textureLod(plant_color, AT(q), v_id.y);
	float bit = 0.5;
#ifndef FAR
	if (!sun && v_id.y < 2.0) { // close by, edges and gaps the size of leaves
		vec2 g = floor(q * wv * v_id.z * 9.0), g2 = floor(q.yx * wv.yx * v_id.z * 21.0);
		bit = mix(fract(sin(dot(g, vec2(12.99, 78.23))) * 43758.5) * 0.5 + fract(sin(dot(g2, vec2(39.35, 11.13))) * 24634.6) * 0.5, 0.5, max(v_id.y - 1.0, 0.0));
	}
#endif
	if (c.a < 0.45 + (bit - 0.5) * 0.7) discard;
	if (!sun) {
		vec4 s = textureLod(plant_shape, AT(q), v_id.y);
		vec2 o = s.xy * 2.0 - 1.0;
		vec3 m = vec3(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
		float t = max(-m.y, 0.0);
		m.x += m.x >= 0.0 ? -t : t;
		m.z += m.z >= 0.0 ? -t : t;
		float leaf = smoothstep(0.95, 1.15, c.g / max(c.r, 0.001));
		// a crown takes light as one round body, its leaves only roughen that
		m = normalize(mix(normalize(m), normalize(p + vec3(0.0, 0.12, 0.0) + ray * 0.15), 0.3 * leaf));
		mat3 own = mat3(v_x, v_y, v_z);
		NORMAL = normalize(mat3(VIEW_MATRIX) * (own * m));
#ifndef FAR
		LIGHT_VERTEX = (VIEW_MATRIX * vec4(v_mid + own * p * v_id.z + tw_sun_direction * v_id.z * wv.x * 0.36, 1.0)).xyz; // a crown shades its back, not its middle
#endif
		float ao = s.a;
		vec3 tone = mix(vec3(0.88, 0.95, 0.92), vec3(1.12, 1.02, 0.85), v_id.w * v_id.w) * mix(0.8, 1.2, fract(v_id.w * 7.3));
		c.rgb = mix(vec3(dot(c.rgb, vec3(0.3, 0.6, 0.1))), c.rgb, 0.82);
		vec3 col = c.rgb * mix(vec3(1.0), tone * flora, leaf);
		ALBEDO = col * mix(0.22, 1.45, ao) * mix(1.0, 0.7 + 0.6 * bit, leaf);
#ifdef FAR
		ALBEDO += col * 0.18 * leaf * ao;
#else
		BACKLIGHT = col * vec3(0.42, 0.45, 0.22) * leaf * ao;
#endif
#if defined(CROWN) && !defined(TOWN)
		ALBEDO *= vec3(0.80, 1.12, 0.62);
#endif
		if (weather_snow > 0.0) ALBEDO = mix(ALBEDO, vec3(0.62, 0.66, 0.72) * mix(0.5, 1.0, ao), weather_snow * smoothstep(0.05, 0.55, (own * m).y + (bit - 0.5) * 0.5) * 0.85);
		AO = mix(0.35, 1.0, ao) * mix(0.6, 1.0, clamp(p.y + 0.6, 0.0, 1.0));
		AO_LIGHT_AFFECT = 0.25;
		ROUGHNESS = 0.8;
		SPECULAR = 0.25;
	}
}
