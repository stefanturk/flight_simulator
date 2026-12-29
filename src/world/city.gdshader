shader_type spatial;
// Glass towers: mirrored panes in thin frames, floors that light up toward evening, glowing edges, and moving signs.
// UV = metres around and up. COLOR.r = glass wall, COLOR.g = glowing edge, COLOR.b = sign.
uniform vec3 trim : source_color = vec3(0.1, 0.7, 0.8);
uniform vec3 trim2 : source_color = vec3(1.0, 0.3, 0.6);
uniform float night = 0.0;
uniform float ivy = 0.0; // how green it is
uniform vec3 flora = vec3(1.0);
varying float v_up;
instance uniform float own_id = -1.0;
varying float v_id;
varying float v_h;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { v_id = fract(MODEL_MATRIX[3].x * 0.0) + (own_id < 0.0 ? float(INSTANCE_ID) : own_id) * 7.31; v_h = VERTEX.y; v_up = NORMAL.y; }
void fragment() {
	float px = max(length(fwidth(UV)), 1e-3);
	float kind = h21(vec2(v_id, 2.0));
	vec2 pane = vec2(UV.x / 2.4, UV.y / 4.0);
	vec2 id = floor(pane), f = fract(pane);
	vec2 e = min(f, 1.0 - f) * vec2(2.4, 4.0);
	float fine = clamp(1.4 - px * 0.7, 0.0, 1.0);
	float frame_ = (1.0 - smoothstep(0.05, 0.08 + px, min(e.x, e.y * 0.55))) * clamp(0.3 / px, 0.0, 1.0);
	// every world of towers has three kinds of glass
	vec3 tint = kind < 0.4 ? vec3(0.10, 0.16, 0.20) : (kind < 0.7 ? vec3(0.16, 0.15, 0.13) : vec3(0.06, 0.09, 0.11));
	float band = step(0.93, fract(UV.y / 48.0 + kind)); // machine floors
	float glass = COLOR.r * (1.0 - band);
	vec3 metal = mix(vec3(0.34, 0.35, 0.37), vec3(0.62, 0.60, 0.57), step(0.6, h21(vec2(v_id, 5.0))));
	metal *= 0.8 + 0.3 * vn(UV * vec2(0.4, 0.06) + v_id);
	vec3 col = mix(metal, tint * (0.8 + 0.4 * h21(id + v_id)), glass);
	col = mix(col, metal * 0.8, frame_ * glass);
	ALBEDO = col;
	METALLIC = mix(0.55, 0.85, glass * (1.0 - frame_));
	ROUGHNESS = mix(0.42, 0.07 + 0.05 * h21(id + 3.0), glass * (1.0 - frame_));
	SPECULAR = 0.6;
	// panes are never perfectly flat, so each mirrors a slightly different piece of sky
	NORMAL = normalize(NORMAL + (vec3(h21(id + 11.0), h21(id + 23.0), h21(id + 37.0)) - 0.5) * 0.045 * glass * fine);
	// people at home: whole floors and single rooms
	float storey = h21(vec2(id.y, v_id));
	float room = step(0.66, h21(vec2(floor(id.x / 2.0), id.y) + v_id)) * step(0.25, h21(id * 1.3 + v_id));
	float lit = mix(0.20, max(room, step(0.93, storey)) * (0.45 + 0.8 * h21(id + 51.0)), fine);
	vec3 warm = mix(vec3(1.0, 0.66, 0.34), vec3(0.62, 0.82, 1.0), step(0.66, h21(vec2(floor(id.y / 9.0), v_id + 4.0))));
	vec3 glow = warm * lit * glass * (1.0 - frame_) * (0.02 + night * 0.20);
	float edge = COLOR.g;
	vec3 neon = kind < 0.55 ? trim : trim2;
	glow += neon * edge * mix(1.1, 0.55, night);
	if (COLOR.b > 0.5) { // signs: bars, blocks, and a slow wash of colour
		vec2 q = UV / 3.0;
		float t = TIME * 0.7 + v_id;
		vec2 b = floor(vec2(q.x * 1.2, q.y * 1.2 - floor(t * 1.5)));
		float glyph = step(0.42, h21(floor(q * 2.4) + floor(t * 0.35) * 3.1)) * step(0.35, h21(b + 3.0));
		float scan = 0.75 + 0.25 * sin(UV.y * 3.0 - TIME * 5.0);
		vec3 wash = mix(trim, trim2, 0.5 + 0.5 * sin(UV.y * 0.05 + TIME * 0.8 + v_id));
		glow = wash * (0.25 + glyph * 1.3) * scan * mix(1.3, 0.6, night);
		ALBEDO = vec3(0.01);
		METALLIC = 0.0;
		ROUGHNESS = 0.3;
	}
	if (v_h > 60.0 && COLOR.g > 0.99 && COLOR.r > 0.5) glow = vec3(3.5, 0.12, 0.08) * mix(1.0, 0.4, night) * smoothstep(0.75, 0.95, sin(TIME * 2.4 + v_id)); // warning lights
	EMISSION = glow;
	// plants climb up from the streets and hang from the ledges
	if (ivy > 0.0) {
		float v1 = vn(vec2(UV.x * 0.16 + v_id, UV.y * 0.035)), v2 = vn(UV * 0.55 + v_id), v3 = vn(UV * 2.3);
		float low = smoothstep(70.0, 4.0, v_h) * 0.22;
		float leaf = smoothstep(0.60, 0.66, v1 * 0.62 + v2 * 0.28 + v3 * 0.10 + low);
		leaf = max(leaf, smoothstep(0.7, 0.85, v_up) * step(3.0, v_h)) * ivy;
		ALBEDO = mix(ALBEDO, vec3(0.075, 0.125, 0.035) * flora * (0.35 + 1.1 * v3) * (0.7 + 0.6 * v2), leaf);
		METALLIC *= 1.0 - leaf;
		ROUGHNESS = mix(ROUGHNESS, 0.85, leaf);
		EMISSION *= 1.0 - leaf;
	}
}
