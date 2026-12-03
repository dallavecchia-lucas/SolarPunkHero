// Corridor surface — floor lane grid, wall lamp fixtures, ceiling light strip.
//
// The canvas build painted all of this per-frame in 2D. Here it is one shader
// on four quads, and "scrolling" is a uniform: the corridor is a single static
// mesh and only `scroll` advances, so there is no chunk streaming or object
// recycling at all. UVs are in METRES (u = lateral, v = depth), which is what
// lets the HTML spacing constants drop straight in.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled;

// 0 = floor, 1 = wall, 2 = ceiling
uniform int kind : hint_range(0, 2) = 0;

uniform vec4 base_color : source_color = vec4(0.38, 0.40, 0.43, 1.0);
uniform vec4 grid_color : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 strip_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec4 lamp_color : source_color = vec4(1.0, 0.84, 0.59, 1.0);

uniform float bright = 0.58;      // per-surface shading multiplier
uniform float scroll = 0.0;       // metres travelled — the whole illusion
uniform float lane_w = 0.58;
uniform float tun_hw = 2.9;
uniform float rung_gap = 1.15;
uniform float lamp_gap = 2.9;
uniform float lamp_height = 1.6;  // wall-lamp centre, metres above the floor
uniform float grid_boost = 0.0;   // 0..1, brightens the grid while boosting

// A crisp line at x == 0, roughly `w` metres wide but never thinner than one
// pixel — fwidth keeps distant lines from dropping out and shimmering.
float line_mask(float x, float w) {
	float e = fwidth(x);
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + e, abs(x));
}

// Distance to the nearest repetition of `gap`, for the floor rungs and lamps.
float repeat_dist(float v, float gap) {
	return abs(fract(v / gap + 0.5) - 0.5) * gap;
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y + scroll);
	vec3 col = base_color.rgb * bright;
	vec3 glow = vec3(0.0);

	if (kind == 0) {
		// ---- floor: four lane lines + the two wall joints, crossed by rungs --
		float lanes = 0.0;
		lanes = max(lanes, line_mask(p.x - lane_w * -1.5, 0.035));
		lanes = max(lanes, line_mask(p.x - lane_w * -0.5, 0.035));
		lanes = max(lanes, line_mask(p.x - lane_w * 0.5, 0.035));
		lanes = max(lanes, line_mask(p.x - lane_w * 1.5, 0.035));
		lanes = max(lanes, line_mask(abs(p.x) - tun_hw, 0.05));
		float rungs = line_mask(repeat_dist(p.y, rung_gap), 0.03);
		float g = max(lanes, rungs * 0.75);
		glow += grid_color.rgb * g * (0.85 + grid_boost * 0.9);
	} else if (kind == 1) {
		// ---- wall: lamp housings laid lengthwise, with a soft light pool -----
		float along = repeat_dist(p.y, lamp_gap);
		float housing = 1.0 - smoothstep(0.42, 0.48, along);
		float band = 1.0 - smoothstep(0.05, 0.08, abs(p.x - lamp_height));
		float core = housing * band;
		float pool = (1.0 - smoothstep(0.0, 1.5, along)) * (1.0 - smoothstep(0.0, 1.1, abs(p.x - lamp_height)));
		col = mix(col, col * 1.35, pool * 0.6);
		glow += lamp_color.rgb * core;
	} else {
		// ---- ceiling: the single long light strip down the middle -----------
		float strip = 1.0 - smoothstep(0.16, 0.22, abs(p.x));
		float spill = 1.0 - smoothstep(0.2, 1.4, abs(p.x));
		col = mix(col, col * 1.2, spill * 0.5);
		glow += strip_color.rgb * strip;
	}

	ALBEDO = col + glow;
}
