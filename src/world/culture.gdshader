shader_type spatial;
// Buildings of the other peoples. UV = metres around and up. COLOR.r = wall with windows, g = glowing edge, b = second colour.
uniform vec3 wall : source_color = vec3(0.7);
uniform vec3 roof : source_color = vec3(0.4);
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float gloss = 0.1;
uniform float round_win = 0.0;
uniform float night = 0.0;
uniform float sunk = 0.0; // under water the lights are always on
uniform float flat_ = 0.0; // a floor, with paving
uniform float painted = 0.0; // every one in another colour
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float ivy = 0.0; // how green it is
uniform vec3 flora = vec3(1.0);
varying float v_up;
instance uniform float own_id = -1.0;
varying float v_id;
varying float v_y;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { v_id = (own_id < 0.0 ? float(INSTANCE_ID) : own_id) * 7.31; v_y = VERTEX.y; v_up = NORMAL.y; }
void fragment() {
	float px = max(length(fwidth(UV)), 1e-3);
	float me = h21(vec2(v_id, 3.0));
	vec3 g = texture(grain, UV * 0.11).rgb;
	vec3 g2 = texture(grain, UV * 0.53).rgb;
	float rough_look = dot(g, vec3(0.5)) * 0.6 + dot(g2, vec3(0.5)) * 0.4;
	vec3 base = mix(wall, roof, step(0.5, COLOR.b));
	base = mix(base, base.gbr, (me - 0.5) * 0.25);
	if (painted > 0.5) base = 0.08 + 0.6 * (0.5 + 0.5 * cos(6.283 * (me + vec3(0.0, 0.33, 0.67))));
	vec3 col = base * mix(0.45 + 0.95 * rough_look, 0.9 + 0.2 * rough_look, gloss);
	col *= mix(0.62, 1.0, smoothstep(-1.0, 7.0, v_y)); // dirt and shade at the foot
	if (flat_ > 0.5) {
		vec2 s = abs(fract(UV / 14.0) - 0.5) * 14.0;
		col = base * (0.6 + 0.7 * rough_look) * (0.88 + 0.24 * h21(floor(UV / 14.0)));
		col *= 1.0 - 0.45 * smoothstep(6.8 - px, 6.95, max(s.x, s.y)) * clamp(0.4 / px, 0.0, 1.0);
	}
	col *= 1.0 - 0.22 * smoothstep(0.55, 0.9, texture(grain, vec2(UV.x * 0.4, UV.y * 0.02)).g) * (1.0 - gloss); // rain streaks
	vec2 bay = mix(vec2(2.6, 3.4), vec2(3.0, 3.6), round_win);
	vec2 id = floor(UV / bay), f = (fract(UV / bay) - 0.5) * bay;
	float d = mix(max(abs(f.x) - 0.62, abs(f.y) - 0.95), length(f) - 0.82, round_win);
	float win = (1.0 - smoothstep(0.0, 0.05 + px, d)) * COLOR.r * step(0.18, h21(id + v_id));
	float rim = (1.0 - smoothstep(0.0, 0.05 + px, abs(d - 0.10) - 0.09)) * COLOR.r;
	float far_ = clamp(px * 0.9 - 0.4, 0.0, 1.0);
	win = mix(win, 0.24 * COLOR.r, far_);
	col = mix(col, col * 0.55, rim * (1.0 - far_));
	col = mix(col, vec3(0.025, 0.035, 0.045), win);
	ALBEDO = col;
	METALLIC = mix(gloss * 0.35, 0.4, win);
	ROUGHNESS = mix(mix(0.92, 0.22, gloss) + (rough_look - 0.5) * 0.15, 0.08, win);
	float on = max(night, sunk);
	float lit = step(0.45, h21(id * 1.7 + v_id)) * (0.5 + 0.7 * h21(id + 9.0));
	vec3 warm = mix(vec3(1.0, 0.62, 0.30), trim, 0.35 * me);
	EMISSION = warm * win * mix(lit, 0.55, far_) * on * mix(0.30, 15.7, sunk) + trim * COLOR.g * mix(0.9, mix(0.5, 2.6, sunk), on) * (1.0 + 7.0 * sunk);
	// plants climb up from the streets and hang from the ledges
	if (ivy > 0.0) {
		float v1 = vn(vec2(UV.x * 0.16 + v_id, UV.y * 0.035)), v2 = vn(UV * 0.55 + v_id), v3 = vn(UV * 2.3);
		float low = smoothstep(70.0, 4.0, v_y) * 0.22;
		float leaf = smoothstep(0.60, 0.66, v1 * 0.62 + v2 * 0.28 + v3 * 0.10 + low);
		leaf = max(leaf, smoothstep(0.7, 0.85, v_up) * step(3.0, v_y)) * ivy;
		ALBEDO = mix(ALBEDO, vec3(0.075, 0.125, 0.035) * flora * (0.35 + 1.1 * v3) * (0.7 + 0.6 * v2), leaf);
		METALLIC *= 1.0 - leaf;
		ROUGHNESS = mix(ROUGHNESS, 0.85, leaf);
		EMISSION *= 1.0 - leaf;
	}
}
