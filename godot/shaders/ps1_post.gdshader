// The console's framebuffer, after the fact.
//
// The PS1 composited at 15-bit colour — 32 levels per channel — and leaned on
// an ordered dither to hide the banding that caused. Gradients came out as
// that unmistakable crosshatch rather than smooth ramps.
//
// The textures are already quantised on disk, but everything else in frame
// isn't: the lit bay geometry, the fog, the light shafts, the character. This
// pass puts all of it on the same footing. It runs under the HUD layer, so
// text stays clean.

shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float levels = 32.0;      // 5 bits per channel
uniform float dither = 1.0;       // strength, 0 disables

// 4x4 Bayer, the same matrix the hardware used
const float BAYER[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;

	// one dither cell per GAME pixel, not per screen pixel — the viewport is
	// 320x180 and gets upscaled after this, so the pattern stays chunky
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	float threshold = (BAYER[cell.y * 4 + cell.x] / 16.0 - 0.5) * dither;

	col = floor(col * levels + threshold) / levels;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
