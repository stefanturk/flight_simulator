shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A force field: thin glowing six-sided cells, brighter near the ground, at the rim and where a shot lands.
// Solid lines with holes between them, because the air pass draws the sky over anything see-through.
uniform float r = 400.0;
uniform float up = 1.0;
uniform vec3 hit = vec3(0.0);
uniform float hit_on = 0.0;
uniform vec3 tone : source_color = vec3(0.25, 0.75, 1.0);
varying vec3 v_p;
void vertex() { v_p = VERTEX; }
float hexes(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5, b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return 0.5 - max(dot(g, s * 0.5), g.x);
}
void fragment() {
	vec3 d = normalize(v_p);
	vec2 uv = vec2(atan(d.z, d.x) * 5.0932, asin(clamp(d.y, 0.0, 1.0)) * 5.0) * 4.0;
	float e = hexes(uv);
	float px = max(fwidth(uv.y), fwidth(uv.x) * 0.3);
	float near = exp(-distance(v_p, hit) / (18.0 + 120.0 * (1.0 - hit_on))) * hit_on;
	float wave = smoothstep(0.93, 1.0, sin(d.y * 9.0 - TIME * 1.1));
	float wide = 0.012 + near * 0.3 + 0.012 * wave;
	float line = 1.0 - smoothstep(wide, wide + px * 0.8, e);
	float rise = smoothstep(0.0, 0.06, up * 1.08 - d.y);
	float dust = fract(52.9829189 * fract(dot(FRAGCOORD.xy + float(int(TIME * 60.0) % 8) * 5.588, vec2(0.06711056, 0.00583715))));
	float haze = 0.05 + 0.10 * pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0) + near * 0.7;
	if (max(line * 0.85, haze) * rise < dust + 0.001) discard;
	ALBEDO = tone * mix(0.8, 2.6, line) * (1.0 + near * 5.0 + wave * 0.6);
}
