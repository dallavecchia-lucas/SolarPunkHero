// An intersection exit, seen from inside the cube: a lit frame around a dark
// mouth tinted with the variant waiting down that tube. The frame pulses once
// the player's aim locks onto it — the 3D stand-in for the canvas build's
// trompe-l'œil exit tubes.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;

uniform vec4 sig_color : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 dark_color : source_color = vec4(0.05, 0.05, 0.07, 1.0);
uniform float locked = 0.0;   // 0..1
uniform float frame_w = 0.06; // frame thickness in UV space

void fragment() {
	vec2 d = abs(UV - vec2(0.5)) * 2.0;   // 0 at centre, 1 at the edge
	float edge = max(d.x, d.y);

	float frame = smoothstep(1.0 - frame_w * 2.0, 1.0 - frame_w, edge);
	// the mouth glows faintly toward its rim so the tube reads as deep
	float throat = smoothstep(0.1, 1.0, edge) * 0.35;

	float pulse = 0.65 + 0.35 * sin(TIME * 6.0);
	float lit = mix(0.55, pulse, locked);

	vec3 col = mix(dark_color.rgb, sig_color.rgb * 0.5, throat);
	col = mix(col, sig_color.rgb * (0.8 + lit), frame);

	ALBEDO = col;
}
