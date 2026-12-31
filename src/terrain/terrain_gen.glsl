#[versions]

height = "#define PASS_HEIGHT";
normal = "#define PASS_NORMAL";
probe = "#define PASS_PROBE";
trees = "#define PASS_TREES";

#[compute]
#version 450
#VERSION_DEFINES

// Planet height, computed once per tile on the GPU. The same function answers height probes for
// collision, so what you see is exactly what you hit. Units: metres.

layout(push_constant, std430) uniform Push {
	vec4 origin; // cube-space corner of the tile (texel 0 of the inner grid), w = planet radius
	vec4 du; // cube-space step per texel along u, w = layer
	vec4 dv; // cube-space step per texel along v, w = seed
	vec4 shape; // continent wavelength, mountain height, sea bias, texel size (m)
	vec4 strip; // x = first row of this strip, for making a tile over several frames; y = how much deeper than its shape the sea is
	vec4 peak; // the volcano: its direction, w = how high (0: none)
} pc;

#if defined(PASS_TREES)
layout(set = 1, binding = 1, std430) restrict readonly buffer Pads { vec4 pads[96]; vec4 gorge[98]; }; // direction, radius | height; then the canyon: middle, reach | count | points, floor
#else
layout(set = 0, binding = 2, std430) restrict readonly buffer Pads { vec4 pads[96]; vec4 gorge[98]; };
#endif
const int PAD_COUNT = 48;

const int RES = 131; // 129 samples plus a border of 1

float hash_u(uvec3 v) { return float(v.x) * (1.0 / 4294967295.0); }
uvec3 pcg(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return v;
}
vec3 hash3(ivec3 p) { return vec3(pcg(uvec3(p) + uint(pc.dv.w) * 7919u)) * (1.0 / 4294967295.0); }

// gradient noise with analytic derivative: x = value (about -1..1), yzw = gradient
vec4 noised(vec3 x) {
	ivec3 i = ivec3(floor(x));
	vec3 f = fract(x);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	vec3 g[8];
	float v[8];
	for (int k = 0; k < 8; k++) {
		ivec3 o = ivec3(k & 1, (k >> 1) & 1, (k >> 2) & 1);
		g[k] = hash3(i + o) * 2.0 - 1.0;
		v[k] = dot(g[k], f - vec3(o));
	}
	float k0 = v[0], k1 = v[1] - v[0], k2 = v[2] - v[0], k3 = v[4] - v[0];
	float k4 = v[0] - v[1] - v[2] + v[3], k5 = v[0] - v[2] - v[4] + v[6], k6 = v[0] - v[1] - v[4] + v[5];
	float k7 = -v[0] + v[1] + v[2] - v[3] + v[4] - v[5] - v[6] + v[7];
	float n = k0 + u.x * k1 + u.y * k2 + u.z * k3 + u.x * u.y * k4 + u.y * u.z * k5 + u.z * u.x * k6 + u.x * u.y * u.z * k7;
	vec3 d = g[0] + u.x * (g[1] - g[0]) + u.y * (g[2] - g[0]) + u.z * (g[4] - g[0])
		+ u.x * u.y * (g[0] - g[1] - g[2] + g[3]) + u.y * u.z * (g[0] - g[2] - g[4] + g[6]) + u.z * u.x * (g[0] - g[1] - g[4] + g[5])
		+ u.x * u.y * u.z * (-g[0] + g[1] + g[2] - g[3] + g[4] - g[5] - g[6] + g[7])
		+ du * (vec3(k1, k2, k3) + u.yzx * vec3(k4, k5, k6) + u.zxy * vec3(k6, k4, k5) + u.yzx * u.zxy * k7);
	return vec4(n, d) * 1.4;
}

// Gullies: stripes running down the slope, one random phase per cell, blended smoothly.
// Returns the stripe value and its gradient along `side`.
vec2 gullies(vec3 p, vec3 side) {
	ivec3 i = ivec3(floor(p));
	vec3 f = fract(p);
	vec2 sum = vec2(0.0);
	float wt = 0.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec3 o = vec3(x, y, z);
		vec3 r = f - o - hash3(i + ivec3(x, y, z));
		float w = exp(-dot(r, r) * 3.5);
		float ph = dot(r, side) * 6.2831853;
		sum += vec2(cos(ph), -sin(ph)) * w;
		wt += w;
	}
	return sum / max(wt, 1e-4);
}

// How far it is to the middle of the canyon, and how high its floor lies there. See src/world/gorge.gd
float gorge_far(vec3 dir, out float low) {
	low = 0.0;
	float R = pc.origin.w, best = 1e9;
	if (gorge[0].w <= 0.0 || length(dir - gorge[0].xyz) * R > gorge[0].w) return best;
	int n = int(gorge[1].x);
	for (int i = 2; i < n + 1; i++) {
		vec3 a = gorge[i].xyz, ab = gorge[i + 1].xyz - a, o = dir - a;
		float t = clamp(dot(o, ab) / max(dot(ab, ab), 1e-16), 0.0, 1.0);
		float d = length(o - ab * t) * R;
		if (d < best) { best = d; low = mix(gorge[i].w, gorge[i + 1].w, t); }
	}
	return best;
}

// height above sea level (m); mask returns erosion: negative in gullies, positive on ridges
float planet_height(vec3 dir, float texel, out float mask) {
	float R = pc.origin.w;
	vec3 p = dir * R;
	float cl = pc.shape.x;
	float mh = pc.shape.y;
	vec3 q = p / cl;
	vec3 warp = vec3(noised(q * 1.7 + 11.3).x, noised(q * 1.7 + 37.1).x, noised(q * 1.7 + 71.9).x);
	q += warp * 0.22;
	// continents
	float c = 0.0, amp = 1.0, fr = 1.0;
	for (int o = 0; o < 6; o++) { c += noised(q * fr + float(o) * 17.3).x * amp; amp *= 0.5; fr *= 2.03; }
	c = c * 0.62 + pc.shape.z;
	float land = smoothstep(0.0, 0.35, c);
	float base = c > 0.0 ? 60.0 * smoothstep(0.0, 0.05, c) + c * mh * 0.22 : c * mh * 0.9;

	// mountains: ridged, warped, with the slope tracked for the gullies
	float ml = min(9000.0, cl * 0.35);
	vec3 m = p / ml + warp * 0.35;
	float range = smoothstep(-0.30, 0.45, noised(p / (ml * 2.6) + 5.7).x) * land;
	float h = 0.0, prev = 1.0;
	vec3 grad = vec3(0.0);
	amp = 0.55; fr = 1.0;
	for (int o = 0; o < 4; o++) {
		vec4 n = noised(m * fr + float(o) * 9.1);
		float s = n.x < 0.0 ? -1.0 : 1.0;
		float soft = sqrt(n.x * n.x + 0.0025);
		float r = max(1.0 - soft, 0.0);
		h += r * r * amp * prev;
		grad += -2.0 * r * (n.x / soft) * n.yzw * amp * prev * fr;
		prev = clamp(r * 1.25, 0.0, 1.0);
		amp *= 0.46; fr *= 2.07;
	}
	float relief = mh * range;
	float height = base + h * relief;
	vec3 slope = grad * relief / ml; // m per m
	// rolling hill country between the ranges
	float hl = ml * 0.36;
	float hilly = smoothstep(-0.35, 0.35, noised(p / (ml * 1.9) + 23.1).x) * smoothstep(0.02, 0.2, c) * (1.0 - range * 0.75);
	float ha0 = mh * 0.085 * hilly;
	for (int o = 0; o < 3; o++) {
		vec4 n = noised(p / hl + warp * 0.5 + float(o) * 5.3);
		float s = n.x * 0.5 + 0.5;
		height += s * s * ha0;
		slope += s * n.yzw * ha0 / hl;
		hl *= 0.5; ha0 *= 0.46;
	}
	slope -= dir * dot(slope, dir);

	// erosion: each octave follows the slope left by the ones before it
	mask = 0.0;
	float gl = ml * 0.16;
	float strength = 0.17;
	for (int o = 0; o < 6; o++) {
		if (gl < texel * 2.5) break;
		float sl = length(slope);
		vec3 side = sl > 1e-5 ? cross(dir, slope / sl) : vec3(0.0);
		float k = smoothstep(0.04, 0.55, sl) * clamp(height / 60.0, 0.0, 1.0);
		vec2 g = gullies(p / gl, side);
		float a = gl * strength * k;
		height += (g.x - 0.35) * a;
		slope += side * (g.y * 6.2831853 / gl * a) * 0.8;
		mask += g.x * k * (0.5 - 0.05 * float(o));
		gl *= 0.5;
		strength *= 0.93;
	}
	// rolling ground and small bumps, faded out below what a texel can hold
	float w = 1500.0, ha = 58.0 * (0.2 + land);
	for (int o = 0; o < 9; o++) {
		if (w < texel * 2.0) break;
		height += noised(p / w + float(o) * 3.7).x * ha * smoothstep(texel * 2.0, texel * 4.0, w);
		w *= 0.47; ha *= 0.43;
	}
	// beaches: flatten the last metres above and below the waterline
	float t = height / 14.0;
	height = abs(t) < 1.0 ? height * mix(0.28, 1.0, t * t) : height;
	if (height < -35.0) { // the coasts stay as they are, then the sea floor drops away. PlanetTerrain.deep() is the same sum
		float x = -height - 35.0;
		height = -(35.0 + x + pc.strip.y * (x * x / (x + 25.0) + 160.0 * smoothstep(95.0, 175.0, x)));
	}
	if (pc.peak.w > 0.0) { // see src/world/volcano.gd
		vec3 o = dir - pc.peak.xyz;
		float d = length(o) * R, H = pc.peak.w;
		if (d < H * 3.0) {
			float t = d / (H * 3.0);
			vec3 od = o / max(length(o), 1e-7);
			float ribs = noised(od * 4.5 + 3.0).x * 0.6 + noised(od * 12.0 + d / 620.0).x * 0.4;
			float cone = H * pow(1.0 - t, 2.1) * (1.0 + ribs * 0.16 * smoothstep(0.03, 0.2, t) * smoothstep(1.0, 0.6, t));
			cone += noised(p / 46.0).x * 5.0 * smoothstep(0.05, 0.08, t);
			cone = mix(H * 0.70, cone + H * 0.012, smoothstep(H * 0.125, H * 0.20, d)); // the crater, with its flat lake
			height = mix(120.0, height, smoothstep(0.12, 0.7, t)) + cone;
			mask += ribs * 0.9 * smoothstep(1.0, 0.5, t);
		}
	}
	// level ground for bases, with sloping edges
	for (int i = 0; i < PAD_COUNT; i++) {
		float r = pads[i * 2].w;
		if (r <= 0.0) break;
		float far_ = length(dir - pads[i * 2].xyz) * R;
		if (far_ < r * 1.7) height = mix(pads[i * 2 + 1].x, height, smoothstep(r, r * 1.7, far_));
	}
	float low, far = gorge_far(dir, low);
	if (far < 2400.0) {
		// first a high plain, so that it is deep everywhere, then cut down through its layers
		float rim = low + 205.0 + noised(p / 900.0 + 7.0).x * 34.0;
		height = mix(height, max(height, rim), smoothstep(2300.0, 620.0, far));
		float open_ = smoothstep(34.0, 90.0, far);
		float w = far + (noised(p / 210.0 + 3.0).x * 34.0 + noised(p / 74.0 + 9.0).x * 15.0 + noised(p / 23.0 + 1.0).x * 4.0) * open_;
		float wall = smoothstep(38.0, 82.0, w) * 78.0 + smoothstep(98.0, 134.0, w) * 66.0 + smoothstep(152.0, 192.0, w) * 66.0;
		wall += max(w - 26.0, 0.0) * 0.12 + max(w - 200.0, 0.0) * 0.5;
		float cut = low + wall;
		if (cut < height) { height = cut; mask = mix(mask, noised(p / 31.0).x * 0.6, 0.7); }
	}
	return height;
}

#if defined(PASS_HEIGHT)
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32f) uniform restrict writeonly image2DArray out_h;
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2DArray out_n;
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, int(pc.strip.x));
	if (px.x >= RES || px.y >= RES) return;
	vec2 g = vec2(px - 1);
	vec3 dir = normalize(pc.origin.xyz + pc.du.xyz * g.x + pc.dv.xyz * g.y);
	float mask;
	float h = planet_height(dir, pc.shape.w, mask);
	imageStore(out_h, ivec3(px, int(pc.du.w)), vec4(h));
	imageStore(out_n, ivec3(px, int(pc.du.w)), vec4(dir, mask));
}
#elif defined(PASS_NORMAL)
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, r32f) uniform restrict readonly image2DArray in_h;
layout(set = 0, binding = 1, rgba16f) uniform restrict image2DArray io_n;
layout(set = 0, binding = 3, rgba8) uniform restrict writeonly image2DArray out_c;
// layers of noise from `size` metres down, leaving out what this tile is too coarse to hold; about 0..1
float cover(vec3 q, float size, int count, float seed_) {
	float sum = 0.0, amp = 1.0, all = 0.0;
	for (int o = 0; o < count; o++) {
		float k = smoothstep(pc.shape.w * 2.0, pc.shape.w * 4.5, size);
		sum += noised(q / size + seed_ + float(o) * 7.7).x * amp * k;
		all += amp;
		size *= 0.41; amp *= 0.62;
	}
	return clamp(sum / all * 1.15 + 0.5, 0.0, 1.0);
}
vec3 cube(ivec2 px) { vec2 g = vec2(px - 1); return pc.origin.xyz + pc.du.xyz * g.x + pc.dv.xyz * g.y; }
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= RES || px.y >= RES) return;
	int l = int(pc.du.w);
	ivec2 a = max(px - ivec2(1, 0), ivec2(0)), b = min(px + ivec2(1, 0), ivec2(RES - 1));
	ivec2 c = max(px - ivec2(0, 1), ivec2(0)), d = min(px + ivec2(0, 1), ivec2(RES - 1));
	float R = pc.origin.w;
	vec3 p0 = cube(px);
	float L = length(p0);
	vec3 dir = p0 / L;
	float h0 = imageLoad(in_h, ivec3(px, l)).r;
	float s = (R + h0) / L;
	// tangent steps on the sphere, computed as small differences to keep precision
	vec3 tu = pc.du.xyz * float(b.x - a.x); tu = (tu - dir * dot(tu, dir)) * s;
	vec3 tv = pc.dv.xyz * float(d.y - c.y); tv = (tv - dir * dot(tv, dir)) * s;
	tu += dir * (imageLoad(in_h, ivec3(b, l)).r - imageLoad(in_h, ivec3(a, l)).r);
	tv += dir * (imageLoad(in_h, ivec3(d, l)).r - imageLoad(in_h, ivec3(c, l)).r);
	vec3 n = normalize(cross(tu, tv));
	n = dot(n, dir) < 0.0 ? -n : n;
	// octahedral normal in xy, moisture in z, erosion in w
	vec3 q = dir * R;
	float moist = noised(q / (pc.shape.x * 0.42) + 91.0).x + 0.5 * noised(q / (pc.shape.x * 0.13) + 53.0).x + 0.22 * noised(q / 1400.0 + 31.0).x;
	// what covers the land: thickets, dry patches, single shrubs, stony places
	imageStore(out_c, ivec3(px, l), vec4(cover(q, 640.0, 5, 3.0), cover(q, 2300.0, 5, 47.0), cover(q, 34.0, 3, 19.0), cover(q, 380.0, 5, 83.0)));
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	vec2 e = n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
	imageStore(io_n, ivec3(px, l), vec4(e, clamp(moist * 0.6 + 0.5, 0.0, 1.0), imageLoad(io_n, ivec3(px, l)).a));
}
#elif defined(PASS_TREES)
// Lists the trees that really grow on a forest tile, in the layout a MultiMesh wants
// (12 floats of transform, then u, v, size, random). The first 16 floats hold the count.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, r32f) uniform restrict readonly image2DArray in_h;
layout(set = 0, binding = 1, rgba16f) uniform restrict readonly image2DArray in_n;
layout(set = 1, binding = 0, std430) restrict buffer Out { uint count; uint pad[15]; float data[]; };
const uint TRIES = 1600u;
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= TRIES) return;
	int l = int(pc.du.w);
	uvec3 s = uvec3(i, floatBitsToUint(pc.origin.x) ^ floatBitsToUint(pc.origin.y), floatBitsToUint(pc.origin.z) + 77u);
	vec3 r = vec3(pcg(s)) / 4294967295.0;
	vec3 r2 = vec3(pcg(s + 991u)) / 4294967295.0;
	vec2 uv = (vec2(float(i % 40u), float(i / 40u)) + r.xy) / 40.0;
	ivec3 px = ivec3(ivec2(uv * 128.0 + 1.5), l);
	float h = imageLoad(in_h, px).r;
	vec4 nm = imageLoad(in_n, px);
	vec3 n = vec3(nm.xy, 1.0 - abs(nm.x) - abs(nm.y));
	float t = max(-n.z, 0.0);
	n.x += n.x >= 0.0 ? -t : t; n.y += n.y >= 0.0 ? -t : t;
	vec2 g = uv * 128.0;
	vec3 dir = normalize(pc.origin.xyz + pc.du.xyz * g.x + pc.dv.xyz * g.y);
	float f = dot(normalize(n), dir);
	float snow = pc.shape.y * 0.52;
	float grow = smoothstep(0.44, 0.66, nm.z) * smoothstep(0.80, 0.90, f) * smoothstep(14.0, 30.0, h) * smoothstep(snow * 0.85, snow * 0.6, h);
	// forests have real edges, and clearings big enough to land in; no lone trees over open fields
	vec3 wp = dir * pc.origin.w;
	float open_ = noised(wp / 1300.0 + 41.0).x + noised(wp / 420.0 + 13.0).x * 0.35;
	grow = smoothstep(0.30, 0.62, grow) * smoothstep(-0.16, 0.06, open_);
	bool sea = h < -9.0;
	if (sea) {
		// reefs come in thick patches with open sand between
		vec3 q = dir * pc.origin.w;
		float patch_ = noised(q / 170.0 + 3.0).x + noised(q / 61.0 + 8.0).x * 0.5;
		grow = smoothstep(-0.10, 0.45, patch_) * 0.95 + 0.05;
	}
	for (int i = 0; i < PAD_COUNT; i++) {
		if (pads[i * 2].w <= 0.0) break;
		if (length(dir - pads[i * 2].xyz) * pc.origin.w < pads[i * 2].w * 1.25) return;
	}
	float low_;
	if (gorge_far(dir, low_) < 34.0) return; // the canyon floor stays free
	bool stone = false, odd = false;
	if (pc.shape.w > 0.5 && !sea && h > 4.0 && h < snow * 0.8 && f > 0.80) { // stands of this world's own strange plants
		float stand = smoothstep(0.02, 0.30, noised(wp / 760.0 + 91.0).x + noised(wp / 230.0 + 17.0).x * 0.45);
		if (r2.x < stand * 0.075 + 0.0010) odd = true;
		else if (stand > 0.55) grow *= 0.12; // few ordinary trees among them
	}
	if (pc.peak.w > 0.0 && length(dir - pc.peak.xyz) * pc.origin.w < pc.peak.w * 2.2) return; // nothing grows on the volcano
	if (!odd && r2.x >= grow) {
		if (sea || h < 3.0) return;
		// boulders: a few everywhere, many below steep ground, and in loose fields
		vec3 q = dir * pc.origin.w;
		float field = smoothstep(0.12, 0.55, noised(q / 260.0 + 71.0).x + noised(q / 90.0 + 5.0).x * 0.4);
		float steep = smoothstep(0.97, 0.86, f) * smoothstep(0.58, 0.72, f);
		if (r2.z >= 0.010 + field * 0.10 + steep * 0.16) return;
		stone = true;
	}
	uint k = atomicAdd(count, 1u) * 16u;
	for (uint j = 0u; j < 12u; j++) data[k + j] = (j == 0u || j == 5u || j == 10u) ? 1.0 : 0.0;
	data[k + 7u] = h; // taken out again before drawing (planet_terrain.gd)
	data[k + 12u] = uv.x; data[k + 13u] = uv.y; data[k + 14u] = sea ? -r.z - 0.001 : r.z; data[k + 15u] = odd ? 4.0 + r2.y : (stone ? 2.0 + r2.y : r2.y);
}
#else
layout(local_size_x = 16) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer In { vec4 dirs[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer Out { float heights[]; };
void main() {
	uint i = gl_GlobalInvocationID.x;
	float mask;
	heights[i] = planet_height(normalize(dirs[i].xyz), pc.shape.w, mask);
}
#endif
