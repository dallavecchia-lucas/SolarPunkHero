// The vision cone's footprint on the floor.
//
// From inside a corridor the volumetric cone is mostly sky: its mouth is wider
// than the hallway, so you are already in it before you can see its shape.
// This wedge on the deck is what the player actually reads and steers around —
// it shows exactly where the sentinel is looking, in the one plane the runner
// can move in.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_add, fog_disabled;

uniform vec4 calm_color : source_color = vec4(0.42, 0.85, 1.0, 1.0);
uniform vec4 alert_color : source_color = vec4(1.0, 0.30, 0.22, 1.0);
uniform float alert = 0.0;

void fragment() {
	// UV.x: 0 at the left edge, 1 at the right. UV.y: 0 at the eye, 1 at reach.
	float across = abs(UV.x - 0.5) * 2.0;
	float along = clamp(UV.y, 0.0, 1.0);

	// hard bright rails down the two edges — the line you must not cross
	float edge = smoothstep(0.78, 0.99, across);
	// a wash inside, so the covered floor is obviously covered
	float fill = (1.0 - smoothstep(0.0, 1.0, across)) * 0.30;
	// bands sweeping out from the sentinel
	float scan = (0.5 + 0.5 * sin(along * 18.0 - TIME * 4.0)) * 0.16;

	float reach_fade = 1.0 - smoothstep(0.75, 1.0, along);
	float near_fade = smoothstep(0.0, 0.08, along);

	vec3 col = mix(calm_color.rgb, alert_color.rgb, alert);
	float pulse = mix(1.0, 1.3 + 0.3 * sin(TIME * 14.0), alert);

	float a = (edge * 1.15 + fill + scan) * reach_fade * near_fade * pulse;
	ALBEDO = col * a;
	ALPHA = a;
}
