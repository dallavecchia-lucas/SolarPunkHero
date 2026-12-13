// A tripwire or a waist-high sweep: a red beam with a heat shimmer.
shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, fog_disabled;

uniform float tripped = 0.0;

void fragment() {
	float f = 0.75 + 0.25 * sin(TIME * 41.0);
	ALBEDO = vec3(1.0, 0.1, 0.08) * (f + tripped * 1.5);
}
