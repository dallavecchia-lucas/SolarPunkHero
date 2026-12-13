// Floor surfaces, each made to read as what it does to your noise ring.
//   0 concrete — the plain deck: mid grey slabs, neutral
//   1 rubber  — dark ribbed matting: dampens
//   2 grate   — bright rusted grating over a dark void: amplifies
//   3 gravel  — loose speckled stone: amplifies
//   4 water   — dark, rippling, catching the light: amplifies most

shader_type spatial;
render_mode cull_disabled;

uniform int kind = 1;
uniform sampler2D grate_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D plate_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D deck_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float heat = 0.15;        // how much of the plant's glow comes up through a grate

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 col;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	if (kind == 0) {
		// the painted deck texture is very dark on its own: pull it toward a
		// flat mid grey so the floor reads, then score it into 3 m slabs
		vec3 t = texture(deck_tex, p / 4.5).rgb;
		col = mix(vec3(0.5, 0.5, 0.48), t * 1.5, 0.45);
		vec2 seam = abs(fract(p / 3.0) - 0.5);
		float edge = step(0.485, max(seam.x, seam.y));
		col *= 1.0 - edge * 0.35;
		col *= 0.92 + 0.12 * hash(floor(p / 3.0));
		rough = 0.92;
	} else if (kind == 1) {
		float rib = step(0.45, fract(p.x * 2.6 + p.y * 0.0));
		col = mix(vec3(0.05, 0.06, 0.055), vec3(0.12, 0.13, 0.12), rib);
		rough = 1.0;
	} else if (kind == 2) {
		vec3 g = texture(grate_tex, p / 1.4).rgb;
		// the rust pulled most of the way to steel: a grate is a bright,
		// busy floor, but it must not drown the cones painted over it
		float lum = dot(g, vec3(0.33));
		col = mix(vec3(lum) * vec3(1.0, 0.97, 0.92), g, 0.35) * 1.15;
		metal = 0.5;
		rough = 0.55;
		// the plant underneath, glowing up through the holes
		float holes = 1.0 - smoothstep(0.05, 0.25, lum);
		col *= 1.0 - holes * 0.6;
		emit = vec3(0.95, 0.32, 0.06) * holes * heat * (0.8 + 0.2 * sin(TIME * 1.3 + p.x * 0.4));
	} else if (kind == 3) {
		vec2 cell = floor(p * 6.0);
		float h = hash(cell);
		float h2 = hash(cell + 17.0);
		col = mix(vec3(0.2, 0.18, 0.15), vec3(0.55, 0.5, 0.43), h) * (0.75 + 0.35 * h2);
	} else {
		float r1 = sin(p.x * 2.3 + TIME * 1.4) * sin(p.y * 2.9 - TIME * 1.1);
		float r2 = sin((p.x + p.y) * 4.1 - TIME * 2.2);
		float hi = smoothstep(0.55, 0.95, r1 * 0.7 + r2 * 0.3);
		col = vec3(0.07, 0.13, 0.17) + vec3(0.14, 0.27, 0.32) * hi;
		emit = vec3(0.02, 0.05, 0.07) + vec3(0.04, 0.12, 0.16) * hi;
		rough = 0.1;
		metal = 0.4;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
