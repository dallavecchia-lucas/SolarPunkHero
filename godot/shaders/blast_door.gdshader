// A lockdown blast door: hazard stripes, lit from inside so it reads in the dark.
shader_type spatial;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = step(0.5, fract((wpos.x + wpos.z + wpos.y) * 0.8));
	vec3 col = mix(vec3(0.06, 0.06, 0.06), vec3(0.9, 0.62, 0.08), s);
	ALBEDO = col;
	ROUGHNESS = 0.6;
	METALLIC = 0.3;
	EMISSION = col * 0.35 + vec3(0.6, 0.05, 0.02) * step(wpos.y, 0.25);
}
