// Whatever is burning at the bottom of the shaft.
//
// Two stacked discs of light far below the diver, never reached. The near one
// is the haze the light throws into the well, the far one is the source. It is
// the single thing that makes a shaft read as DEEP instead of as a tube with
// nothing at either end.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_add, fog_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform vec4 edge_color : source_color = vec4(0.75, 0.18, 0.06, 1.0);
uniform float strength = 1.0;

void fragment() {
	// a cylinder's side UV: x goes around, y along the (very short) height.
	// What matters is distance from the middle of the disc, which the cap UVs
	// give us directly.
	vec2 d = UV * 2.0 - 1.0;
	float r = clamp(length(d), 0.0, 1.0);

	float core = pow(1.0 - r, 2.4);
	float bloom = pow(1.0 - r, 0.7) * 0.45;
	// slow unsteady burn
	float flicker = 0.88 + 0.12 * sin(TIME * 2.3) * sin(TIME * 0.7 + r * 4.0);

	vec3 col = mix(edge_color.rgb, core_color.rgb, core);
	float a = (core + bloom) * strength * flicker;
	ALBEDO = col * a;
	ALPHA = a;
}
