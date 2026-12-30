shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_always;
// The rings of a neighbour world. They write their depth, so that the air lies in front of them too.
#include "res://src/sky/ring.gdshaderinc"
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0); // seen from the planet, in the rings' own space
uniform float sunlight = 11.0;
uniform vec3 tint : source_color = vec3(0.8, 0.72, 0.6);
varying vec3 v_p;
void vertex() { v_p = VERTEX; }
void fragment() {
	float d = ring_density(length(v_p.xz));
	if (d < 0.03) discard;
	float along = dot(v_p, sun_dir);
	float shade = along < 0.0 ? smoothstep(0.94, 1.04, length(v_p - sun_dir * along)) : 1.0; // the planet's shadow
	ALBEDO = tint * (0.55 + 0.45 * ring_line(length(v_p.xz) * 23.0)) * (0.35 + 0.65 * sqrt(abs(sun_dir.y))) * sunlight / PI * mix(0.015, 1.0, shade);
	ALPHA = d * 0.92;
}
