shader_type spatial;
render_mode diffuse_lambert_wrap;
// Something a hundred and forty metres long that swims through thin air. It glows from inside, along old lines.
uniform float t = 0.0;
uniform float night = 0.0;
varying vec3 v_p;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	v_p = VERTEX;
	float back = smoothstep(-40.0, 85.0, VERTEX.z);
	VERTEX.y += sin(t * 1.5 - VERTEX.z * 0.032) * back * back * 21.0; // the slow beat of the tail
	float arm = smoothstep(14.0, 46.0, abs(VERTEX.x)) * (1.0 - smoothstep(20.0, 50.0, VERTEX.z));
	VERTEX.y += sin(t * 1.1 + 1.0) * arm * 19.0;
	VERTEX.x += sin(t * 0.55 - VERTEX.z * 0.02) * 4.0; // the whole body sways
}
void fragment() {
	float n = vn(v_p.zx * 0.13) * 0.6 + vn(v_p.zy * 0.6) * 0.4;
	vec3 top = mix(vec3(0.035, 0.06, 0.11), vec3(0.09, 0.14, 0.20), n);
	vec3 belly = vec3(0.50, 0.56, 0.58) * (0.8 + 0.3 * n);
	float groove = smoothstep(0.3, 0.5, abs(fract(v_p.x * 0.42) - 0.5)) * step(v_p.z, 5.0);
	belly *= 1.0 - 0.4 * groove;
	float low = smoothstep(-1.0, -7.0, v_p.y + (n - 0.5) * 5.0) * (1.0 - smoothstep(18.0, 40.0, abs(v_p.x)) * 0.6);
	vec3 col = mix(top, belly, low);
	vec2 q = vec2(v_p.z, atan(v_p.y, abs(v_p.x)) * 12.0);
	vec2 id = floor(q / 3.4);
	float r = length(fract(q / 3.4) - 0.5 - (vec2(h21(id), h21(id + 7.0)) - 0.5) * 0.5);
	float spot = (1.0 - smoothstep(0.05, 0.16, r)) * step(0.62, h21(id + 3.0)) * (1.0 - low);
	float wave = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(v_p.z * 0.07 + t * 1.3), 3.0); // light that runs along it as it sings
	float line = 1.0 - smoothstep(0.0, 0.45, abs(v_p.y - 1.5 - 1.6 * sin(v_p.z * 0.09)));
	vec3 light = vec3(0.25, 0.85, 1.0);
	float eye = 1.0 - smoothstep(0.7, 1.0, length(vec2(v_p.z + 47.0, v_p.y + 5.0)));
	ALBEDO = mix(col, vec3(0.01), eye);
	ROUGHNESS = mix(0.45, 0.1, eye);
	EMISSION = light * (spot * 1.6 + line * step(10.0, abs(v_p.x) + abs(v_p.z) * 0.2) * 0.9) * wave * mix(0.5, 1.7, night) + col * 0.10 * night;
}
