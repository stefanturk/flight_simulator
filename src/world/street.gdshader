shader_type spatial;
// The ground of a city: dark streets between paved blocks, with lines, crossings, and lights running along them.
// UV = metres from the middle.
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
uniform vec3 flora = vec3(1.0);
uniform float lot = 96.0;
uniform float globe = 0.0; // a whole world of streets, see metro.gd: red marks the parks
instance uniform vec4 one = vec4(0.0, 0.0, 1000.0, 1000.0); // its outline: middle, half as wide and as long
instance uniform vec4 two = vec4(0.0, 0.0, 1000.0, 1000.0); // the other half of a twin city
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV;
	float px = max(length(fwidth(p)), 1e-3);
	float r = min(length((p - one.xy) / one.zw), length((p - two.xy) / two.zw)) * 1.02;
	float mid_x = min(abs(p.x - one.x), abs(p.x - two.x)); // from the nearest avenue
	vec2 g = abs(fract(p / lot + 0.5) - 0.5) * lot; // metres from the nearest street's middle line
	bool avenue = globe < 0.5 && mid_x < 108.0;
	float s = min(g.x, g.y);
	if (avenue) s = g.y;
	float street = 1.0 - smoothstep(9.0, 9.0 + px, s);
	// toward the edge whole blocks are still open land, and only the streets reach out
	float out_ = smoothstep(0.66, 1.0, r);
	if (globe > 0.5) r = 0.0;
	if (globe < 0.5) out_ += 0.0; else out_ = 0.0;
	if (r > 1.0 || (s > 13.0 && h21(floor(p / lot) + 31.0) < out_ * 1.5) || (r > 0.93 && s > 9.6)) discard;
	float grain = vn(p * 0.7) * 0.5 + vn(p * 3.1) * 0.3 + vn(p * 0.05) * 0.4;
	vec3 tar = vec3(0.035, 0.036, 0.040) * (0.7 + grain * 0.6);
	vec2 slab = abs(fract(p / 4.0) - 0.5) * 4.0;
	float gap = smoothstep(1.92 - px, 1.96, max(slab.x, slab.y)) * clamp(0.3 / px, 0.0, 1.0);
	vec3 stone = vec3(0.115, 0.112, 0.108) * (0.65 + grain * 0.45) * (0.9 + 0.2 * h21(floor(p / 4.0))) * (1.0 - gap * 0.4);
	// some blocks are gardens, and the avenue has long lawns beside the runway
	vec2 block = floor(p / lot);
	float park = avenue ? smoothstep(32.0, 34.0, mid_x) * (1.0 - smoothstep(92.0, 94.0, mid_x)) : (globe > 0.5 ? step(0.5, COLOR.r) : step(0.86, h21(block + 7.0)));
	park *= smoothstep(15.0, 17.0, s);
	float pool = 0.0;
	if (park > 0.0) { // lawns, winding paths, flower beds, ponds, and hedges along the edge
		vec3 leaf = mix(vec3(dot(flora, vec3(0.3, 0.6, 0.1))), flora, 0.75);
		float mow = 0.93 + 0.14 * smoothstep(-0.2, 0.2, sin((p.x + p.y) * 0.55)) * clamp(1.5 / px, 0.0, 1.0);
		vec3 lawn = vec3(0.062, 0.112, 0.030) * leaf * (0.55 + grain * 0.8) * mow;
		float w1 = vn(p * 0.022 + 3.0), w2 = vn(p * 0.030 + 40.0);
		float path = 1.0 - smoothstep(1.6, 1.9 + px, abs(w1 - 0.5) * 60.0);
		float pond = smoothstep(0.71, 0.73, w2);
		float bed = smoothstep(0.62, 0.66, vn(p * 0.16)) * smoothstep(0.45, 0.62, w2) * (1.0 - pond);
		vec3 bloom = mix(vec3(0.34, 0.05, 0.10), vec3(0.40, 0.26, 0.05), step(0.5, h21(floor(p * 0.12)))) * (0.4 + h21(floor(p * 2.5)));
		lawn = mix(lawn, bloom, bed * 0.75);
		lawn = mix(lawn, vec3(0.17, 0.155, 0.13) * (0.7 + grain * 0.4), path);
		lawn = mix(lawn, vec3(0.20, 0.19, 0.17), smoothstep(0.70, 0.71, w2));
		lawn = mix(lawn, vec3(0.012, 0.035, 0.042), pond);
		stone = mix(stone, lawn, park);
		pool = pond * park;
	}
	vec3 col = mix(stone, tar, street);
	float along = g.x < g.y && !avenue ? p.y : p.x;
	float dash = (1.0 - smoothstep(0.14, 0.18 + px, s)) * step(0.5, fract(along / 9.0)) * clamp(0.4 / px, 0.0, 1.0);
	col = mix(col, vec3(0.55), dash * 0.7);
	float over = max(g.x, g.y), cross_ = g.x < g.y ? p.x : p.y; // crossings, stop lines and kerbs
	if (!avenue) {
		float zebra = step(11.5, over) * step(over, 15.0) * step(s, 8.3) * step(0.5, fract(cross_ / 1.3));
		zebra = max(zebra, step(16.2, over) * step(over, 16.7) * step(s, 8.3));
		col = mix(col, vec3(0.42), zebra * 0.75 * (0.6 + 0.4 * grain) * clamp(0.6 / px, 0.0, 1.0));
		col = mix(col, vec3(0.20, 0.195, 0.185), smoothstep(9.0, 9.0 + px, s) * (1.0 - smoothstep(9.4, 9.4 + px, s)) * clamp(0.5 / px, 0.0, 1.0));
		float wheel = smoothstep(0.7, 0.15, abs(abs(s - 4.4) - 0.9));
		col *= 1.0 - 0.22 * wheel * street;
		vec2 lid = fract(p / vec2(31.0, 37.0)) * vec2(31.0, 37.0) - vec2(12.0, 17.0);
		col *= 1.0 - 0.5 * street * smoothstep(0.46, 0.42, length(lid)) * clamp(0.3 / px, 0.0, 1.0);
	}
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.85, 0.45, street), 0.06, pool);
	SPECULAR = 0.35;
	float rim = (1.0 - smoothstep(0.09, 0.16 + px, abs(s - 9.55))) * clamp(0.6 / px, 0.25, 1.0);
	// wheels on the ground: white coming, red going
	float side = g.x < g.y && !avenue ? sign(fract(p.x / lot + 0.5) - 0.5) : sign(fract(p.y / lot + 0.5) - 0.5);
	float lane = 1.0 - smoothstep(1.0, 1.6 + px * 0.5, abs(s - 4.2));
	float cell = along / 26.0 + side * TIME * 0.62;
	float car = step(0.55, h21(vec2(floor(cell), floor(p.x / lot + 0.5) * 3.0 + floor(p.y / lot + 0.5)))) * (1.0 - smoothstep(0.03, 0.07 + px / 26.0, abs(fract(cell) - 0.5)));
	EMISSION = trim * rim * mix(0.12, 0.22, night) + (side > 0.0 ? vec3(1.0, 0.85, 0.6) : vec3(1.0, 0.08, 0.04)) * lane * car * street * mix(0.5, 0.45, night)
		+ vec3(1.0, 0.7, 0.4) * night * 0.010 * (1.0 - park);
}
