shader_type spatial;
render_mode shadows_disabled;
// The cable of the space lift. It never gets thinner than a pixel or so, so it can be seen from very far away.
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
uniform float plates = 0.0;
varying vec3 v_p;
varying float v_far;
void vertex() {
	v_p = VERTEX;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_far = distance(w, CAMERA_POSITION_WORLD);
	if (plates < 0.5) VERTEX += NORMAL * max(v_far * 0.0014 * step(2.0, UV.x) - UV.x, 0.0);
}
void fragment() {
	vec3 col = vec3(0.30, 0.31, 0.33);
	float up = UV.y;
	float pulse = smoothstep(0.96, 1.0, fract(up / 900.0 - TIME * 0.45)) + smoothstep(0.96, 1.0, fract(-up / 900.0 - TIME * 0.38));
	vec3 glow = trim * pulse * mix(1.2, 5.0, night);
	glow += vec3(6.0, 0.2, 0.1) * step(0.985, fract(up / 1500.0)) * smoothstep(0.3, 0.8, sin(TIME * 2.0)) * mix(0.5, 1.0, night);
	if (plates > 0.5) {
		vec2 q = UV * vec2(120.0, 8.0);
		vec2 e = min(fract(q), 1.0 - fract(q));
		float seam = 1.0 - smoothstep(0.02, 0.06, min(e.x * 0.6, e.y));
		col = vec3(0.42, 0.43, 0.45) * (1.0 - seam * 0.5) * (0.85 + 0.3 * fract(sin(dot(floor(q), vec2(12.9, 78.2))) * 43758.5));
		glow = trim * step(0.86, fract(UV.y + 0.43)) * 1.6 + vec3(1.0, 0.8, 0.5) * step(0.7, fract(sin(dot(floor(q * 2.0), vec2(39.3, 11.1))) * 24634.6)) * step(0.3, fract(q.y * 2.0)) * step(0.4, fract(q.x * 2.0)) * 0.7;
	}
	ALBEDO = col;
	METALLIC = 0.5;
	ROUGHNESS = 0.4;
	EMISSION = glow;
}
