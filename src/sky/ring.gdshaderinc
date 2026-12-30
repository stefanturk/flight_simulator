// How dense a planet's rings are at r, counted in radii of the planet.
uniform vec2 ring_span = vec2(1.4, 2.2);
uniform float ring_seed = 0.0;
float ring_line(float x) { float i = floor(x), f = fract(x); vec2 h = fract(sin(vec2(i, i + 1.0) * 12.9898 + ring_seed) * 43758.5453); return mix(h.x, h.y, f * f * (3.0 - 2.0 * f)); }
float ring_density(float r) {
	float k = (r - ring_span.x) / (ring_span.y - ring_span.x);
	if (k <= 0.0 || k >= 1.0) return 0.0;
	float d = 0.35 + 0.65 * ring_line(k * 7.0) * (0.55 + 0.45 * ring_line(k * 31.0)) + 0.18 * (ring_line(k * 90.0) - 0.5);
	d *= 1.0 - 0.92 * smoothstep(0.035, 0.015, abs(k - 0.62)); // the great gap
	return clamp(d, 0.0, 1.0) * smoothstep(0.0, 0.05, k) * smoothstep(1.0, 0.93, k);
}
