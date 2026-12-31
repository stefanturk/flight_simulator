shader_type spatial;
render_mode cull_back, shadows_disabled;
// A boiling ball of fire that cools into smoke and breaks up. It is solid, so it stands out against the sky.
instance uniform float age = 0.0; // 0 to 1
instance uniform float seed = 0.0;
instance uniform float heat_of = 1.0; // 0 = only dust
instance uniform vec4 dust = vec4(0.0); // a = how much the smoke takes this colour
varying vec3 v_p;
varying float v_n;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return vn(p) * 0.52 + vn(p * 2.03 + 3.1) * 0.27 + vn(p * 4.1 + 7.7) * 0.14 + vn(p * 8.3 + 1.7) * 0.07; }
void vertex() {
	vec3 q = NORMAL * 1.7 + seed * 7.13 + vec3(0.0, -age * 1.4, 0.0);
	v_n = fbm(q);
	VERTEX = NORMAL * (0.45 + 1.0 * v_n);
	v_p = VERTEX;
}
void fragment() {
	float d = fbm(v_p * 2.6 + seed * 3.7 + vec3(0.0, -age * 2.2, 0.0));
	float speck = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588 * mod(floor(TIME * 60.0), 64.0), vec2(0.06711056, 0.00583715))));
	float rim = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float solid = smoothstep(0.0, 0.42, rim + (d - 0.5) * 0.5) * smoothstep(age * 1.25 - 0.42, age * 1.25 - 0.10, d);
	if (solid <= 0.32 + 0.36 * speck) discard; // a narrow band of speckle: a wide one shows as dots against the sky
	float heat = clamp(1.32 - age * 3.1 + (d - 0.5) * 2.3 - (1.0 - rim) * 0.35, 0.0, 1.0) * heat_of;
	float burst = 1.0 - smoothstep(0.0, 0.045, age);
	ALBEDO = mix(vec3(0.045, 0.038, 0.034), vec3(0.17, 0.165, 0.16), smoothstep(0.25, 0.95, age)) * (0.6 + d * 0.8);
	ALBEDO = mix(ALBEDO, dust.rgb * (0.55 + d * 0.8), dust.a);
	EMISSION = vec3(1.0, 0.13, 0.012) * heat * 3.6 + vec3(1.0, 0.46, 0.09) * pow(heat, 2.5) * 7.0 + vec3(1.0, 0.8, 0.5) * pow(heat, 7.0) * 6.0 + vec3(1.0, 0.85, 0.65) * burst * 7.0 * heat_of;
	NORMAL = normalize(NORMAL + (d - 0.5) * 0.9);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
