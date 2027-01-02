shader_type canvas_item;
// Lightspeed. The stars stretch into thin lines, then a calm blue passage opens, and at the end it all runs backward.
// The passage moves so slowly and softly that the moments when the next world is being made hardly show.
uniform float amount = 1.0;
uniform float rush = 0.0; // 1 = stars as long streaks, 0 = the calm passage
uniform vec3 tint = vec3(0.45, 0.65, 1.0);
uniform float wide = 1.7778;
uniform float t = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float soft(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 c = (UV - 0.5) * vec2(wide, 1.0);
	float r = length(c) + 1e-3;
	vec2 dir = c / r;
	// the passage: two sheets of soft light round you, wider toward the edges
	float deep = 0.35 / (r + 0.12);
	float a = soft(dir * 1.6 + vec2(deep * 0.9 + t * 0.05, 3.0));
	float b = soft(dir * 3.1 - vec2(1.0, deep * 1.7 + t * 0.08));
	float veil = smoothstep(0.35, 1.0, a * 0.65 + b * 0.35);
	vec3 col = mix(vec3(0.004, 0.008, 0.022), tint * 0.34, veil * smoothstep(0.02, 0.55, r));
	col += tint * 0.30 * exp(-r * 5.0) + vec3(0.85, 0.93, 1.0) * 0.55 * exp(-r * r * 260.0);
	// the stars: few, thin, white in the middle of each line
	if (rush > 0.001) {
		float turn = atan(c.y, c.x) / 6.2831853 + 0.5;
		for (int i = 0; i < 3; i++) {
			float n = 110.0 + float(i) * 90.0;
			float id = floor(turn * n);
			float s = h(vec2(id, float(i) * 7.0 + 1.0));
			if (s < 0.62) continue;
			float side = abs(fract(turn * n) - 0.5) * r / n * 6.2831853; // distance from the line, in screen heights
			float line = smoothstep(0.0022, 0.0004, side);
			float from = 0.06 + 0.5 * h(vec2(id, 3.0 + float(i)));
			float len = rush * rush * (0.25 + 0.9 * s);
			float along = smoothstep(from, from + 0.04, r) * smoothstep(from + len + 0.05, from + len * 0.6, r);
			col += mix(tint, vec3(1.0), 0.6) * line * along * (0.5 + s) * min(rush * 3.0, 1.0);
		}
	}
	col += (h(FRAGCOORD.xy) - 0.5) / 255.0; // no bands in the dark
	COLOR = vec4(col, amount);
}
