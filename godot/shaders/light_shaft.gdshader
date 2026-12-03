// Daylight coming down through the roof glazing.
//
// A leaning quad per shaft, brightest where it leaves the glass and gone
// before it reaches the deck. Cheap, and at this resolution it does the same
// job as volumetric scattering.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_add, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform float strength = 0.52;

void fragment() {
	// UV.y: 0 at the glazing, 1 at the floor. UV.x across the beam.
	float down = clamp(UV.y, 0.0, 1.0);
	float across = abs(UV.x - 0.5) * 2.0;

	float falloff = pow(1.0 - down, 1.25);          // dies out before the deck
	float body = 1.0 - smoothstep(0.25, 1.0, across); // soft edges
	float dust = 0.9 + 0.1 * sin(down * 30.0 + TIME * 0.6);

	float a = falloff * body * dust * strength;
	ALBEDO = tint.rgb * a;
	ALPHA = a;
}
