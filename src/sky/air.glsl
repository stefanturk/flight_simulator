#[versions]

lut = "#define PASS_LUT";
march = "#define PASS_MARCH";
composite = "#define PASS_COMPOSITE";

#[compute]
#version 450
#VERSION_DEFINES

// Air and clouds of a small round planet, from the ground to space.
// Rayleigh + Mie + ozone with Earth's vertical optical depth, ray-marched at half resolution
// together with fly-through clouds (density model after Tidewater / Nubis, MIT).
// World space: +Y is up at the ship, sea level is y = 0, planet centre is (0, -R, 0). Metres.

layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std140) uniform P {
	mat4 inv_proj;
	mat4 cam_to_world;
	vec4 planet; // R, atmosphere top, Rayleigh scale height, Mie scale height
	vec4 sun; // direction, illuminance
	vec4 cam_pp; // planet-space camera position modulo 32768 m, time
	vec4 ax; vec4 ay; vec4 az; // world axes in planet space
	vec4 cloud; // bottom, top, coverage, extinction (1/m)
	vec4 ambient; // sky irradiance / PI, density scale of the air
	vec4 size; // full w, h, half w, h
	vec4 misc; // frame, haze, clouds on, how brown the haze is
	vec4 wet; // how deep the camera is under water, how many weather fronts there are
	vec4 front[4]; // middle of each (world), how wide
	vec4 pour[4]; // of each: cloud cover, how much falls from it
} u;

const float PI = 3.14159265;
const float SKY = 100000.0; // nothing of this world is farther away than this
const int DIV = 3; // the march runs at a third of the resolution (keep in step with air_effect.gd)
#define BR (vec3(5.802e-6, 13.558e-6, 33.1e-6) * vec3(u.ax.w, u.ay.w, u.az.w)) // each world tints its own air
const float BM = 3.996e-6;
const float BMA = 0.44e-6;
const vec3 BO = vec3(0.650e-6, 1.881e-6, 0.085e-6);

float altitude(vec3 p) {
	float r = u.planet.x + p.y;
	float q = dot(p.xz, p.xz);
	return p.y + q / (sqrt(r * r + q) + r);
}
vec3 up_at(vec3 p) { return normalize(vec3(p.x, p.y + u.planet.x, p.z)); }

// ray against the sphere at altitude s, written to stay exact near the surface
bool shell(vec3 o, vec3 d, float s, out float t0, out float t1) {
	float a = altitude(o);
	float b = o.x * d.x + (o.y + u.planet.x) * d.y + o.z * d.z;
	float c = (a - s) * (2.0 * u.planet.x + a + s);
	float disc = b * b - c;
	if (disc < 0.0) return false;
	float q = sqrt(disc);
	t0 = -b - q; t1 = -b + q;
	return true;
}
void air(float h, out vec3 sr, out float sm, out vec3 ext) {
	float k = u.ambient.w;
	float hh = max(h, 0.0);
	float dr = exp(-hh / u.planet.z) * k;
	float dm = exp(-hh / u.planet.w) * k * u.misc.y;
	float o3 = max(0.0, 1.0 - abs(hh / u.planet.z - 3.1) / 1.9) * k;
	sr = BR * dr; sm = BM * dm;
	ext = sr + vec3(sm + BMA * dm) + BO * o3;
}
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }

#if defined(PASS_LUT)
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2D out_lut;
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	vec2 uv = (vec2(px) + 0.5) / vec2(256.0, 64.0);
	float m = uv.x * 2.0 - 1.0;
	float mu = sign(m) * m * m;
	float h = uv.y * uv.y * u.planet.y;
	vec3 o = vec3(0.0, h, 0.0), d = vec3(sqrt(max(1.0 - mu * mu, 0.0)), mu, 0.0);
	float a, b;
	vec3 od = vec3(0.0);
	float vis = 1.0;
	if (shell(o, d, 0.0, a, b) && a > 0.0) {
		vis = 0.0;
		// a tiny world's own shadow would cut through its sky like a knife: let it fade in
		float deep = (u.planet.x + h) * sqrt(max(1.0 - mu * mu, 0.0)) - u.planet.x; // how far below the ground the ray passes
		if (u.planet.x < 12000.0 && mu < 0.0) vis = smoothstep(-0.22 * u.planet.x, 0.0, deep);
	}
	shell(o, d, u.planet.y, a, b);
	float dt = b / 48.0;
	for (int i = 0; i < 48; i++) {
		vec3 sr, e; float sm;
		air(altitude(o + d * (float(i) + 0.5) * dt), sr, sm, e);
		od += e * dt;
	}
	imageStore(out_lut, px, vec4(exp(-od) * vis, 1.0));
}
#endif

#if defined(PASS_MARCH)
layout(set = 0, binding = 1) uniform sampler2D lut;
layout(set = 0, binding = 2) uniform sampler3D noise;
layout(set = 0, binding = 3) uniform sampler2D depth_tex;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D out_l;
layout(set = 0, binding = 5, rgba32f) uniform restrict writeonly image2D out_t;
layout(set = 0, binding = 6) uniform sampler2D back_tex; // depth without the sea

vec3 sun_t(float h, float mu) {
	float m = sign(mu) * sqrt(abs(mu));
	return textureLod(lut, vec2(m * 0.5 + 0.5, sqrt(clamp(h / u.planet.y, 0.0, 1.0))), 0.0).rgb;
}
vec3 to_planet(vec3 rel) { return u.cam_pp.xyz + u.ax.xyz * rel.x + u.ay.xyz * rel.y + u.az.xyz * rel.z; }
float remap(float v, float a, float b) { return clamp((v - a) / (b - a), 0.0, 1.0); }

// Weather has its own place on the planet: how far inside each front a point is.
float inside(vec3 p, int i) { return 1.0 - smoothstep(u.front[i].w * 0.55, u.front[i].w, distance(p, u.front[i].xyz)); }
float cover_at(vec3 rel) {
	float c = u.cloud.z;
	for (int i = 0; i < int(u.wet.y); i++) c = mix(c, max(c, u.pour[i].x), inside(u.cam_to_world[3].xyz + rel, i));
	return c;
}
float pour_at(vec3 p) {
	float r = 0.0;
	for (int i = 0; i < int(u.wet.y); i++) r = max(r, u.pour[i].y * inside(p, i));
	return r;
}
// rel: offset from the camera (world axes)
float cloud_base(vec3 rel, float alt, out float hf) {
	hf = (alt - u.cloud.x) / (u.cloud.y - u.cloud.x);
	if (hf <= 0.0 || hf >= 1.0) return 0.0;
	vec3 p = to_planet(rel) + vec3(u.cam_pp.w * 9.0, 0.0, u.cam_pp.w * 4.0);
	vec4 w = textureLod(noise, p / 32768.0, 0.0);
	float w2 = textureLod(noise, p / 8192.0 + 0.37, 0.0).r;
	float field = w.r * 0.65 + w2 * 0.35;
	float thr = 1.0 - cover_at(rel);
	float cov = smoothstep(thr, thr + 0.22, field);
	if (cov <= 0.002) return 0.0;
	float top = mix(0.3, 1.0, clamp(w.g * 1.5 - 0.2, 0.0, 1.0)) * mix(0.5, 1.0, cov);
	float profile = clamp(hf / 0.09, 0.0, 1.0) * sqrt(clamp((top - hf) / (top * 0.75), 0.0, 1.0));
	if (profile <= 0.0) return 0.0;
	// puffs smaller than a pixel turn into speckle, so far away they melt into their average
	float shape = mix(textureLod(noise, p / 2048.0, 0.0).r, 0.50, smoothstep(18000.0, 55000.0, length(rel)));
	return remap(shape * profile, 1.0 - cov * 0.85, 1.0) * cov;
}
float cloud_density(vec3 rel, float alt, float detail, out float hf) {
	float d = cloud_base(rel, alt, hf);
	if (d <= 0.0 || detail <= 0.0) return d;
	vec3 p = to_planet(rel) + vec3(u.cam_pp.w * 11.0, 0.0, u.cam_pp.w * 5.0);
	vec3 n = textureLod(noise, p / 512.0, 0.0).gba;
	vec3 n2 = textureLod(noise, p / 128.0, 0.0).gba;
	float e = dot(n, vec3(0.6, 0.28, 0.12)) * 0.75 + n2.r * 0.25;
	e = mix(1.0 - e, e, clamp(hf * 6.0, 0.0, 1.0));
	return remap(d, e * 0.42 * detail, 1.0);
}
// clear part of the sunlight above a point (few samples through the layer)
float cloud_shadow(vec3 rel, vec3 cam, int n, float j) {
	if (u.misc.z < 0.5) return 1.0;
	vec3 p = cam + rel;
	float a0, a1, b0, b1;
	float al = altitude(p);
	if (al > u.cloud.y) return 1.0;
	shell(p, u.sun.xyz, u.cloud.y, b0, b1);
	a1 = 0.0;
	if (al < u.cloud.x) shell(p, u.sun.xyz, u.cloud.x, a0, a1);
	float len = min(b1 - a1, 9000.0);
	float od = 0.0, hf;
	for (int i = 0; i < n; i++) {
		vec3 q = rel + u.sun.xyz * (a1 + len * (float(i) + j) / float(n));
		od += cloud_base(q, altitude(cam + q), hf);
	}
	return exp(-od * len / float(n) * u.cloud.w * 0.5);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(u.size.z) || px.y >= int(u.size.w)) return;
	int fr = int(u.misc.x) % 9;
	ivec2 fp = min(px * DIV + ivec2((fr * 4) % 3, (fr * 4 / 3) % 3), ivec2(u.size.xy) - 1);
	vec2 uv = (vec2(fp) + 0.5) / u.size.xy;
	float depth = texelFetch(depth_tex, fp, 0).r;
	vec4 v = u.inv_proj * vec4(uv * 2.0 - 1.0, max(depth, 1e-7), 1.0);
	vec3 vp = v.xyz / v.w;
	vec3 rd = normalize(mat3(u.cam_to_world) * vp);
	vec3 cam = u.cam_to_world[3].xyz;
	float surf = depth <= 0.0 ? 1e9 : length(vp);
	float jit = fract(52.9829189 * fract(dot(vec2(px), vec2(0.06711056, 0.00583715))) + 0.618034 * mod(u.misc.x, 64.0));
	vec3 L = u.sun.xyz;
	float mu = dot(rd, L);

	// Looking up from under water: air and clouds begin at the surface and reach to what stands behind it.
	float near = 0.0, stop = surf, window = 0.0;
	bool open_sky = false;
	if (u.wet.x > 0.0 && depth > 0.0) {
		float back = texelFetch(back_tex, fp, 0).r;
		vec3 top = cam + rd * surf;
		float c = dot(rd, up_at(top));
		if (back < depth * 0.999 && altitude(top) > -12.0) {
			window = smoothstep(0.55, 0.72, c); // flatter than this the surface is a mirror
			near = surf;
			open_sky = back <= 0.0;
			vec4 bv = u.inv_proj * vec4(uv * 2.0 - 1.0, max(back, 1e-7), 1.0);
			stop = open_sky ? 1e9 : length(bv.xyz / bv.w);
		}
	}

	if (u.wet.x > 1.5 && near == 0.0) { // all water between here and there: no air to work out
		imageStore(out_l, px, vec4(0.0, 0.0, 0.0, 1.0));
		imageStore(out_t, px, vec4(1.0, 1.0, 1.0, surf));
		return;
	}

	float a, b;
	vec3 Lout = vec3(0.0), Tout = vec3(1.0);
	bool hit_air = shell(cam, rd, u.planet.y, a, b) && b > 0.0;
	float t0 = max(a, near), t1 = min(b, stop);
	if (depth <= 0.0 && hit_air) {
		// no mesh drawn here: still stop at the planet
		float g0, g1;
		if (shell(cam, rd, 0.0, g0, g1) && g0 > 0.0) t1 = min(t1, g0);
	}
	if (hit_air && t1 > t0) {
		// ---- clouds first
		vec3 cl = vec3(0.0);
		float ct = 1.0, tw = 0.0, tsum = 0.0;
		float c0, c1, i0, i1;
		if (u.misc.z > 0.5 && shell(cam, rd, u.cloud.y, c0, c1) && c1 > 0.0) {
			float s = max(c0, near), e = min(c1, t1);
			float ca = altitude(cam);
			bool inner = shell(cam, rd, u.cloud.x, i0, i1);
			if (inner) {
				if (ca < u.cloud.x) s = max(s, i1); // below: start at the cloud base
				else if (i0 > 0.0) e = min(e, i0); // above or inside: stop at the base
			}
			e = min(e, s + 60000.0);
			float t = s;
			float phase_f = mix(hg(mu, 0.8), hg(mu, -0.25), 0.35);
			int clear = 3;
			vec3 amb = mix(u.ambient.rgb, vec3(dot(u.ambient.rgb, vec3(0.3, 0.5, 0.2))), 0.45) * 1.9;
			for (int i = 0; i < 72 && t < e; i++) {
				// from orbit the layer is thin and far: always cut it into enough slices
				float fine = max(45.0, min(t * 0.015 + (e - s) * 0.004, (e - s) / 30.0));
				float dt = clear > 2 ? fine * 3.0 : fine;
				vec3 rel = rd * (t + dt * jit);
				vec3 p = cam + rel;
				float al = altitude(p), hf;
				float d = cloud_density(rel, al, 1.0 - smoothstep(6000.0, 26000.0, t), hf);
				if (d <= 0.001) clear++;
				else if (clear > 2) { clear = 0; continue; } // found an edge on a long stride: redo it finely
				else clear = 0;
				if (d > 0.001) {
					float od = 0.0, st = 60.0, tt = 0.0, h2;
					for (int k = 0; k < 3; k++) {
						tt += st;
						vec3 q = rel + L * (tt - st * 0.5);
						od += cloud_base(q, altitude(cam + q), h2) * st;
						st *= 3.2;
					}
					od *= u.cloud.w;
					float ms = 0.0, x = 1.0;
					for (int k = 0; k < 3; k++) { ms += x * mix(hg(mu, 0.8 * x), hg(mu, -0.25 * x), 0.35) * exp(-od * x); x *= 0.5; }
					float sg = d * u.cloud.w;
					float powder = 1.0 - exp(-sg * 110.0);
					vec3 sunl = u.sun.w * sun_t(al, dot(up_at(p), L));
					vec3 S = sunl * ms * 2.6 * mix(1.0, powder, 0.5) + amb * mix(0.6, 1.1, hf) * mix(0.65, 1.0, powder);
					float tr = exp(-sg * dt);
					cl += ct * S * (1.0 - tr);
					tsum += t * ct * (1.0 - tr);
					tw += ct * (1.0 - tr);
					ct *= tr;
					if (ct < 0.03) { ct = 0.0; break; }
				}
				t += dt;
			}
		}
		float tc = tw > 0.0 ? tsum / tw : 1e9;

		// ---- air: light scattered toward the eye, with shafts where clouds block the sun
		const int N = 12;
		vec3 T = vec3(1.0), Lc = vec3(0.0), Tc = vec3(1.0), La = vec3(0.0);
		float pr = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
		float pm = mix(hg(mu, 0.8), hg(mu, 0.2), 0.25);
		vec3 hz = mix(vec3(1.0), vec3(1.0, 0.64, 0.36), u.misc.w); // dust is brown
		float tp = t0;
		bool passed = false;
		for (int i = 0; i < N; i++) {
			float f = (float(i) + 1.0) / float(N);
			float tn = t0 + (t1 - t0) * f * f;
			float dt = tn - tp;
			vec3 rel = rd * mix(tp, tn, jit);
			vec3 p = cam + rd * (tp + tn) * 0.5; // the air itself is smooth: only the shafts need the jitter
			float h = altitude(p);
			vec3 sr, ex; float sm;
			air(h, sr, sm, ex);
			if (u.wet.y > 0.5 && h < u.cloud.x && tp > 1500.0) ex += pour_at(p) * 2.2e-4 * vec3(1.0, 0.97, 0.94); // grey curtains of rain under a front far away
			float ms_mu = dot(up_at(p), L);
			vec3 st = sun_t(h, ms_mu);
			float shaft = tn < 40000.0 && i > 1 ? cloud_shadow(rel, cam, 1, fract(jit + float(i) * 0.618034)) : 1.0;
			vec3 S = u.sun.w * (st * max(shaft, 0.0) * (sr * pr + sm * pm * hz) + (sr + sm * hz) * 0.055 * smoothstep(-0.16, 0.25, ms_mu) * mix(st, vec3(1.0), 0.5));
			vec3 tr = exp(-ex * dt);
			vec3 add = T * S * (1.0 - tr) / max(ex, vec3(1e-9));
			if (!passed && tn >= tc) {
				float k = clamp((tc - tp) / max(dt, 1.0), 0.0, 1.0);
				Lc = La + add * k; Tc = T * mix(vec3(1.0), tr, k);
				passed = true;
			}
			La += add; T *= tr; tp = tn;
		}
		if (!passed) { Lc = La; Tc = T; }
		Lout = La * ct + Lc * (1.0 - ct) + cl * Tc;
		Tout = T * ct;
		if (near > 0.0) {
			// the sea has already drawn a clear sky here, so only the clouds are new
			if (open_sky) { Lout -= La * ct; Tout = vec3(ct); }
			Lout *= window;
			Tout = mix(vec3(1.0), Tout, window);
		}
		if (surf < 1e8 && surf < 60000.0) Tout *= mix(mix(0.42, 1.0, cloud_shadow(rd * surf, cam, 5, jit)), 1.0, window);
	}
	imageStore(out_l, px, vec4(Lout, 1.0));
	imageStore(out_t, px, vec4(Tout, surf));
}
#endif

#if defined(PASS_COMPOSITE)
layout(set = 0, binding = 1) uniform sampler2D in_l;
layout(set = 0, binding = 2) uniform sampler2D in_t;
layout(set = 0, binding = 3) uniform sampler2D depth_tex;
layout(set = 0, binding = 4, rgba16f) uniform restrict image2D color;
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(u.size.x) || px.y >= int(u.size.y)) return;
	float depth = texelFetch(depth_tex, px, 0).r;
	vec4 v = u.inv_proj * vec4((vec2(px) + 0.5) / u.size.xy * 2.0 - 1.0, max(depth, 1e-7), 1.0);
	// everything beyond the air counts as sky, or the rim of a neighbour world shows as ripples in the clouds before it
	float dist = depth <= 0.0 ? SKY : min(length(v.xyz / v.w), SKY);
	// joint bilateral 5x5: smooths the march noise, keeps silhouettes sharp
	ivec2 c = px / DIV;
	vec3 L = vec3(0.0), T = vec3(0.0);
	float w = 0.0;
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		ivec2 q = clamp(c + ivec2(x, y), ivec2(0), ivec2(u.size.zw) - 1);
		vec4 t = texelFetch(in_t, q, 0);
		t.a = min(t.a, SKY);
		vec2 o = (vec2(q) * float(DIV) + float(DIV - 1) * 0.5 - vec2(px)) / float(DIV);
		vec2 ao = abs(o) * 0.6; // a smooth window that reaches zero at its edge, or the coarse picture shows as blocks
		vec2 bw = mix(0.5 * (1.5 - min(ao, 1.5)) * (1.5 - min(ao, 1.5)), 0.75 - ao * ao, lessThan(ao, vec2(0.5)));
		float k = (bw.x * bw.y + 1e-5) / (1e-3 + abs(t.a - dist) / max(min(dist, t.a), 1.0));
		L += texelFetch(in_l, q, 0).rgb * k; T += t.rgb * k; w += k;
	}
	vec4 was = imageLoad(color, px);
	vec3 s = was.rgb;
	float over = dist >= SKY ? clamp(was.a, 0.0, 1.0) : 0.0; // how much smoke covers this piece of sky (see cover.glsl)
	// stars vanish against bright air (the sun disk is far brighter and stays)
	float lum = dot(L / w, vec3(0.2126, 0.7152, 0.0722));
	if (depth <= 0.0 && s.r < 20.0) s *= mix(exp(-lum * 60.0), 1.0, over);
	imageStore(color, px, vec4(s * mix(T / w, vec3(1.0), over) + L / w * (1.0 - over), 1.0));
}
#endif
