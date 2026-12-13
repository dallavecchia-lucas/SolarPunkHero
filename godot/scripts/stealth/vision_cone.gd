class_name VisionCone
extends MeshInstance3D
## A floor-projected cone of sight, and the test that goes with it.
##
## The mesh is only a flat fan big enough to hold the widest, longest sector
## the owner will ever ask for; `stealth_cone.gdshader` decides per pixel what
## is lit, hatched or in shadow. `sees()` asks the same question for the
## player, using the same occluder list the shader was given, so the two
## cannot disagree.

var level: Level
var eye := Vector3.ZERO
var facing := Vector2(0, -1)
var half_deg := 24.0
var reach := 10.0
var floor_y := 0.0
var occluders: Array = []
## Cones aimed along a raised walkway are clipped to it: past its edge there
## is only air, and what cannot be drawn cannot be tested either.
var clip := Rect2()
var near := 0.08                 ## a camera cannot see straight down its own pole

var _mat: ShaderMaterial
var _occ_at := Vector2(INF, INF)
var _occ_age := 99.0


func setup(lvl: Level, max_reach: float, max_half_deg: float) -> void:
	level = lvl
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var half := deg_to_rad(max_half_deg + 3.0)
	var r := max_reach * 1.05
	for i in segs:
		var a0 := lerpf(-half, half, float(i) / segs)
		var a1 := lerpf(-half, half, float(i + 1) / segs)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a0) * r, 0, -cos(a0) * r))
		st.add_vertex(Vector3(sin(a1) * r, 0, -cos(a1) * r))
	mesh = st.commit()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/stealth_cone.gdshader")
	_mat.set_shader_parameter("stand_h", StealthTuning.STAND_HEAD)
	_mat.set_shader_parameter("crouch_h", StealthTuning.CROUCH_HEAD)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = max_reach
	top_level = true
	set_limits(Rect2(), 0.08)


func set_limits(clip_rect: Rect2, near_radius: float) -> void:
	clip = clip_rect
	near = near_radius
	var c := Vector4(-1e5, -1e5, 1e5, 1e5)
	if clip.has_area():
		c = Vector4(clip.position.x, clip.position.y, clip.end.x, clip.end.y)
	_mat.set_shader_parameter("clip_rect", c)
	_mat.set_shader_parameter("near_r", near)


## Point the cone. Cheap to call every frame; the occluder list is only
## rebuilt when the eye has moved or something in the room has changed.
func aim(at_eye: Vector3, dir: Vector2, half: float, length: float, on_floor: float,
		tint: Color, strength: float) -> void:
	eye = at_eye
	facing = dir.normalized()
	half_deg = half
	reach = length
	floor_y = on_floor
	_occ_age += get_process_delta_time()
	var e2 := Vector2(eye.x, eye.z)
	if e2.distance_to(_occ_at) > 0.6 or _occ_age > 0.75:
		refresh_occluders()

	global_transform = Transform3D(Basis(Vector3.UP, atan2(-facing.x, -facing.y)),
		Vector3(eye.x, floor_y + 0.035, eye.z))
	_mat.set_shader_parameter("eye", eye)
	_mat.set_shader_parameter("facing", facing)
	_mat.set_shader_parameter("cos_half", cos(deg_to_rad(half)))
	_mat.set_shader_parameter("reach", length)
	_mat.set_shader_parameter("floor_y", on_floor)
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("strength", strength)
	_mat.set_shader_parameter("scan_speed", 4.0 + 6.0 * (1.0 - tint.b))
	visible = strength > 0.001


func refresh_occluders() -> void:
	var e2 := Vector2(eye.x, eye.z)
	_occ_at = e2
	_occ_age = 0.0
	occluders = level.occluders_near(e2, reach + 1.0)
	var xz := PackedVector4Array()
	var ys := PackedVector2Array()
	xz.resize(StealthTuning.MAX_OCCLUDERS)
	ys.resize(StealthTuning.MAX_OCCLUDERS)
	for i in occluders.size():
		var b: Dictionary = occluders[i]
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		xz[i] = Vector4(mn.x, mn.y, mx.x, mx.y)
		ys[i] = Vector2(b["y0"], b["y1"])
	_mat.set_shader_parameter("box_count", occluders.size())
	_mat.set_shader_parameter("box_xz", xz)
	_mat.set_shader_parameter("box_y", ys)


## How hard this cone is looking at a head at `head`: 0 if it cannot see it,
## otherwise a rate factor — faster at the centre and close in.
func sees(head: Vector3) -> float:
	if not visible:
		return 0.0
	var to := Vector2(head.x - eye.x, head.z - eye.z)
	var d := to.length()
	if d > reach or d < maxf(near, 0.05):
		return 0.0
	if clip.has_area() and not clip.has_point(Vector2(head.x, head.z)):
		return 0.0
	var c := (to / d).dot(facing)
	var edge := cos(deg_to_rad(half_deg))
	if c < edge:
		return 0.0
	if Level.segment_blocked(eye, head, occluders):
		return 0.0
	var central := clampf(inverse_lerp(edge, 1.0, c), 0.0, 1.0)
	# the far edge of a beam only half-sees you; up close it is instant
	var near := 1.0 - d / reach
	return lerpf(0.6, 1.25, central) * lerpf(0.4, 1.7, near)


## Would this cone see a STANDING head at p? Used to tell a close shave — you
## were in its line, and only your posture or a few centimetres saved you.
func would_see_standing(p: Vector2, feet_y: float, angle_slack_deg: float = 0.0) -> bool:
	if not visible:
		return false
	var head := Vector3(p.x, feet_y + StealthTuning.STAND_HEAD, p.y)
	var to := Vector2(head.x - eye.x, head.z - eye.z)
	var d := to.length()
	if d > reach + 0.6 or d < maxf(near, 0.05):
		return false
	if clip.has_area() and not clip.has_point(p):
		return false
	if (to / d).dot(facing) < cos(deg_to_rad(half_deg + angle_slack_deg)):
		return false
	return not Level.segment_blocked(eye, head, occluders)
