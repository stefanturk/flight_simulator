shader_type spatial;
// A small world on the star map: land, sea, clouds and city lights, in its own colours.
render_mode unshaded;
uniform vec3 land : source_color = vec3(0.3, 0.4, 0.2);
uniform vec3 rock : source_color = vec3(0.4, 0.35, 0.3);
uniform vec3 sea : source_color = vec3(0.05, 0.2, 0.35);
uniform vec3 air : source_color = vec3(0.4, 0.6, 1.0);
uniform float level = 0.5; // how much of it is sea
uniform float cloudy = 0.4;
uniform float lights = 0.3;
uniform float seed = 0.0;
uniform float shut = 0.0;
varying vec3 v_p;
varying vec3 v_n;
varying vec3 v_w;
float h(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * n3(p); p = p * 2.03 + 1.7; a *= 0.5; } return s; }
void vertex() {
	float a = TIME * 0.09 + seed;
	v_p = mat3(vec3(cos(a), 0, sin(a)), vec3(0, 1, 0), vec3(-sin(a), 0, cos(a))) * normalize(VERTEX);
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 p = v_p * 2.1 + seed * 3.7;
	float g = fbm(p);
	float dry = smoothstep(level - 0.012, level + 0.012, g);
	vec3 c = mix(sea * (0.6 + 0.8 * g), mix(land, rock, smoothstep(level + 0.05, level + 0.17, g + 0.05 * n3(p * 9.0))), dry);
	c = mix(c, vec3(0.92), smoothstep(0.80, 0.90, abs(v_p.y) + 0.12 * (g - 0.5)) * 0.85);
	float cl = smoothstep(0.62 - 0.32 * cloudy, 0.82 - 0.25 * cloudy, fbm(v_p * vec3(3.0, 5.0, 3.0) + seed + vec3(TIME * 0.03, 0, 0)));
	c = mix(c, vec3(0.95), cl * 0.85);
	vec3 to_core = normalize(vec3(0.0, 0.25, 0.0) - v_w + vec3(0.0, 0.6, 0.0));
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_w);
	float day = smoothstep(-0.15, 0.55, dot(v_n, normalize(to_core + v * 0.55)));
	float town = step(0.86, h(floor(v_p * 70.0) + seed)) * dry * step(0.42, fbm(v_p * 4.0 + 9.0)) * lights;
	float rim = pow(1.0 - clamp(dot(v_n, v), 0.0, 1.0), 2.6);
	vec3 o = c * mix(0.035, 1.05, day) + vec3(1.0, 0.72, 0.35) * town * (1.0 - day) * 2.2 * (1.0 - cl) + air * rim * mix(0.25, 1.1, day);
	float grey = dot(o, vec3(0.3, 0.6, 0.1));
	ALBEDO = mix(o, vec3(0.45, 0.55, 0.75) * grey * 0.42, shut);
}
