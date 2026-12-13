// The noise ring: how far you can be heard, painted round your feet.
//
// A hard ring at the audible radius, a ripple running out to it on every
// footfall, and a faint wash inside. When the radius drops inside the
// collider — a full creep — there is nothing to draw, which is the point.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_add, fog_disabled;

uniform float radius = 3.0;
uniform float half_size = 10.0;     // the quad's half extent, metres
uniform float pulse = 0.0;          // 0..1, the current footfall's ripple
uniform float fade = 1.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	float ring = 1.0 - smoothstep(0.0, 0.1, abs(r - radius));
	float rip = (1.0 - smoothstep(0.0, 0.08, abs(r - pulse * radius))) * (1.0 - pulse) * 0.55;
	float fill = (1.0 - step(radius, r)) * 0.05;
	// dashes round the ring, so it reads as sound rather than as a target
	float dash = 0.65 + 0.35 * step(0.5, fract(atan(p.y, p.x) * 3.82));
	float a = (ring * 0.85 * dash + rip + fill) * fade;
	ALBEDO = tint.rgb * a;
	ALPHA = a;
}
