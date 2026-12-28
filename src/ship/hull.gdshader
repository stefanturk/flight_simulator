shader_type spatial;
// Painted metal worked out from the position on the ship: panels, rivets, worn edges, soot.
uniform vec3 paint : source_color = vec3(0.50, 0.53, 0.56);
uniform vec3 paint2 : source_color = vec3(0.24, 0.27, 0.31);
uniform float two_tone = 1.0;
uniform float soot_on = 1.0;
uniform float matte = 0.0; // 1: the dull paint of a real fighter, with stencils and touched-up panels
uniform float panel = 1.0; // size of the plates: larger on ships and buildings
uniform vec3 part_offset = vec3(0.0); // wings have their own origin
varying vec3 p_obj;
varying vec3 n_obj;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.1 + 7.0) * 0.28 + vn(p * 4.3 + 3.0) * 0.15 + vn(p * 9.1) * 0.07; }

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
	CLEARCOAT = 0.35 * (1.0 - matte) * (1.0 - wear) * (1.0 - soot);
	CLEARCOAT_ROUGHNESS = 0.18;
	// a slight dent per panel makes the reflections break up like real sheet metal
	vec3 t = vec3((f.x - 0.5) * 0.028 * (tone - 0.3), 0.0, (f.y - 0.5) * 0.028);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(t.z, 0.0, t.x, 0.0)).xyz);
}
