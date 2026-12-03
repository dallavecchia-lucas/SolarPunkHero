// The vertical shaft wall — a round tube with conduits running its length.
//
// Same trick as the corridor: one static mesh, one scrolling uniform. UV.x is
// the angle around the tube (0..1), UV.y is depth along its axis in metres,
// so the pipe table from the canvas build transfers directly.

shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, specular_disabled;

uniform vec4 base_color : source_color = vec4(0.38, 0.40, 0.43, 1.0);
uniform vec4 warm_color : source_color = vec4(0.72, 0.52, 0.34, 1.0);
uniform vec4 cool_color : source_color = vec4(0.55, 0.62, 0.70, 1.0);
uniform vec4 sig_color : source_color = vec4(1.0, 0.82, 0.29, 1.0);

uniform float bright = 0.52;
uniform float scroll = 0.0;
uniform float ring_gap = 6.5;     // structural ring every balcony level
uniform sampler2D wall_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float wall_tile = 5.0;
uniform float circumference = 88.0;

uniform float v_scale = 140.0;   // mesh height, so UV.y becomes metres

// Conduits, as angle fractions: warm supply lines and cool data/coolant runs,
// matching SHAFT_PIPES in the canvas build.
const int PIPE_COUNT = 6;
const float PIPE_ANG[6] = float[](0.06, 0.21, 0.37, 0.54, 0.71, 0.88);
const float PIPE_W[6] = float[](0.009, 0.005, 0.011, 0.006, 0.010, 0.005);
const float PIPE_WARM[6] = float[](1.0, 0.0, 1.0, 0.0, 1.0, 0.0);

float ang_dist(float a, float b) {
	float d = abs(fract(a - b + 0.5) - 0.5);
	return d;
}

void fragment() {
	float u = UV.x;
	float v = UV.y * v_scale + scroll;
	vec3 col = base_color.rgb * bright;
	// corrugated plate, wrapped around the tube (Poly Haven, CC0). Mixed
	// toward flat rather than multiplied straight, or the tube goes black and
	// takes the balconies with it.
	vec3 plate = texture(wall_tex, vec2(u * circumference, v) / wall_tile).rgb;
	col *= mix(vec3(1.0), plate * 2.3, 0.62);

	// longitudinal conduits
	for (int i = 0; i < PIPE_COUNT; i++) {
		float d = ang_dist(u, PIPE_ANG[i]);
		float m = 1.0 - smoothstep(PIPE_W[i], PIPE_W[i] + 0.004, d);
		vec3 pipe = mix(cool_color.rgb, warm_color.rgb, PIPE_WARM[i]);
		// a highlight down one side so the pipe reads as round; kept dim so a
		// pipe running away from the camera does not read as a searchlight
		float shade = 0.30 + 0.28 * smoothstep(PIPE_W[i], 0.0, d);
		col = mix(col, pipe * shade, m);
	}

	// plating seams, so the wall is not a flat field of colour
	float seam = 1.0 - smoothstep(0.02, 0.05, abs(fract(u * 14.0) - 0.5) * 0.14);
	col *= 1.0 - seam * 0.25;
	col *= 0.92 + 0.08 * sin(v * 0.7);

	// structural rings at every balcony level
	float ring = abs(fract(v / ring_gap + 0.5) - 0.5) * ring_gap;
	float ring_m = 1.0 - smoothstep(0.035, 0.035 + fwidth(v) + 0.01, ring);
	col = mix(col, sig_color.rgb * 0.40, ring_m * 0.7);

	ALBEDO = col;
}
