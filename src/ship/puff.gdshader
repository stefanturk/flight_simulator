shader_type spatial;
render_mode cull_disabled, depth_draw_always, blend_mix, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// Smoke, fire, and water mist. Ragged edges come from noise that eats into each puff as it ages.
// COLOR.rgb = smoke color, COLOR.a = thickness, fire = how hot a young puff glows.
uniform float fire = 0.0;
uniform float ragged = 1.0;
uniform float cool = 1.5; // how fast fire turns to smoke
varying float v_age;
varying float v_seed;

float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.03 + 3.1) * 0.27 + vn(p * 4.1 + 7.7) * 0.15 + vn(p * 8.3) * 0.08; }

void vertex() {
	mat4 bill = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x;
	bill = bill * mat4(vec4(cos(a), -sin(a), 0, 0), vec4(sin(a), cos(a), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	bill = bill * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * bill;
	v_age = INSTANCE_CUSTOM.y;
	v_seed = float(INSTANCE_ID) * 3.71;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float n = fbm(c * 1.9 + v_seed + vec2(0.0, v_age * 1.5));
	float body = 1.0 - smoothstep(0.15, 1.0, r + (n - 0.5) * 1.5 * ragged);
	float a = body * COLOR.a;
	if (a < 0.004) discard;
	float up = -c.y * 0.5 + 0.5;
	vec3 col = COLOR.rgb;
	// lit from above, darker underneath and in the folds
	ALBEDO = col * mix(0.55, 1.15, n);
	NORMAL = normalize(vec3(c * 0.7, 0.75));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (fire > 0.0) {
		float heat = clamp((n * 1.7 + body * 0.5 - 0.35) - v_age * cool, 0.0, 1.0);
		vec3 hot = vec3(1.0, 0.16, 0.015) * heat * 2.2 + vec3(1.0, 0.55, 0.12) * pow(heat, 3.0) * 4.0;
		EMISSION = hot * fire;
		a = min(a * (1.0 + heat), 1.0);
	}
	// Over land the smoke blends as usual and softens where it meets the ground. Over the sky it is made of solid
	// shreds with slightly grainy edges, because the air is painted later onto everything that has no depth.
	float behind = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (behind > FRAGCOORD.z) discard;
	if (behind <= 0.0) {
		float speck = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588 * mod(floor(TIME * 60.0), 64.0), vec2(0.06711056, 0.00583715))));
		float shred = vn(c * 5.0 + v_seed * 1.7) * 0.55 + vn(c * 11.0 - v_seed) * 0.45;
		if (a <= clamp(0.5 + (shred - 0.5) * 1.5 + (speck - 0.5) * 0.3, 0.02, 0.98)) discard;
		ALPHA = 1.0;
		DEPTH = FRAGCOORD.z;
	} else {
		vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, behind, 1.0);
		ALPHA = a * clamp((VERTEX.z - q.z / q.w) * 0.35, 0.0, 1.0);
		DEPTH = behind;
	}
}
