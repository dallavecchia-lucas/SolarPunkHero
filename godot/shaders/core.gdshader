// The factory core: the thing you came for. Banded light crawling up a drum.
shader_type spatial;
render_mode unshaded;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float band = 0.5 + 0.5 * sin(lpos.y * 2.6 - TIME * 2.4);
	float ang = atan(lpos.x, lpos.z);
	float rib = step(0.82, fract(ang * 14.0 / 6.2831853));
	float ring = step(0.9, fract(lpos.y * 0.7));
	vec3 base = vec3(0.04, 0.1, 0.09);
	vec3 glow = vec3(0.3, 1.0, 0.75);
	ALBEDO = base + glow * (0.3 * band + 0.35 * rib + 0.4 * ring);
}
