shader_type canvas_item;
// Lightspeed: streaks of light rushing past, made from noise in polar coordinates.
uniform float speed_ = 1.0;
uniform float amount = 1.0;
uniform vec3 tint = vec3(0.45, 0.65, 1.0);
uniform float wide = 1.7778;
uniform float t = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	vec2 c = (UV - 0.5) * vec2(wide, 1.0);
	c += vec2(sin(t * 1.3), cos(t * 1.7)) * 0.025;
	float r = length(c) + 1e-3;
	float a = atan(c.y, c.x) / 6.2831853 + 0.5;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float n = 90.0 + float(i) * 70.0;
		float id = floor(a * n);
		float s = h(vec2(id, float(i) * 7.0));
		float z = fract(0.22 / r * (0.5 + s) + t * (0.7 + s * 1.4) * speed_ + s * 9.0);
		float line = smoothstep(0.5, 0.05, abs(fract(a * n) - 0.5)) * smoothstep(0.55, 1.0, z) * smoothstep(0.03, 0.30, r);
		col += mix(tint, vec3(1.0), s * 0.7) * line * (0.5 + s) * step(0.45, s);
	}
	col += tint * exp(-r * 9.0) * 1.1 + vec3(1.0) * exp(-r * 34.0) * 1.6;
	COLOR = vec4(col * 1.3, amount);
}
