shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// The body is one long tube, bent along its path here. Must match Leviathan.path() exactly.
// VERTEX.xy = across the body, VERTEX.z = metres behind the nose. COLOR: r = fin, g = back (1) to belly (0), b = eye.
uniform float s = 0.0;
uniform float sink = 0.0;
uniform float globe = 100000.0;
uniform float life = 1.0;
uniform vec3 skin : source_color = vec3(0.17, 0.25, 0.28);
uniform vec3 belly : source_color = vec3(0.62, 0.60, 0.52);
uniform vec3 glow : source_color = vec3(0.1, 0.9, 0.8);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 o;
vec3 path(float q) {
	float a = q / 900.0;
	float r = 900.0 + 24.0 * sin(a * 11.0);
	return vec3(r * cos(a), 45.0 + 190.0 * sin(a * 3.0) - r * r / (2.0 * globe) - sink, r * sin(a));
}
void vertex() {
	o = VERTEX;
	float q = s - VERTEX.z;
	vec3 p = path(q);
	vec3 t = normalize(path(q + 2.0) - path(q - 2.0));
	vec3 side = normalize(cross(t, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, t);
	float flap = COLOR.r * sin(TIME * 2.2 + VERTEX.z * 0.05) * 2.2;
	VERTEX = p + side * o.x + up * (o.y + flap * step(8.0, abs(o.x)));
	NORMAL = normalize(side * NORMAL.x + up * NORMAL.y - t * NORMAL.z);
}
void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	vec2 uv = vec2(atan(o.x, o.y) * 9.0, o.z);
	float big = texture(noise_tex, uv / 95.0).r;
	float fine = texture(noise_tex, uv / 17.0).r;
	// overlapping scales
	vec2 c = uv / vec2(2.6, 3.4);
	c.x += 0.5 * mod(floor(c.y), 2.0);
	vec2 f = fract(c) - vec2(0.5, 0.0);
	float px = length(fwidth(c));
	float edge = smoothstep(0.42, 0.62, length(f * vec2(1.0, 0.75))) * clamp(1.0 - px * 1.4, 0.0, 1.0);
	vec3 col = mix(belly, skin, smoothstep(0.22, 0.50, COLOR.g + (big - 0.5) * 0.25));
	col *= (0.62 + 0.7 * big) * (0.85 + 0.3 * fine) * (1.0 - edge * 0.45);
	col = mix(col, skin * 1.7 + glow * 0.05, COLOR.r * 0.7);
	ALBEDO = col;
	NORMAL = n;
	ROUGHNESS = mix(0.32, 0.55, edge);
	SPECULAR = 0.6;
	// light runs down its flanks
	float line = 1.0 - smoothstep(0.05, 0.17, abs(COLOR.g - 0.50 - 0.05 * sin(o.z * 0.09)));
	vec2 cell = floor(uv / 3.6);
	vec2 rnd = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)))) * 43758.5);
	float dots = (1.0 - smoothstep(0.10, 0.17, length(fract(uv / 3.6) - 0.3 - rnd * 0.4) / (0.5 + rnd.x))) * step(0.45, rnd.y);
	float run = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(o.z * 0.035 + TIME * 2.4), 3.0);
	EMISSION = glow * life * (line * dots * run * 2.4 * (1.0 - COLOR.r) + COLOR.b * 2.2 + COLOR.r * 0.03);
	BACKLIGHT = vec3(0.10) * COLOR.r;
}
