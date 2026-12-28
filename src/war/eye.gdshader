shader_type spatial;
// The Warden's eye: black glass until the seals break, then an iris that follows you.
uniform vec3 glow : source_color = vec3(0.6, 0.4, 1.0);
uniform vec3 look = vec3(0.0, 0.0, 1.0);
uniform float open = 0.0;
uniform float life = 1.0;
uniform float hurt = 0.0;
varying vec3 n;
float h(float x) { return fract(sin(x * 91.7) * 4375.5); }
float smooth_h(float x) { float i = floor(x); return mix(h(i), h(i + 1.0), smoothstep(0.0, 1.0, fract(x))); }
void vertex() { n = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(n);
	float a = acos(clamp(dot(d, normalize(look)), -1.0, 1.0));
	vec3 s = normalize(cross(look, vec3(0.13, 0.98, 0.1)));
	vec3 t = cross(s, look);
	float turn = atan(dot(d, t), dot(d, s)) / TAU + 0.5;
	float fibres = smooth_h(mod(turn * 160.0, 160.0)) * 0.6 + smooth_h(mod(turn * 61.0, 61.0) + 300.0) * 0.4;
	float pupil = mix(0.02, 0.20, open) + 0.015 * sin(TIME * 2.3);
	float edge = mix(0.13, 0.62, open);
	float iris = smoothstep(pupil, pupil + 0.03, a) * (1.0 - smoothstep(edge - 0.10 * fibres, edge, a));
	float ring = (1.0 - smoothstep(0.0, 0.035, abs(a - edge))) * 1.6;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 hot = mix(glow, vec3(1.0, 0.86, 0.6), (1.0 - smoothstep(pupil, edge, a)) * open);
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = life * (hot * (iris * (0.35 + 1.6 * fibres) * mix(0.8, 2.6, open) + ring) + glow * rim * 0.7) + vec3(1.0) * hurt * 0.25;
}
