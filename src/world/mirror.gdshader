shader_type spatial;
// A mirror of thousands of six-sided panes, each tipped a little its own way.
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.74, 0.38);
uniform float size = 26.0;
varying vec3 v_p;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() { v_p = VERTEX; }
void fragment() {
	vec2 p = v_p.xz / size;
	vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 q = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec4 x = dot(q.xy, q.xy) < dot(q.zw, q.zw) ? vec4(q.xy, c.xy) : vec4(q.zw, c.zw + 0.5);
	vec2 a = abs(x.xy);
	float edge = 0.5 - max(dot(a, s * 0.5), a.x);
	float px = fwidth(p.x) + fwidth(p.y);
	float seam = smoothstep(0.015, 0.03 + px, edge);
	float r = h(x.zw), r2 = h(x.zw + 7.3);
	vec3 tip = (vec3(r, r2, fract(r * 7.1)) - 0.5) * 0.10 * clamp(1.0 - px, 0.0, 1.0);
	NORMAL = normalize(NORMAL + tip);
	ALBEDO = tint * mix(0.25, 0.72 + 0.28 * r, seam);
	METALLIC = 1.0;
	ROUGHNESS = mix(0.7, 0.10 + 0.16 * r2, seam);
}
