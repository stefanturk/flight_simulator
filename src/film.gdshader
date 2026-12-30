shader_type canvas_item;
// The last touch on the picture, under the display: warm light and blue shade, lens fringing, a sun flare,
// speed blur at the edges, shock waves, a vignette, and fine grain.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 sun = vec3(0.5, 0.5, 0.0); // place on screen, strength
uniform vec3 sun_color = vec3(1.0, 0.9, 0.75);
uniform float rush = 0.0; // 0 to 1, how much the edges streak
uniform float wet = 0.0;
uniform vec4 waves[4]; // place, radius, strength
uniform float aspect = 1.7778;
uniform vec3 mood_shade = vec3(0.95, 1.0, 1.075); // every world has its own light, see mood() in film.gd
uniform vec3 mood_light = vec3(1.035, 1.005, 0.955);
uniform float mood_rich = 1.0;
uniform float mood_curve = 0.30;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(c, c);
	for (int i = 0; i < 4; i++) {
		if (waves[i].w <= 0.0) continue;
		vec2 d = (uv - waves[i].xy) * vec2(aspect, 1.0);
		float l = length(d);
		float ring = (l - waves[i].z) / (0.018 + waves[i].z * 0.16);
		uv -= d / max(l, 1e-3) * exp(-ring * ring) * waves[i].w / vec2(aspect, 1.0);
	}
	vec2 out_way = uv - 0.5;
	float fringe = r2 * 0.0026;
	vec3 col;
	float reach = rush * smoothstep(0.10, 0.85, r2) * 0.055;
	if (reach > 0.0015) { // only where it can be seen
		float j = hash(FRAGCOORD.xy + fract(TIME) * 61.0);
		col = vec3(0.0);
		for (int i = 0; i < 5; i++) {
			vec2 q = uv - out_way * reach * (float(i) + j) / 5.0;
			col += vec3(textureLod(screen, q - out_way * fringe, 0.0).r, textureLod(screen, q, 0.0).g, textureLod(screen, q + out_way * fringe, 0.0).b);
		}
		col /= 5.0;
	} else col = vec3(textureLod(screen, uv - out_way * fringe, 0.0).r, textureLod(screen, uv, 0.0).g, textureLod(screen, uv + out_way * fringe, 0.0).b);

	// light: a gentle S curve, blue in the shade, warm in the light, and nothing burns out to flat white
	float l = lum(col);
	col = mix(col, col * col * (3.0 - 2.0 * col), mood_curve);
	col = mix(vec3(lum(col)), col, (1.10 - 0.10 * l) * mood_rich);
	col *= mix(mood_shade, mood_light, smoothstep(0.12, 0.75, l));
	col += vec3(0.0, 0.004, 0.011) * (1.0 - smoothstep(0.0, 0.25, l));
	col = min(col, vec3(0.80) + 0.19 * (1.0 - exp(-max(col - 0.80, 0.0) * 5.3)));

	if (sun.z > 0.001 && wet < 0.5) {
		// only as strong as the sun really shows between clouds and hills
		float seen = 0.0;
		for (int i = 0; i < 5; i++) {
			vec2 o = vec2(float(i % 3) - 1.0, float(i / 2) - 1.0) * 0.006;
			seen += smoothstep(0.86, 0.99, lum(textureLod(screen, clamp(sun.xy + o, 0.0, 1.0), 0.0).rgb)) * 0.2;
		}
		float k = seen * sun.z;
		vec2 s = (sun.xy - 0.5) * vec2(aspect, 1.0);
		vec2 d = c - s;
		vec3 f = sun_color * (0.16 / (1.0 + dot(d, d) * 26.0) + 0.24 * exp(-abs(d.y) * 130.0) * exp(-abs(d.x) * 2.1));
		for (int i = 0; i < 5; i++) {
			float at = float[](-0.45, -0.85, 0.42, -1.35, -0.2)[i];
			float size = float[](0.05, 0.11, 0.035, 0.20, 0.022)[i];
			float q = length(c - s * at) / size;
			vec3 tint = vec3[](vec3(0.5, 0.9, 1.0), vec3(1.0, 0.6, 0.35), vec3(0.6, 1.0, 0.6), vec3(0.45, 0.55, 1.0), vec3(1.0, 0.8, 0.5))[i];
			f += tint * (smoothstep(1.0, 0.86, q) * 0.030 + exp(-pow((q - 0.94) * 16.0, 2.0)) * 0.025);
		}
		col += f * k * (1.0 - col * 0.75);
	}
	col *= 1.0 - smoothstep(0.30, 1.25, r2) * 0.42;
	col += (hash(FRAGCOORD.xy + fract(TIME * 1.37) * 91.0) - 0.5) * 0.020 * (1.0 - l * 0.6);
	COLOR = vec4(col, 1.0);
}
