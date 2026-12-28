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
		L = space_stars(star_basis * dir) + vec3(1.0, 0.97, 0.92) * smoothstep(1.0, 0.92, r) * limb * 2500.0;
	}
	// below the horizon: fade toward a dim ground / sea colour lit by the sky
	if (AT_CUBEMAP_PASS && dir.y < 0.0) {
		vec3 ground = tw_horizon_color * ground_darkening + tw_sky_irradiance * 0.05;
		L = mix(L, ground, smoothstep(0.0, -0.08, dir.y));
	}
	COLOR = L * intensity + revision * 0.0;
}
