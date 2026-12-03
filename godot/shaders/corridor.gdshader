// The hall's shell: deck, roof and the wall faces behind the galleries.
//
// One shader on four quads, with "scrolling" as a uniform — the shell is a
// single static mesh and only `scroll` advances. UVs are in METRES
// (u = lateral or height, v = depth), so every spacing below is a real
// distance and reads at the hall's 28 m width.
//
// The bay geometry supplies columns, galleries, trusses and lamps; this is
// only the surfaces they stand on.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled;

// 0 = deck, 1 = wall, 2 = roof
uniform int kind : hint_range(0, 2) = 0;

uniform vec4 base_color : source_color = vec4(0.38, 0.40, 0.43, 1.0);
uniform vec4 grid_color : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 strip_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec4 lamp_color : source_color = vec4(1.0, 0.84, 0.59, 1.0);

uniform float bright = 0.58;
uniform float scroll = 0.0;
uniform float tun_hw = 14.0;
uniform float aisle = 6.0;
uniform float rung_gap = 2.5;
uniform float bay_len = 12.0;
uniform float grid_boost = 0.0;

// Poly Haven (CC0), tiled in metres. The shell is unshaded, so only the
// diffuse is any use here — it carries grain and colour variation that no
// amount of value noise was going to fake.
// filter_nearest keeps the texels hard the way the console had them; the
// mipmaps are the one concession, because a 28 m deck without them shimmers
// into noise at this resolution.
uniform sampler2D deck_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D wall_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float deck_tile = 4.5;    // metres per tile
uniform float wall_tile = 6.0;

float line_mask(float x, float w) {
	float e = fwidth(x);
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + e, abs(x));
}

float repeat_dist(float v, float gap) {
	return abs(fract(v / gap + 0.5) - 0.5) * gap;
}

// cheap value noise, for grime and damp patches
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y + scroll);
	vec3 col = base_color.rgb * bright;
	vec3 glow = vec3(0.0);

	if (kind == 0) {
		// ---- deck: concrete, painted aisle, and a rail road off to one side
		// mixed toward flat rather than multiplied straight: the worn patches
		// in this map are near-black, and at full strength the deck turned
		// into an oil slick
		vec3 grain = texture(deck_tex, p / deck_tile).rgb;
		col *= mix(vec3(1.0), grain * 2.4, 0.68);
		// large-scale blotching, so the tiling does not read as a repeat
		col *= 0.88 + noise(p * 0.07) * 0.3;

		// plate seams
		float seams = max(line_mask(repeat_dist(p.y, rung_gap), 0.05),
			line_mask(repeat_dist(p.x, 4.0), 0.05));
		col *= 1.0 - seams * 0.35;

		// the painted aisle the runner keeps to
		float lane = max(line_mask(abs(p.x) - aisle, 0.16),
			line_mask(abs(p.x) - aisle * 0.5, 0.06) * 0.35);
		glow += grid_color.rgb * lane * (0.75 + grid_boost * 0.8);

		// rail road: two rails and sleepers, well off the aisle
		float rails = max(line_mask(p.x + 9.4, 0.12), line_mask(p.x + 10.9, 0.12));
		float sleeper = line_mask(repeat_dist(p.y, 1.4), 0.3)
			* (1.0 - smoothstep(0.0, 1.2, abs(abs(p.x + 10.15) - 0.9)));
		col = mix(col, vec3(0.16, 0.14, 0.13), sleeper * 0.8);
		glow += vec3(0.45, 0.47, 0.5) * rails * 0.5;

		// a damp sheen in the hollows
		float wet = smoothstep(0.62, 0.95, noise(p * 0.16));
		col = mix(col, col * 0.55 + vec3(0.05, 0.06, 0.08), wet * 0.7);
	} else if (kind == 1) {
		// ---- wall: factory plate, courses and ribs, mostly in shadow
		vec3 plate = texture(wall_tex, vec2(p.y, p.x) / wall_tile).rgb;
		float course = line_mask(repeat_dist(p.x, 3.0), 0.06);
		float rib = line_mask(repeat_dist(p.y, bay_len * 0.5), 0.12);
		col *= plate * 2.0;
		col *= 1.0 - course * 0.3;
		col = mix(col, col * 1.25, rib * 0.5);
		// the wall darkens toward the roof, where no light reaches
		col *= mix(1.0, 0.45, clamp(p.x / 16.0, 0.0, 1.0));
	} else {
		// ---- roof: dark, since the trusses and glazing are real geometry
		col *= 0.35 + noise(p * 0.5) * 0.2;
	}

	ALBEDO = col + glow;
}
