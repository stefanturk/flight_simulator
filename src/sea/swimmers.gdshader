shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, BLEND;
// Fish, jellyfish, whales, and drifting plankton. Everything lives in a box that wraps around the
// camera, so there is always something near, yet each creature keeps its own place in the sea.
// INSTANCE_CUSTOM = position in the box (0..1), w = random.
uniform vec3 travel; // distance flown modulo the box
uniform vec3 box = vec3(260.0, 90.0, 260.0);
uniform vec3 cam_at;
uniform vec3 ship_at;
uniform float floor_y = -100.0;
uniform float shy = 16.0; // keeps this far from the ship
uniform float size = 1.0;
uniform vec3 glow_a : source_color = vec3(0.1, 0.8, 1.0);
uniform vec3 glow_b : source_color = vec3(0.9, 0.2, 0.8);
uniform float glow = 1.0;
varying float v_rnd;
varying vec3 v_obj;
varying float v_fade;

float r1(float n) { return fract(sin(n * 78.233) * 43758.5453); }

vec3 wrap_pos(vec3 p01, vec3 drift) {
	vec3 p = p01 * box + drift - travel;
	p.xz = mod(p.xz - cam_at.xz + box.xz * 0.5, box.xz) - box.xz * 0.5 + cam_at.xz;
	p.y = mod(p01.y * box.y + drift.y - cam_at.y + box.y * 0.5, box.y) - box.y * 0.5 + cam_at.y;
	return p;
}

vec3 path(float t, vec4 id) {
#if defined(FISH)
	float school = floor(id.w * 18.0);
	float s = r1(school + 3.0);
	vec3 mid = vec3(r1(school), r1(school + 11.0), r1(school + 23.0));
	float dir = s * 6.283 + sin(t * 0.05 + s * 9.0);
	vec3 drift = vec3(cos(s * 6.283), 0.0, sin(s * 6.283)) * t * (3.0 + 3.0 * s) + vec3(sin(t * 0.21 + s * 7.0) * 9.0, sin(t * 0.17 + s * 5.0) * 5.0, cos(t * 0.19 + s * 3.0) * 9.0);
	vec3 p = wrap_pos(mid, drift);
	vec3 o = (id.xyz - 0.5) * vec3(26.0, 11.0, 26.0);
	float w = t * (0.5 + id.x * 0.3) + id.y * 6.283;
	return p + o + vec3(sin(w) * 5.0, sin(w * 1.3) * 1.6, cos(w) * 5.0);
#elif defined(WHALE)
	float a = id.w * 6.283;
	return wrap_pos(id.xyz, vec3(cos(a), 0.0, sin(a)) * t * 7.0 + vec3(0.0, sin(t * 0.07 + a) * 12.0, 0.0));
#elif defined(JELLY)
	return wrap_pos(id.xyz, vec3(sin(t * 0.1 + id.w * 9.0) * 3.0, t * 0.0 + sin(t * 0.33 + id.w * 40.0) * 3.0, cos(t * 0.13 + id.w * 5.0) * 3.0));
#else
	return wrap_pos(id.xyz, vec3(sin(t * 0.3 + id.w * 60.0), sin(t * 0.23 + id.w * 20.0) * 0.8, cos(t * 0.27 + id.w * 90.0)));
#endif
}

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	v_rnd = id.w;
	v_obj = VERTEX;
	vec3 p = path(TIME, id);
	vec3 ahead = path(TIME + 0.12, id) - p;
	if (dot(ahead, ahead) > 100.0) ahead = vec3(1.0, 0.0, 0.0); // it just wrapped round
	vec3 away = p - ship_at;
	float near = length(away);
	p += away / max(near, 0.1) * max(shy - near, 0.0);
	float edge = min(min(box.x * 0.5 - abs(p.x - cam_at.x), box.z * 0.5 - abs(p.z - cam_at.z)), box.y * 0.5 - abs(p.y - cam_at.y));
	float s = size * mix(0.55, 1.3, fract(id.w * 17.3 + id.x)) * smoothstep(0.0, box.y * 0.12, edge);
	s *= step(p.y, -2.0 - size * 0.8) * step(floor_y + size * 0.25, p.y);
	v_fade = s;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	mat3 b = mat3(1.0);
#if defined(FISH) || defined(WHALE)
	vec3 f = normalize(ahead + vec3(1e-4, 0.0, 0.0));
	vec3 r = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
	b = mat3(r, cross(r, f), -f);
	float tail = v.z + 0.5; // 0 nose, 1 tail
#if defined(FISH)
	v.x += sin(TIME * 11.0 + id.w * 200.0 - tail * 4.0) * 0.10 * tail;
#else
	float beat = TIME * 0.9 + id.w * 20.0;
	v.y += sin(beat - tail * 2.6) * 0.075 * tail * tail;
	v.y += COLOR.b * sin(beat * 0.5) * 0.05; // fins
#endif
#elif defined(JELLY)
	float beat = TIME * 1.6 + id.w * 50.0;
	float k = sin(beat);
	if (v.y > -0.05) v.xz *= 1.0 + k * 0.16 * (1.0 - v.y);
	else { v.x += sin(beat * 0.7 + v.y * 5.0) * 0.09 * -v.y; v.z += cos(beat * 0.6 + v.y * 4.3) * 0.09 * -v.y; }
	p.y += k * 0.3;
#endif
	vec3 w;
#if defined(PLANKTON)
	mat3 cam = mat3(INV_VIEW_MATRIX);
	w = p + (cam[0] * v.x + cam[1] * v.y) * s;
	n = cam[2];
#else
	w = p + b * v * s;
	n = b * n;
#endif
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	if (v_fade <= 0.001) discard;
	vec3 g = mix(glow_a, glow_b, smoothstep(0.35, 0.65, fract(v_rnd * 18.0 * 0.37 + floor(v_rnd * 18.0) * 0.21)));
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = n;
	ROUGHNESS = 0.35;
#if defined(FISH)
	float back = smoothstep(-0.06, 0.12, v_obj.y);
	ALBEDO = mix(vec3(0.55, 0.6, 0.62), vec3(0.05, 0.10, 0.15), back);
	METALLIC = 0.55 * (1.0 - back);
	float stripe = smoothstep(0.022, 0.006, abs(v_obj.y - 0.01)) * smoothstep(0.5, 0.2, abs(v_obj.z));
	EMISSION = g * glow * (stripe * 4.5 + COLOR.r * 1.2);
#elif defined(WHALE)
	float belly = smoothstep(0.02, -0.09, v_obj.y);
	ALBEDO = mix(vec3(0.035, 0.05, 0.07), vec3(0.35, 0.38, 0.4), belly * 0.7);
	// rows of lights along the flank, running toward the tail
	vec2 q = vec2(v_obj.z * 42.0, v_obj.y * 42.0 + sin(v_obj.z * 13.0) * 1.2);
	float row = smoothstep(1.4, 0.4, abs(q.y - 0.5));
	float d = smoothstep(0.36, 0.10, length(vec2(fract(q.x), clamp(q.y, 0.0, 1.0)) - 0.5)) * row;
	EMISSION = g * glow * (d * (0.5 + 0.5 * sin(TIME * 1.7 - v_obj.z * 16.0)) * 7.0 + COLOR.r * 0.1);
	ROUGHNESS = 0.5;
#elif defined(JELLY)
	float rim = pow(1.0 - abs(dot(n, normalize(VIEW))), 1.7);
	float ribs = 0.6 + 0.4 * cos(atan(v_obj.z, v_obj.x) * 12.0);
	float bell = step(-0.05, v_obj.y);
	ALBEDO = g * 0.2;
	EMISSION = g * glow * mix(0.35, rim * 1.3 + ribs * 0.13 + smoothstep(0.2, 0.0, length(v_obj.xz)) * 0.5, bell);
	ALPHA = clamp(mix(0.5 * (1.0 + v_obj.y * 0.4), 0.16 + rim * 0.75, bell), 0.0, 1.0);
#else
	float d = smoothstep(1.0, 0.0, length(UV * 2.0 - 1.0));
	ALBEDO = vec3(0.0);
	EMISSION = g * glow * d * d;
	ALPHA = d * d;
#endif
}
