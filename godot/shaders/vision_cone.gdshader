// A sentinel's field of view, drawn as a volume of light in the air.
//
// The cone is the whole stealth mechanic made visible, so it has to be read
// instantly at 320x180: bright at the edges where it cuts the air, fading out
// along its length, with scan bands crawling away from the eye. Colour carries
// the state — calm, noticing you, locked on.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_add, fog_disabled;

uniform vec4 calm_color : source_color = vec4(0.42, 0.85, 1.0, 1.0);
uniform vec4 alert_color : source_color = vec4(1.0, 0.30, 0.22, 1.0);
uniform float alert = 0.0;          // 0 unaware .. 1 spotted
uniform float length_m = 13.0;
uniform float fade = 0.30;          // overall strength
// world heights the volume is cut off outside of: a watcher on a deck in a pipe
// sees only that pipe, so its light stops where the pipe does
uniform vec2 y_clip = vec2(-100000.0, 100000.0);

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < y_clip.x || world_y > y_clip.y) {
		discard;
	}
	// UV.y runs 0 at the apex to 1 at the mouth on a Godot cylinder/cone
	float along = clamp(UV.y, 0.0, 1.0);

	// The player meets this cone mouth-first, so it has to be solid where they
	// run into it and soften only at the very lip; fading it from the eye
	// outward (the intuitive way round) makes it invisible from the front.
	float depth_fade = mix(0.55, 1.0, smoothstep(0.0, 0.45, along))
		* (1.0 - smoothstep(0.88, 1.0, along));

	// the silhouette edge catches the light, the middle is nearly empty
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);

	// scan bands crawling outward from the eye
	float scan = 0.5 + 0.5 * sin(along * 26.0 - TIME * 5.0);

	vec3 col = mix(calm_color.rgb, alert_color.rgb, alert);
	float pulse = mix(1.0, 1.25 + 0.25 * sin(TIME * 14.0), alert);

	float a = (0.30 + rim * 0.55 + scan * 0.16) * depth_fade * fade * pulse;
	ALBEDO = col * a;
	ALPHA = a;
}
