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
uniform float regal = 0.0; // a palace: walls of cut stone, roofs of gold plates. COLOR.a: 1 = polished gold, 0.5 = a window pane
varying float v_up;
varying vec3 v_t; // along and up the surface, as the camera sees it
varying vec3 v_b;
instance uniform float own_id = -1.0;
varying float v_id;
varying float v_y;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { v_id = (own_id < 0.0 ? float(INSTANCE_ID) : own_id) * 7.31; v_y = VERTEX.y; v_up = NORMAL.y;
	mat3 m = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 t = abs(NORMAL.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	v_t = normalize(m * t);
	v_b = normalize(m * cross(NORMAL, t));
}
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
	if (sunk > 0.5) { // cities under the sea shine in cool colours, each house in its own
		float c_ = h21(vec2(floor(v_id * 37.0), 4.0));
		vec3 cool = c_ < 0.4 ? vec3(0.10, 0.85, 1.0) : c_ < 0.7 ? vec3(0.20, 0.45, 1.0) : c_ < 0.88 ? vec3(0.15, 1.0, 0.65) : vec3(0.62, 0.35, 1.0);
		warm = mix(cool, vec3(1.0, 0.75, 0.45), step(0.86, h21(id + 21.0))); // and here and there somebody has a lamp on
	}
	EMISSION = warm * win * mix(lit, 0.55, far_) * on * mix(0.30, 15.7, sunk) + trim * COLOR.g * mix(0.9 - 0.75 * regal, mix(0.5, 2.6, sunk), on) * (1.0 + 7.0 * sunk);
	if (regal > 0.5) {
		float clear_ = clamp(1.4 - px * 1.6, 0.0, 1.0); // small things fade out before they could shimmer
		if (COLOR.b > 0.5) {
			bool plain = COLOR.a > 0.5;
			// rows of plates, each row shifted by half, each plate a little different and tilted its own way
			vec2 q = UV / vec2(1.4, 1.1);
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 n_ = floor(q), e = fract(q);
			float own = h21(n_ + 5.3), own2 = h21(n_ * 1.7 + 11.0);
			float gap = min(min(e.x, 1.0 - e.x) * 1.4, e.y * 1.1);
			float seam = plain ? 0.0 : (1.0 - smoothstep(0.03, 0.05 + px, gap)) * clear_;
			float lip = plain ? 0.0 : smoothstep(0.35, 0.0, 1.0 - e.y) * clear_; // tucked under the row above
			float worn = vn(UV * vec2(0.35, 0.10) + v_id) * 0.6 + vn(UV * vec2(1.3, 0.35)) * 0.4;
			vec3 gold = roof * mix(vec3(1.0), vec3(1.04, 0.90, 0.70), own2) * (plain ? 1.0 : mix(1.0, 0.72 + 0.45 * own, clear_));
			float green = plain ? 0.0 : smoothstep(0.52, 0.80, worn + 0.18 * smoothstep(5.0, 0.0, UV.y)) * 0.55; // where rain runs, it has gone dull
			gold = mix(gold, vec3(0.20, 0.30, 0.22), green);
			ALBEDO = gold * (1.0 - 0.75 * seam) * (1.0 - 0.45 * lip);
			METALLIC = 0.88 * (1.0 - 0.7 * green) * (1.0 - 0.5 * seam);
			ROUGHNESS = clamp((plain ? 0.24 : 0.30 + 0.16 * own) + 0.35 * green + 0.3 * seam, 0.05, 1.0);
			if (!plain) NORMAL = normalize(NORMAL + (v_t * (own - 0.5) * 0.10 + v_b * ((own2 - 0.5) * 0.08 - 0.10 * (e.y - 0.5))) * clear_);
		} else if (COLOR.a > 0.25) {
			ALBEDO = vec3(0.025, 0.035, 0.045);
			METALLIC = 0.0;
			ROUGHNESS = 0.08;
			EMISSION = vec3(1.0, 0.62, 0.30) * 0.8 * on;
		} else if (abs(v_up) < 0.5) { // courses of cut stone
			vec2 q = UV / vec2(2.6, 1.15);
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 e = min(fract(q), 1.0 - fract(q)) * vec2(2.6, 1.15);
			float joint = (1.0 - smoothstep(0.025, 0.045 + px, min(e.x, e.y))) * clear_;
			ALBEDO *= mix(1.0, (0.90 + 0.18 * h21(floor(q) + 2.0)) * (1.0 - 0.42 * joint), 1.0 - win);
		}
	}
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
