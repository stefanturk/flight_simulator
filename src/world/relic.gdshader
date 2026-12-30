shader_type spatial;
// Old dark metal in overlapping plates, pitted and stained. A few seams still carry light.
uniform vec3 paint : source_color = vec3(0.07, 0.075, 0.085);
uniform vec3 glow : source_color = vec3(0.2, 0.9, 1.0);
uniform float cell = 14.0;
instance uniform float lit = 1.0;
varying vec3 v_p;
varying vec3 v_n;
varying float v_shade;

float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	v_p = VERTEX;
	v_n = NORMAL;
	v_shade = COLOR.g;
}

void fragment() {
	// across the plate and along the ship
	vec2 uv = vec2(atan(v_p.y, v_p.x) * max(length(v_p.xy), 1.0), v_p.z + v_shade * 40.0) / cell;
	uv.x += 0.5 * mod(floor(uv.y), 2.0);
	vec2 id = floor(uv), f = fract(uv);
	vec2 e = min(f, 1.0 - f);
	vec2 w = fwidth(uv) + 0.0001;
	float seam = 1.0 - smoothstep(0.012, 0.012 + max(w.x, w.y) * 1.5, min(e.x, e.y));
	float far = clamp(1.0 - max(w.x, w.y) * 3.0, 0.0, 1.0);
	float dirt = n3(v_p / cell * 1.7) * 0.6 + n3(v_p / cell * 7.0) * 0.4;
	float plate = h(vec3(id, 3.0));
	ALBEDO = paint * (0.6 + 0.7 * plate) * (0.55 + 0.9 * dirt) * mix(1.0, 0.45, seam * far);
	ALBEDO = mix(ALBEDO, vec3(0.16, 0.085, 0.045), smoothstep(0.62, 0.80, dirt) * 0.6);
	METALLIC = 0.65;
	ROUGHNESS = clamp(0.35 + 0.4 * dirt + 0.15 * plate, 0.0, 1.0);
	float vein = step(0.88, h(vec3(id.x, floor(id.y / 5.0), 9.0))) * (1.0 - smoothstep(0.025, 0.025 + max(w.x, 0.012), abs(f.x - 0.5)));
	float beat = 0.65 + 0.35 * sin(TIME * 0.8 - v_p.z * 0.03 + v_shade * 6.0);
	EMISSION = glow * vein * beat * lit * 1.5;
}
