shader_type spatial;
// Towns: scanned walls, roofs and streets. Windows are set into the wall and have rooms behind them.
// UV = metres along and up. COLOR: r = kind of window / 4, g = glow, b = surface / 15, a = which wall colour. See builder.gd.
global uniform float weather_snow;
global uniform float weather_wet;
uniform sampler2DArray scan_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray scan_shape : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wall : source_color = vec3(0.7, 0.66, 0.6);
uniform vec3 wall2 : source_color = vec3(0.5, 0.42, 0.34);
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform float night = 0.0;
instance uniform float own_id = -1.0;
instance uniform float first = 0.0; // the number of its first one, where a kind is drawn in several groups
const float SPAN[9] = {2.6, 2.7, 2.0, 2.7, 2.5, 7.0, 4.2, 5.0, 2.4}; // metres that one photograph covers
const vec3 MEAN[9] = {vec3(0.415, 0.374, 0.358), vec3(0.272, 0.241, 0.163), vec3(0.097, 0.091, 0.077), vec3(0.098, 0.097, 0.081), vec3(0.316, 0.085, 0.023), vec3(0.109, 0.105, 0.096), vec3(0.103, 0.102, 0.086), vec3(0.056, 0.059, 0.059), vec3(0.218, 0.152, 0.091)};
const vec2 CELL = vec2(3.2, 3.4);
varying vec3 v_p;
varying vec3 v_n;
varying flat vec3 v_cam;
varying flat float v_id;
varying vec3 v_t; // along and up the wall, seen from the camera
varying vec3 v_b;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }

void vertex() {
	v_id = own_id < 0.0 ? float(INSTANCE_ID) + first : own_id;
	mat3 m = mat3(MODEL_MATRIX);
	float s2 = dot(m[1], m[1]);
	v_p = VERTEX;
	v_n = NORMAL;
	v_cam = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * m / s2;
	vec3 t = abs(NORMAL.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	v_t = mat3(VIEW_MATRIX) * (m * t) / sqrt(s2);
	v_b = mat3(VIEW_MATRIX) * (m * cross(NORMAL, t)) / sqrt(s2);
}

float box_(vec2 p, vec2 lo, vec2 hi) { return step(lo.x, p.x) * step(p.x, hi.x) * step(lo.y, p.y) * step(p.y, hi.y); }

void fragment() {
	int win = int(COLOR.r * 4.0 + 0.5);
	int surf = int(COLOR.b * 15.0 + 0.5);
	float tone = COLOR.a;
	vec3 n = normalize(v_n);
	float px = max(length(fwidth(UV)), 1e-4);
	float far_ = clamp(1.7 - px * 1.1, 0.0, 1.0); // windows melt into an even tone in the distance
	int layer = surf < 9 ? surf : (surf < 11 ? 7 : 1);
	vec2 uv = surf >= 9 ? UV : UV + vec2(v_id * 1.37, 0.0);
	vec4 c = texture(scan_color, vec3(uv / SPAN[layer] * vec2(1.0, -1.0), float(layer)));
	vec3 g = texture(scan_shape, vec3(uv / SPAN[layer] * vec2(1.0, -1.0), float(layer))).rgb;
	vec2 bump = g.xy * 2.0 - 1.0;
	float ao = g.b;
	vec3 grit = c.rgb / MEAN[layer];
	float rough = c.a;
	float metal = 0.0, spec = 0.4;
	vec3 glow = vec3(0.0);
	vec3 col = c.rgb;
	// every building picks its own shade
	float pick = h21(vec2(v_id * 3.7, 1.3));
	vec3 paint = tone > 0.75 ? wall2 : (tone > 0.25 ? vec3(0.30, 0.295, 0.28) : mix(wall, mix(vec3(0.42, 0.40, 0.37), wall2, step(0.75, pick)), step(0.45, pick)));
	float big = vn(UV * vec2(0.09, 0.05) + v_id * 3.1) * 0.6 + vn(UV * vec2(0.45, 0.11) + v_id) * 0.4;
	if (surf <= 2) {
		col = paint * mix(vec3(1.0), grit, surf == 0 ? 0.8 : 0.9) * (surf == 2 ? 0.75 : 0.9);
		// rain runs down from ledges and sills, and the foot of a wall is splashed
		float streak = vn(vec2(UV.x * 2.3, UV.y * 0.10) + v_id) * vn(vec2(UV.x * 7.1, UV.y * 0.22));
		col *= mix(1.04, 0.80, smoothstep(0.18, 0.62, streak) * step(abs(n.y), 0.5));
		col *= mix(1.05, 0.72, smoothstep(0.4, 0.8, big));
		col *= mix(vec3(0.62, 0.58, 0.50), vec3(1.0), smoothstep(-0.3, 1.6 + big * 2.0, v_p.y));
	} else if (surf == 3) {
		col = mix(vec3(0.30, 0.31, 0.31), wall2 * 0.8, step(0.55, pick)) * grit * 0.8;
		if (tone > 0.25) col = vec3(0.17, 0.175, 0.18) * grit;
		float rust = smoothstep(0.60, 0.85, big + (vn(UV * 1.9 + v_id) - 0.5) * 0.4);
		col = mix(col, vec3(0.17, 0.075, 0.035) * grit, rust * 0.75);
		metal = 0.35 * (1.0 - rust);
		rough = mix(0.45, 0.85, rust);
	} else if (surf == 4 || surf == 5) {
		col = mix(vec3(dot(c.rgb, vec3(0.3, 0.6, 0.1))), c.rgb, surf == 4 ? 0.72 : 1.0) * mix(0.65, 1.15, pick) * mix(1.1, 0.7, big);
	} else if (surf == 6) {
		col = c.rgb * 1.5 * mix(1.2, 0.65, smoothstep(0.35, 0.7, big));
	} else if (surf == 8) {
		col = mix(vec3(dot(c.rgb, vec3(0.3, 0.6, 0.1))) * 1.15, c.rgb, 0.45) * mix(1.1, 0.7, big);
	} else if (surf == 9 || surf == 10) { // asphalt with paint, patches and lamps
		float worn = smoothstep(0.45, 1.15, dot(grit, vec3(0.333))) * mix(0.7, 1.0, vn(UV * 0.7));
		float patch_ = step(0.80, h21(floor(UV / vec2(3.1, 7.3)) + v_id));
		col = c.rgb * mix(1.15, 0.75, big) * mix(1.0, surf == 9 ? 0.80 : 0.90, patch_);
		float x = abs(UV.x), line = 0.0;
		if (surf == 9) {
			line = (1.0 - smoothstep(0.07, 0.09 + px, x)) * step(0.5, fract(UV.y / 6.0));
			col *= 1.0 - 0.16 * (1.0 - smoothstep(0.2, 0.7, abs(x - 1.9))); // where wheels run
			float pool = exp(-pow((fract(UV.y / 26.0) - 0.5) * 26.0 / 5.0, 2.0)) * smoothstep(6.0, 1.0, x);
			glow += vec3(1.0, 0.72, 0.42) * col * pool * night * 1.6;
		} else {
			float half_ = 17.0, z = min(UV.y, floor(tone * 255.0 + 0.5) * 10.0 - UV.y);
			line = (1.0 - smoothstep(0.45, 0.5 + px, x)) * step(0.45, fract(UV.y / 36.0)) * step(60.0, z);
			line = max(line, (1.0 - smoothstep(0.42, 0.47 + px, abs(x - half_ + 1.2))));
			line = max(line, step(8.0, z) * step(z, 36.0) * step(2.0, x) * step(x, 14.6) * step(0.42, fract(x / 2.1)));
			line = max(line, step(95.0, z) * step(z, 122.0) * step(5.0, x) * step(x, 9.5));
			vec2 bay = abs(fract(vec2(UV.x / 7.5 + 0.5, UV.y / 15.0)) - 0.5) * vec2(7.5, 15.0); // the slabs it is laid in
			col *= 1.0 - 0.38 * smoothstep(0.10 + px, 0.04, min(3.75 - bay.x, 7.5 - bay.y)) * clamp(0.12 / px, 0.0, 1.0);
			float tyre = 0.0;
			for (int i = 0; i < 5; i++) { // black lines where others touched down
				float q = float(i);
				tyre = max(tyre, smoothstep(0.34, 0.10, abs(abs(UV.x - sin(q * 7.3) * 5.0 - (z - 90.0) * 0.004 * sin(q * 3.1)) - 1.35)) * smoothstep(50.0 + q * 17.0, 72.0 + q * 17.0, z) * smoothstep(190.0 + q * 22.0, 120.0 + q * 17.0, z));
			}
			col *= 1.0 - 0.55 * tyre * (0.6 + 0.4 * vn(UV * vec2(5.0, 0.4)));
			float marks = smoothstep(9.0, 2.0, x) * smoothstep(40.0, 90.0, z) * smoothstep(230.0, 130.0, z);
			col *= 1.0 - 0.6 * marks * vn(vec2(UV.x * 2.2, UV.y * 0.035));
			if (x > half_) col = mix(col, vec3(0.16, 0.15, 0.13) * grit, 0.6);
			vec2 l = vec2(x - half_ + 0.1, (fract(UV.y / 14.0) - 0.5) * 14.0);
			float r = 0.22 + px * 0.9;
			glow += mix(trim, vec3(1.0, 0.8, 0.5), 0.75) * (1.0 - smoothstep(r * 0.5, r, length(l))) * mix(0.5, 4.0, night) * clamp(0.5 / r, 0.0, 1.0); // or far lights melt into one glare
		}
		line *= clamp((surf == 9 ? 0.16 : 0.35) / px, 0.0, 1.0);
		col = mix(col, vec3(0.50, 0.49, 0.46), line * mix(0.40, 0.92, worn));
		rough = mix(rough, 0.6, line);
	} else if (surf == 11) {
		col = mix(tone > 0.75 ? wall2 : (tone > 0.25 ? vec3(0.15, 0.155, 0.16) : vec3(0.33, 0.33, 0.325)), vec3(0.3), 0.1) * mix(1.1, 0.75, big);
		metal = 0.5; rough = 0.42 + big * 0.2; bump *= 0.2;
	} else if (surf == 12) {
		col = vec3(0.02, 0.028, 0.033); metal = 0.0; rough = 0.06; spec = 0.9; bump = vec2(0.0);
	} else if (surf == 13) {
		col = vec3(0.6); glow = (tone > 0.0 || COLOR.g > 0.3 ? vec3(3.0, 0.15, 0.08) * (0.4 + night) * smoothstep(0.2, 0.9, sin(TIME * 2.2 + v_id)) : vec3(1.0, 0.75, 0.45) * night * 7.0);
	} else if (surf == 15) { // the lamps of a moving car
		col = vec3(0.3); glow = (tone > 0.5 ? vec3(1.6, 0.05, 0.02) : vec3(1.5, 1.35, 1.1)) * mix(0.8, 5.0, night);
	} else if (surf == 14) { // car paint
		float k = h21(vec2(v_id, 9.1));
		col = k < 0.3 ? vec3(0.55) : (k < 0.5 ? vec3(0.03) : (k < 0.7 ? vec3(0.22, 0.23, 0.25) : (k < 0.85 ? vec3(0.30, 0.03, 0.02) : vec3(0.03, 0.09, 0.22))));
		metal = 0.3; rough = 0.25; spec = 0.7; bump *= 0.05;
	}
	if (win > 0) {
		vec2 f = fract(UV / CELL) * CELL;
		vec2 id = floor(UV / CELL) + vec2(v_id * 13.0, 0.0);
		vec2 lo = vec2(0.72, 0.95), hi = vec2(2.48, 2.75);
		float deep = 0.22;
		if (win == 2) { lo = vec2(0.0, 0.95); hi = vec2(3.2, 2.85); deep = 0.16; }
		else if (win == 3) { lo = vec2(0.0, 0.55); hi = vec2(3.2, 3.4); deep = 0.05; }
		else if (win == 4) { lo = vec2(0.28, 0.25); hi = vec2(2.92, 2.95); deep = 0.35; }
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec3 d = v_p - v_cam;
		vec3 rd = normalize(vec3(dot(d, t), d.y, -dot(d, n))); // z goes into the wall
		rd.z = max(rd.z, 0.03);
		float hole = box_(f, lo, hi);
		vec2 q = f + rd.xy / rd.z * deep; // where the eye meets the glass
		bool wide = win == 2 || win == 3; // unbroken bands of glass
		float on = wide ? step(lo.y, q.y) * step(q.y, hi.y) : box_(q, lo, hi);
		float glass = hole * on;
		float side = hole * (1.0 - on); // the edge of the opening
		// bars that hold the panes
		vec2 e = win == 1 ? vec2(abs(q.x - 1.6), min(abs(q.y - lo.y), abs(q.y - hi.y))) : vec2(min(abs(fract(q.x / 1.6 + 0.5) - 0.5) * 1.6, 9.0), min(abs(q.y - lo.y), abs(q.y - hi.y)));
		if (!wide) e.x = min(e.x, min(abs(q.x - lo.x), abs(q.x - hi.x)));
		float bar = (1.0 - smoothstep(0.045, 0.055 + px * 0.6, min(e.x, e.y))) * clamp(0.12 / px, 0.0, 1.0);
		// a room: walls, floor, ceiling, and a back wall
		vec2 rid = id + floor(q / CELL);
		vec2 a = mod(q, CELL);
		float r0 = h21(rid + 3.7), r1 = h21(rid * 1.7 + 9.1), r2 = h21(rid * 2.3 + 21.0);
		float back = mix(3.0, 6.5, r2);
		vec3 k = vec3((rd.x > 0.0 ? CELL.x - a.x : -a.x) / (abs(rd.x) < 1e-4 ? 1e-4 : rd.x), (rd.y > 0.0 ? 3.05 - a.y : 0.1 - a.y) / (abs(rd.y) < 1e-4 ? 1e-4 : rd.y), back / rd.z);
		float m = max(min(k.x, min(k.y, k.z)), 0.0);
		vec3 at = vec3(a, 0.0) + rd * m;
		vec3 room = mix(vec3(0.55, 0.50, 0.43), vec3(0.46, 0.50, 0.52), step(0.5, r1)) * (0.7 + 0.4 * r2);
		if (m == k.y) room *= rd.y > 0.0 ? 1.25 : 0.45;
		if (m == k.z) { // things against the back wall
			room *= 1.0 - 0.6 * step(at.y, mix(0.8, 2.0, h21(vec2(floor(at.x * 1.6), rid.x + rid.y))));
		}
		float shade = exp(-at.z * 0.55); // daylight fades with depth
		float drawn = win == 4 ? 0.0 : step(0.42, r0) * mix(0.15, 1.0, r1); // blinds, some lowered
		float blind = step(hi.y - drawn * (hi.y - lo.y), q.y);
		vec3 cloth = mix(vec3(0.50, 0.47, 0.41), vec3(0.30, 0.31, 0.32), step(0.6, r2)) * (0.85 + 0.15 * sin(q.y * 60.0) * clamp(0.02 / px, 0.0, 1.0));
		float lamp_ = step(win == 4 ? 0.25 : (win == 1 ? 0.55 : 0.68), h21(rid + 51.0));
		vec3 warm = mix(vec3(1.0, 0.64, 0.32), vec3(0.85, 0.92, 1.0), step(0.72, r1));
		vec3 inside = mix(room * shade * 0.32, cloth * 0.55, blind);
		vec3 lit = mix(room * (0.35 + 0.9 * exp(-length(at - vec3(1.6, 3.0, back * 0.5)) * 0.5)), cloth * 0.55, blind) * warm * lamp_;
		vec3 mean_in = vec3(0.075, 0.075, 0.072), mean_lit = vec3(0.24, 0.17, 0.10) * (win == 1 ? 0.9 : 0.62);
		inside = mix(mean_in, inside, far_);
		lit = mix(mean_lit, lit, far_);
		float even = (hi.x - lo.x) * (hi.y - lo.y) / (CELL.x * CELL.y);
		glass = mix(even, glass * (1.0 - bar), far_);
		vec3 frame_ = tone > 0.25 && tone < 0.75 ? vec3(0.07) : mix(vec3(0.5), vec3(0.06), step(0.5, pick));
		col = mix(col, frame_, bar * hole * on * far_);
		col = mix(col, col * 0.62, side * far_);
		if (win == 1) col *= 1.0 + 0.25 * box_(f, vec2(lo.x - 0.12, lo.y - 0.12), vec2(hi.x + 0.12, lo.y)) * far_; // the sill
		col = mix(col, inside, glass);
		rough = mix(rough, 0.05, glass);
		spec = mix(spec, 0.85, glass);
		ao = mix(ao, 1.0, glass);
		bump = mix(bump, (vec2(h21(id + 11.0), h21(id + 23.0)) - 0.5) * 0.035, glass); // panes are never quite flat
		glow += lit * glass * night * (win == 1 ? 1.0 : 0.6);
		metal *= 1.0 - glass;
	}
	glow += trim * step(0.9, COLOR.g) * mix(1.0, 2.2, night);
	bump *= clamp(1.3 - px * 2.0, 0.0, 1.0);
	NORMAL = normalize(v_t * bump.x + v_b * bump.y + NORMAL * sqrt(max(1.0 - dot(bump, bump), 0.05)));
	float top_ = smoothstep(0.6, 0.85, n.y);
	col = mix(col, vec3(0.70, 0.74, 0.79), weather_snow * top_ * (surf == 9 || surf == 10 ? 0.35 : 0.9));
	col *= 1.0 - 0.35 * weather_wet * top_;
	rough = mix(rough, 0.12 + 0.25 * big, weather_wet * top_ * 0.85);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	EMISSION = glow;
}
