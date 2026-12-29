shader_type spatial;
// Painted metal worked out from the position on the ship: panels, rivets, worn edges, soot.
global uniform vec3 tw_sky_irradiance;
uniform float sheen = 1.0; // how much sky it mirrors
uniform vec3 paint : source_color = vec3(0.50, 0.53, 0.56);
uniform vec3 paint2 : source_color = vec3(0.24, 0.27, 0.31);
uniform float two_tone = 1.0;
uniform float soot_on = 1.0;
uniform float matte = 0.0; // 1: the dull paint of a real fighter, with stencils and touched-up panels
uniform float panel = 1.0; // size of the plates: larger on ships and buildings
uniform vec3 part_offset = vec3(0.0); // wings have their own origin
// bought paint, see style.gd: 0 as built, 1 racer, 2 tiger, 3 splinter, 4 checker, 5 fade, 6 pixel, 7 shark, 8 flame
uniform int pattern = 0;
uniform vec3 c1 : source_color = vec3(0.5);
uniform vec3 c2 : source_color = vec3(0.5);
uniform vec3 c3 : source_color = vec3(0.5);
uniform float finish = 0.0; // 0 matte, 1 gloss, 2 chrome, 3 pearl
varying vec3 p_obj;
varying vec3 n_obj;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.1 + 7.0) * 0.28 + vn(p * 4.3 + 3.0) * 0.15 + vn(p * 9.1) * 0.07; }

vec3 livery(vec3 p, vec3 n) {
	float ax = abs(p.x);
	float soft = max(fwidth(p.x) + fwidth(p.z), 0.004);
	if (pattern == 1) { // twin stripes along the back, bands across the wings
		float s = 1.0 - smoothstep(0.17, 0.17 + soft, abs(ax - 0.36));
		s = max(s, (1.0 - smoothstep(0.35, 0.35 + soft, abs(ax - 4.2))) * step(2.0, ax));
		float t = (1.0 - smoothstep(0.08, 0.08 + soft, abs(ax - 4.85))) * step(2.0, ax);
		return mix(mix(c1, c2, s), c3, t);
	}
	if (pattern == 2) {
		float w = sin(p.z * 3.4 + ax * 1.1 + (fbm(p.xz * 0.9) - 0.5) * 7.0) + (fbm(p.xz * 1.7 + 9.0) - 0.5) * 1.3;
		return mix(c1, c3, smoothstep(0.35, 0.35 + soft * 3.0, w) * smoothstep(-0.4, 0.1, n.y + 0.3)) * mix(vec3(1.0), c2 * 1.4, 0.35 * smoothstep(0.2, -0.6, n.y));
	}
	if (pattern == 3) { // sharp angular shapes
		vec2 q = p.xz * 0.42;
		vec2 a = vec2(q.x + q.y * 0.55, q.y - q.x * 0.3) + (vec2(h21(floor(q.yx * 0.8))) - 0.5) * 0.7;
		vec2 f = fract(a);
		float h = h21(floor(a) + step(f.x, f.y) * 17.0);
		return h < 0.4 ? c1 : (h < 0.72 ? c2 : c3);
	}
	if (pattern == 4) {
		vec2 q = floor(p.xz / 0.55);
		float zone = max(smoothstep(3.3, 3.3 + soft, ax), smoothstep(2.6, 2.6 + soft, p.z));
		return mix(c1, mod(q.x + q.y, 2.0) < 0.5 ? c2 : c3, zone);
	}
	if (pattern == 5) return mix(mix(c3, c2, smoothstep(-6.0, -1.0, p.z)), c1, smoothstep(-1.5, 4.5, p.z + (fbm(p.xz) - 0.5)));
	if (pattern == 6) {
		vec2 q = floor(p.xz / 0.26) * 0.26;
		float h = fbm(q * 0.75) * 0.75 + h21(q + 3.0) * 0.2;
		return h < 0.46 ? c1 : (h < 0.58 ? c2 : c3);
	}
	if (pattern == 7) { // dark back, pale belly, a coloured nose
		vec3 c = mix(c3, c1, smoothstep(-0.05, 0.05 + soft, n.y + sin(p.z * 2.0) * 0.10));
		return mix(c2, c, smoothstep(-4.6, -4.6 + soft, p.z + sin(p.y * 9.0) * 0.18));
	}
	float lick = p.z + 3.2 - pow(fbm(vec2(p.x * 2.6, p.z * 0.35)), 1.4) * 8.5;
	return mix(mix(c3, c2, smoothstep(-2.2, -0.6, lick)), c1, smoothstep(0.0, soft * 2.0, lick));
}

void vertex() { p_obj = VERTEX + part_offset; n_obj = NORMAL; }

void fragment() {
	vec3 an = abs(n_obj);
	// u runs along the ship, v across it
	vec2 uv = an.y > an.x ? vec2(p_obj.z, p_obj.x) : vec2(p_obj.z, p_obj.y + 31.0);
	uv /= panel;
	float px = max(length(fwidth(uv)), 1e-4);
	// staggered panels
	float row = floor(uv.y / 0.62);
	vec2 cell = vec2(uv.x / 1.35 + h21(vec2(row, 3.0)) * 0.9, uv.y / 0.62);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	vec2 edge = min(f, 1.0 - f) * vec2(1.35, 0.62);
	float d = min(edge.x, edge.y);
	float w = 0.007;
	float line = (1.0 - smoothstep(w, w + max(px * 1.2, 0.003), d)) * clamp(w * 3.0 / px, 0.0, 1.0);
	// rivets just inside the panel edge
	float along = edge.x < edge.y ? uv.y : uv.x;
	vec2 rv = vec2(fract(along / 0.085) - 0.5, (d - 0.032) / 0.085);
	float rivet = (1.0 - smoothstep(0.07, 0.11, length(rv))) * clamp(1.0 - px * 110.0, 0.0, 1.0);

	float tone = h21(id + 11.0);
	float dirt = fbm(uv * vec2(0.9, 3.4));
	float fine = fbm(uv * 7.0) * 0.65 + fbm(uv * 23.0) * 0.35;
	float upper = smoothstep(-0.15, 0.25, n_obj.y);
	vec3 col = mix(paint, mix(paint * 1.12, paint2, smoothstep(0.42, 0.58, fbm(uv * vec2(0.35, 0.8) + 4.0) * 0.7 + upper * 0.3)), two_tone);
	if (pattern > 0) col = livery(p_obj, n_obj);
	col *= 0.9 + tone * 0.18;
	col *= mix(1.0, mix(0.68, 0.86, matte), smoothstep(0.45, 0.85, dirt));
	float rough = 0.36 + tone * 0.12 + dirt * 0.18;
	float metal = 0.15;
	float ink = 0.0;
	if (matte > 0.0) {
		rough = 0.50 + tone * 0.10 + dirt * 0.14;
		metal = 0.0;
		// smaller hatches inside some of the plates
		vec2 hc = (f - 0.5) * vec2(1.35, 0.62);
		vec2 hs = vec2(0.22 + 0.2 * h21(id + 5.0), 0.13 + 0.06 * h21(id + 6.0));
		float hd = max(abs(hc.x) - hs.x, abs(hc.y) - hs.y);
		float hatch = step(0.55, h21(id + 21.0));
		line = max(line, hatch * (1.0 - smoothstep(0.004, 0.004 + max(px, 0.003), abs(hd))) * clamp(0.014 / px, 0.0, 1.0) * 0.8);
		col *= 1.0 + hatch * step(hd, 0.0) * (h21(id + 8.0) - 0.5) * 0.22;
		// lines of tiny lettering beside the hatches
		vec2 tp = (hc - vec2(-0.5, 0.21)) / vec2(0.016, 0.028);
		float text_ = step(0.0, tp.x) * step(tp.x, 5.0 + 14.0 * h21(id + 13.0)) * step(0.0, tp.y) * step(tp.y, 1.0) * step(0.35, h21(floor(tp * vec2(1.0, 3.0)) + id)) * step(0.6, h21(id + 33.0));
		ink = text_ * clamp(1.5 - px * 90.0, 0.0, 1.0);
		// oil and dust drawn backward by the air
		float run = fbm(vec2(p_obj.z * 0.45, uv.y * 9.0)) * fbm(vec2(p_obj.z * 1.3 + 4.0, uv.y * 21.0));
		col *= mix(1.0, 0.84, smoothstep(0.22, 0.45, run));
	}
	if (pattern > 0) {
		rough = mix(rough, finish > 1.5 && finish < 2.5 ? 0.13 : 0.24, step(0.5, finish));
		if (finish > 1.5 && finish < 2.5) metal = 0.9;
		if (finish > 2.5) col = mix(col, col.gbr * 1.2 + 0.03, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5) * 0.75);
	}
	// bare metal where air and hands wear the paint: panel edges, front of the ship
	float wear = smoothstep(0.76, 0.86, fine + (1.0 - smoothstep(0.0, 0.04, d)) * 0.13 + smoothstep(-0.3, -1.0, n_obj.z) * 0.25 - matte * 0.07);
	col = mix(col, vec3(0.55, 0.54, 0.52), wear * 0.85);
	metal = mix(metal, 0.95, wear);
	rough = mix(rough, 0.3, wear);
	// soot around the engines, streaked backward
	float soot = soot_on * smoothstep(2.6, 5.8, p_obj.z) * smoothstep(0.25, 0.7, fbm(vec2(p_obj.z * 0.7, uv.y * 7.0)) + smoothstep(4.0, 6.0, p_obj.z) * 0.35) * (1.0 - smoothstep(1.9, 2.8, abs(p_obj.x)));
	col = mix(col, vec3(0.025, 0.022, 0.02), soot * 0.85);
	rough = mix(rough, 0.85, soot);
	metal *= 1.0 - soot;
	col = mix(col, vec3(0.06), ink * 0.7);
	col *= 1.0 - line * 0.72;
	col *= 1.0 + rivet * 0.12;
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough + line * 0.3, 0.08, 1.0);
	AO = 1.0 - line * 0.5;
	CLEARCOAT = (pattern > 0 && finish > 0.5 ? 0.9 : 0.35 * (1.0 - matte)) * (1.0 - wear) * (1.0 - soot);
	CLEARCOAT_ROUGHNESS = 0.18;
	// a slight dent per panel makes the reflections break up like real sheet metal
	vec3 t = vec3((f.x - 0.5) * 0.028 * (tone - 0.3), 0.0, (f.y - 0.5) * 0.028);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(t.z, 0.0, t.x, 0.0)).xyz);
	// the sky, a bright horizon and the dark land below, mirrored in the skin: strongest at a flat angle
	vec3 back = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float edge_on = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float blur = mix(0.10, 0.55, rough);
	vec3 dome = tw_sky_irradiance * (mix(0.16, 1.0, smoothstep(-blur, blur, back.y)) + 0.55 * exp(-back.y * back.y / (blur * blur * 0.35)));
	vec3 mirror = mix(vec3(0.05), col, metal);
	EMISSION += dome * (mirror + (1.0 - mirror) * edge_on * (1.0 - rough * 0.55)) * sheen * (1.0 - soot * 0.8) * (1.0 - line * 0.6) * 1.35;
}
