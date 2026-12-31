// Tidewater sky: physically based atmosphere (Hillaire LUTs), sun disk, moon, stars and
// volumetric clouds. Used by TidewaterSky as the Environment's sky material. Every input is a
// Tidewater global uniform (tw_*), written by TidewaterSky each frame.
//
// The radiance pass (reflections and ambient light of every PBR material) leaves the sun disk out
// (its light comes from the DirectionalLight3D) and keeps the stars faint.
shader_type sky;
render_mode use_debanding;

#include "res://addons/tidewater/shaders/include/tidewater_sky.gdshaderinc"

// Bumped by TidewaterSky when the sky changed, so the radiance map is rebuilt.
uniform float revision = 0.0;
// Overall brightness multiplier (keep 1 for physically consistent lighting).
uniform float intensity = 1.0;
// Colour of the "ground" below the horizon (seen only without an ocean), as a fraction of the
// horizon radiance.
uniform float ground_darkening = 0.35;
// world to planet rotation, so the stars stay still while the ship flies around (local change)
uniform mat3 star_basis = mat3(1.0);

// local change: gas between the stars, northern lights and falling stars, different over every world
uniform vec3 gas_a : source_color = vec3(0.25, 0.35, 0.8);
uniform vec3 gas_b : source_color = vec3(0.8, 0.3, 0.45);
uniform float gas_amount = 0.6;
uniform float gas_seed = 0.0;
uniform float aurora = 0.0; // 0 by day
uniform vec3 aurora_low : source_color = vec3(0.1, 1.0, 0.45);
uniform vec3 aurora_high : source_color = vec3(0.5, 0.15, 0.9);
uniform vec2 aurora_at = vec2(0.0); // how far you have flown, in heights of the lights
uniform float falling = 0.0;

float sky_noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(tw_hash13(i), tw_hash13(i + vec3(1, 0, 0)), f.x), mix(tw_hash13(i + vec3(0, 1, 0)), tw_hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(tw_hash13(i + vec3(0, 0, 1)), tw_hash13(i + vec3(1, 0, 1)), f.x), mix(tw_hash13(i + vec3(0, 1, 1)), tw_hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float sky_fbm(vec3 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * sky_noise(p); p = p * 2.1 + 7.3; a *= 0.5; }
	return s;
}
vec3 nebula(vec3 d) {
	vec3 p = d * 2.2 + gas_seed;
	float warp = sky_fbm(p + 4.0);
	float a = smoothstep(0.48, 0.80, sky_fbm(p + warp * 1.4));
	float b = smoothstep(0.50, 0.82, sky_fbm(p * 1.3 + 9.0 - warp));
	float dark = smoothstep(0.42, 0.66, sky_fbm(p * 2.4 + 21.0)); // lanes of dust
	return (gas_a * a + gas_b * b * 0.8 + vec3(0.9, 0.8, 0.8) * a * b * 0.8) * (1.0 - dark * 0.7) * 0.055 * gas_amount;
}
vec3 northern_lights(vec3 d) {
	if (d.y < 0.03) return vec3(0.0);
	vec3 sum = vec3(0.0);
	float jit = tw_hash13(vec3(d.xy * 900.0, d.z * 700.0));
	for (int i = 0; i < 10; i++) {
		float h = (float(i) + jit) / 10.0;
		vec2 q = d.xz / (d.y + 0.12) * (1.0 + h * 0.55) + aurora_at;
		float t = TIME * 0.018;
		float fold = sky_noise(vec3(q * 0.7, t)) * 3.0 + sky_noise(vec3(q * 2.1, t * 2.0 + 5.0));
		float line = pow(1.0 - abs(sin(q.x * 0.9 + fold * 1.6)), 9.0);
		float rays = 0.55 + 0.45 * sky_noise(vec3(q * 9.0, TIME * 0.25));
		sum += mix(aurora_low, aurora_high, smoothstep(0.1, 0.9, h)) * line * rays * exp(-h * 2.2);
	}
	return sum * 0.045 * smoothstep(0.03, 0.22, d.y);
}
vec3 falling_star(vec3 d) {
	float slot = floor(TIME / 5.0), t = fract(TIME / 5.0) * 5.0;
	if (t > 0.9) return vec3(0.0);
	vec3 a = normalize(vec3(tw_hash13(vec3(slot, 1.0, 2.0)) - 0.5, 0.18 + 0.4 * tw_hash13(vec3(slot, 3.0, 4.0)), tw_hash13(vec3(slot, 5.0, 6.0)) - 0.5));
	vec3 way = normalize(cross(a, vec3(tw_hash13(vec3(slot, 7.0, 8.0)) - 0.5, 1.0, 0.3)));
	vec3 r = d - a;
	float along = dot(r, way) - t * 0.42;
	float off = length(r - way * dot(r, way));
	float tail = smoothstep(-0.16, 0.0, along) * step(along, 0.0);
	return vec3(0.8, 0.9, 1.0) * tail * tail * exp(-off * off * 900000.0) * sin(t / 0.9 * PI) * 0.8 * step(0.0, dot(d, a));
}

vec3 space_stars(vec3 d) {
	vec3 a = abs(d);
	bool x = a.x > a.y && a.x > a.z;
	bool y = a.y > a.z;
	float face = x ? sign(d.x) + 2.0 : (y ? sign(d.y) + 5.0 : sign(d.z) + 8.0);
	vec2 uv = (x ? d.yz / a.x : (y ? d.xz / a.y : d.xy / a.z)) * 220.0;
	vec3 cell = vec3(floor(uv), face);
	float bx = dot(d, normalize(vec3(0.3, 0.2, 1.0))) * 3.5;
	float band = exp(-bx * bx);
	float has = step(tw_hash13(cell), 0.035 + band * 0.09);
	vec2 o = fract(uv) - 0.5 - (vec2(tw_hash13(cell + 3.1), tw_hash13(cell + 5.7)) - 0.5) * 0.6;
	float flux = min(pow(max(tw_hash13(cell + 7.7), 1e-3), -1.1), 60.0);
	vec3 col = mix(vec3(1.0, 0.75, 0.55), vec3(0.65, 0.8, 1.0), tw_hash13(cell + 17.0));
	return col * has * flux * exp(-dot(o, o) * 90.0) * 0.05 + vec3(0.5, 0.55, 0.75) * band * band * 0.004;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 L;
	if (AT_CUBEMAP_PASS) {
		L = tw_sky_reflection_radiance(dir);
	} else {
		// empty space: AirEffect draws the air and clouds over it
		float r = acos(clamp(dot(dir, tw_true_sun_direction), -1.0, 1.0)) / TW_SUN_ANGULAR_RADIUS;
		float limb = 1.0 - 0.6 * (1.0 - sqrt(max(1.0 - r * r, 0.0)));
		L = space_stars(star_basis * dir) + nebula(star_basis * dir);
		if (aurora > 0.0) L += northern_lights(dir) * aurora;
		if (falling > 0.0) L += falling_star(dir) * falling;
		L += vec3(1.0, 0.97, 0.92) * smoothstep(1.0, 0.92, r) * limb * 2500.0;
	}
	// below the horizon: fade toward a dim ground / sea colour lit by the sky
	if (AT_CUBEMAP_PASS && dir.y < 0.0) {
		vec3 ground = tw_horizon_color * ground_darkening + tw_sky_irradiance * 0.05;
		L = mix(L, ground, smoothstep(0.0, -0.08, dir.y));
	}
	COLOR = L * intensity + revision * 0.0;
}
