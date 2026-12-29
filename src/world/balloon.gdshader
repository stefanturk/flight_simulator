shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// A hot air balloon: sewn cloth in one of four patterns, lit from inside by its burner at night.
instance uniform vec4 one : source_color = vec4(0.8, 0.1, 0.1, 1.0);
instance uniform vec4 two : source_color = vec4(0.9, 0.8, 0.5, 1.0);
instance uniform float kind = 0.0;
instance uniform float own = 0.0;
uniform float night = 0.0;
varying float v_basket;
void vertex() { v_basket = COLOR.r; }
void fragment() {
	float a = UV.x * 24.0, v = UV.y;
	float px = fwidth(a) + 1e-4;
	float gore = abs(fract(a) - 0.5) * 2.0;
	float pick;
	if (kind < 0.5) pick = step(0.5, fract(a * 0.5)); // stripes
	else if (kind < 1.5) pick = step(0.5, fract(v * 4.0 + 0.1)); // bands
	else if (kind < 2.5) pick = step(0.5, fract(floor(a) / 8.0 + v * 2.4)); // a spiral
	else pick = mod(floor(a * 0.5) + floor(v * 9.0), 2.0); // checks
	vec3 col = mix(one.rgb, two.rgb, pick);
	if (v > 0.93) col = two.rgb;
	if (v < 0.09) col = one.rgb * 0.3;
	float seam = smoothstep(0.90 - px, 0.97, gore) * clamp(0.5 / px, 0.0, 1.0);
	col *= 1.0 - 0.30 * seam;
	col *= 0.92 + 0.08 * sin(v * 210.0) * clamp(0.02 / (fwidth(v) + 1e-4) - 0.5, 0.0, 1.0);
	float burn = smoothstep(0.55, 0.8, sin(TIME * (0.5 + own * 0.3) + own * 40.0)) * (0.85 + 0.15 * sin(TIME * 23.0));
	vec3 glow = (col * 0.75 + vec3(0.25, 0.12, 0.03)) * (0.10 + 1.5 * burn) * mix(1.25, 0.22, smoothstep(0.0, 0.95, v)) * night;
	glow += col * burn * 0.10;
	if (v_basket > 0.5) {
		float weave = 0.6 + 0.4 * sin(UV.x * 50.0) * sin(UV.y * 50.0);
		col = vec3(0.22, 0.12, 0.05) * weave;
		glow = vec3(1.0, 0.5, 0.15) * burn * night * 0.3;
	}
	ALBEDO = col;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = v_basket > 0.5 ? vec3(0.0) : col * 0.35;
	EMISSION = glow;
}
