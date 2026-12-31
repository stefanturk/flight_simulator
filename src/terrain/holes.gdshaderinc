// Is a point inside a tunnel? The same arch as Skyway.roof(). Set by PlanetTerrain.cut().
uniform int hole_count = 0;
uniform vec3 hole_a[8];
uniform vec3 hole_b[8];
bool in_hole(vec3 p, vec3 up, float room, float ends, float low) { // room, ends: how far past the walls and past the ends still counts (m)
	for (int i = 0; i < hole_count; i++) {
		vec3 ab = hole_b[i] - hole_a[i];
		float long_ = max(length(ab), 1.0);
		float t = dot(p - hole_a[i], ab) / long_;
		if (t < -ends || t > long_ + 1.0 + ends) continue;
		vec3 d = p - hole_a[i] - ab * (t / long_);
		float x = max(abs(dot(d, normalize(cross(ab, up)))) - 1.0 - room, 0.0);
		float y = dot(d, up);
		if (x < 13.0 && y > low && y < 7.0 + 9.0 * sqrt(max(1.0 - x * x / 169.0, 0.0))) return true;
	}
	return false;
}
