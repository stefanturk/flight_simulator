shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_always;
// The rings of a neighbour world. Solid, thin places only darker: air.glsl takes anything see-through in the sky for
// smoke in front of the clouds, so see-through rings would hang before them.
#include "res://src/sky/ring.gdshaderinc"
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0); // seen from the planet, in the rings' own space
uniform float sunlight = 11.0;
uniform vec3 tint : source_color = vec3(0.8, 0.72, 0.6);
varying vec3 v_p;
void vertex() { v_p = VERTEX; }
void fragment() {
	float d = ring_density(length(v_p.xz));
	if (d < 0.14) discard;
	float along = dot(v_p, sun_dir);
	float shade = along < 0.0 ? smoothstep(0.80, 1.06, length(v_p - sun_dir * along)) : 1.0; // the planet's shadow
	ALBEDO = tint * (0.55 + 0.45 * ring_line(length(v_p.xz) * 23.0)) * (0.35 + 0.65 * sqrt(abs(sun_dir.y))) * sunlight / PI * mix(0.10, 1.0, shade) * smoothstep(0.05, 0.75, d);
}
