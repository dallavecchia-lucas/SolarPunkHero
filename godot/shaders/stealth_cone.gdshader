// A vision cone, painted on the floor and clipped by the room, per pixel.
//
// This IS the detection test, not a picture of it: Guard/VisionCone.sees()
// runs the same segment-against-box arithmetic on the CPU for the player's one
// point, with the same box list this shader is handed. So the edge you see is
// the edge that is tested — there is no invisible hitbox to learn.
//
// Every floor point under the sector is asked two questions: could the eye see
// a STANDING head here, and could it see a CROUCHED one? That gives the three
// regions the stealth is read from:
//
//   both visible   the cone — lit, with scan bands and hard rails at its edges
//   crouch hidden  hatched: waist-high cover. Safe only at a full creep
//   both hidden    the shadow wedge behind tall cover. Safe at any speed
//
// Boxes are the level's solids, nearest first: xz footprint in box_xz
// (min.x, min.z, max.x, max.z), bottom and top in box_y.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled,
	depth_draw_never, blend_mix, fog_disabled;

uniform vec3 eye = vec3(0.0, 1.6, 0.0);
uniform vec2 facing = vec2(0.0, -1.0);
uniform float cos_half = 0.91;
uniform float reach = 10.0;
uniform float floor_y = 0.0;
uniform float stand_h = 1.55;
uniform float crouch_h = 0.8;
uniform int box_count = 0;
uniform vec4 box_xz[24];
uniform vec2 box_y[24];
uniform vec4 tint : source_color = vec4(0.47, 0.86, 1.0, 1.0);
uniform float strength = 1.0;      // 0 = off (EMP, knocked out)
uniform float scan_speed = 4.0;
uniform vec4 clip_rect = vec4(-100000.0, -100000.0, 100000.0, 100000.0);   // min.xz, max.xz
uniform float near_r = 0.08;      // blind under a camera's own mount

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

bool blocked(vec3 a, vec3 b) {
	vec2 o = a.xz;
	vec2 d = b.xz - a.xz;
	for (int i = 0; i < box_count; i++) {
		vec4 bx = box_xz[i];
		float t0 = 0.0;
		float t1 = 1.0;
		if (abs(d.x) < 0.000001) {
			if (o.x < bx.x || o.x > bx.z) continue;
		} else {
			float ta = (bx.x - o.x) / d.x;
			float tb = (bx.z - o.x) / d.x;
			t0 = max(t0, min(ta, tb));
			t1 = min(t1, max(ta, tb));
		}
		if (abs(d.y) < 0.000001) {
			if (o.y < bx.y || o.y > bx.w) continue;
		} else {
			float ta = (bx.y - o.y) / d.y;
			float tb = (bx.w - o.y) / d.y;
			t0 = max(t0, min(ta, tb));
			t1 = min(t1, max(ta, tb));
		}
		if (t0 >= t1) continue;
		float ya = mix(a.y, b.y, t0);
		float yb = mix(a.y, b.y, t1);
		vec2 h = box_y[i];
		if (h.y > min(ya, yb) && h.x < max(ya, yb)) return true;
	}
	return false;
}

void fragment() {
	if (strength <= 0.001) discard;
	vec2 to = wpos.xz - eye.xz;
	float dist = length(to);
	if (dist > reach || dist < near_r) discard;
	if (wpos.x < clip_rect.x || wpos.z < clip_rect.y || wpos.x > clip_rect.z || wpos.z > clip_rect.w) discard;
	vec2 dir = to / dist;
	float c = dot(dir, facing);
	if (c < cos_half) discard;

	vec3 ground = vec3(wpos.x, floor_y, wpos.z);
	bool hide_stand = blocked(eye, ground + vec3(0.0, stand_h, 0.0));
	bool hide_crouch = hide_stand || blocked(eye, ground + vec3(0.0, crouch_h, 0.0));

	// how far, in metres, from the nearest side rail and from the far lip
	float half_a = acos(cos_half);
	float ang = acos(clamp(c, -1.0, 1.0));
	float to_side = dist * sin(max(half_a - ang, 0.0));
	float to_lip = reach - dist;
	float rail = max(1.0 - smoothstep(0.06, 0.16, to_side), 1.0 - smoothstep(0.08, 0.2, to_lip));
	float fade = 1.0 - smoothstep(reach * 0.7, reach, dist) * 0.55;

	vec3 col;
	float a;
	if (hide_stand) {
		// the shadow wedge: darker than the floor around it, so it reads as a
		// place rather than as a gap in the light
		col = vec3(0.0, 0.02, 0.05);
		a = 0.34 + rail * 0.2;
	} else if (hide_crouch) {
		float hatch = step(0.5, fract((wpos.x + wpos.z) * 2.2));
		col = tint.rgb;
		a = mix(0.07, 0.3, hatch) * fade + rail * 0.55;
	} else {
		float scan = 0.5 + 0.5 * sin(dist * 3.2 - TIME * scan_speed);
		col = tint.rgb;
		a = (0.3 + scan * 0.12) * fade + rail * 0.75;
	}
	ALBEDO = col;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
