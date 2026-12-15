class_name VisionCone
extends MeshInstance3D
## A floor-projected cone of sight, and the test that goes with it.
##
## In the shaft a balcony guard looks UP or DOWN across the pipe, not along a
## floor, so `pitch` turns the same node into a volume of light in the air —
## the runner's vision_cone shader on a cone mesh — and `sees()` into the
## same test in 3D: inside the angle, inside the range, and no box between
## (a balcony's own slab is what blinds it to the deck's underside).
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
var pitch_deg := 0.0             ## non-zero: a 3D cone across the shaft
var dir3 := Vector3.FORWARD      ## its axis, when pitched
var y_band := Vector2(-INF, INF) ## heads outside this height range are not on this floor
var y_clip := Vector2(-INF, INF) ## a pitched cone: it neither shows nor sees outside these heights
var occ_band := Vector2(-INF, INF)

var _mat: ShaderMaterial
var _occ_at := Vector2(INF, INF)
var _occ_age := 99.0


func setup(lvl: Level, max_reach: float, max_half_deg: float, pitch: float = 0.0) -> void:
	level = lvl
	pitch_deg = pitch
	if pitch != 0.0:
		_setup_volume(max_reach)
		return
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


## A unit cone, apex up, scaled and aimed every frame by aim3().
func _setup_volume(max_reach: float) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 20
	cm.rings = 3
	cm.cap_top = false
	cm.cap_bottom = false
	mesh = cm
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/vision_cone.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = max_reach
	top_level = true


func set_limits(clip_rect: Rect2, near_radius: float) -> void:
	clip = clip_rect
	near = near_radius
	if pitch_deg != 0.0:
		return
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
	if pitch_deg != 0.0:
		var p := deg_to_rad(pitch_deg)
		aim3(at_eye, Vector3(facing.x * cos(p), sin(p), facing.y * cos(p)), half, length, tint, strength)
		return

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


## Cut a pitched cone off outside a band of heights: the pipe its deck is in.
func set_y_clip(band: Vector2) -> void:
	y_clip = band
	_mat.set_shader_parameter("y_clip", Vector2(maxf(band.x, -1e5), minf(band.y, 1e5)))


## Point a pitched cone along `axis` (any direction: a suspicious watcher looks
## straight at what it heard). Scales the unit cone to the reach and angle.
func aim3(at_eye: Vector3, axis: Vector3, half: float, length: float, tint: Color,
		strength: float) -> void:
	eye = at_eye
	dir3 = axis.normalized()
	facing = Vector2(dir3.x, dir3.z).normalized() if Vector2(dir3.x, dir3.z).length() > 0.01 else facing
	half_deg = half
	reach = length
	var up := Vector3.UP if absf(dir3.y) < 0.95 else Vector3.FORWARD
	var radius := length * tan(deg_to_rad(half))
	var b := Basis.looking_at(dir3, up) * Basis(Vector3.RIGHT, PI * 0.5) \
		* Basis.from_scale(Vector3(radius, length, radius))
	global_transform = Transform3D(b, eye + dir3 * length * 0.5)
	_mat.set_shader_parameter("calm_color", tint)
	_mat.set_shader_parameter("alert_color", tint)
	_mat.set_shader_parameter("alert", 0.0 if tint.b > 0.5 else 1.0)
	# seen from across the pipe, not up close like the runner's sentinels
	_mat.set_shader_parameter("fade", 0.8 * strength)
	visible = strength > 0.001


func refresh_occluders() -> void:
	var e2 := Vector2(eye.x, eye.z)
	_occ_at = e2
	_occ_age = 0.0
	occluders = level.occluders_near(e2, reach + 1.0, occ_band)
	if pitch_deg != 0.0:
		return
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
	if pitch_deg != 0.0:
		return _sees3(head, 0.0)
	if head.y < y_band.x or head.y > y_band.y:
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
	if pitch_deg != 0.0:
		return _sees3(head, angle_slack_deg) > 0.0
	if head.y < y_band.x or head.y > y_band.y:
		return false
	var to := Vector2(head.x - eye.x, head.z - eye.z)
	var d := to.length()
	if d > reach + 0.6 or d < maxf(near, 0.05):
		return false
	if clip.has_area() and not clip.has_point(p):
		return false
	if (to / d).dot(facing) < cos(deg_to_rad(half_deg + angle_slack_deg)):
		return false
	return not Level.segment_blocked(eye, head, occluders)


## The pitched cone's test: the same rate curve as the floor cone, in 3D.
func _sees3(head: Vector3, slack_deg: float) -> float:
	if head.y < y_clip.x or head.y > y_clip.y:
		return 0.0
	var to := head - eye
	var d := to.length()
	if d > reach or d < 0.4:
		return 0.0
	var c := to.dot(dir3) / d
	var edge := cos(deg_to_rad(half_deg + slack_deg))
	if c < edge:
		return 0.0
	if Level.segment_blocked(eye, head, occluders):
		return 0.0
	var central := clampf(inverse_lerp(edge, 1.0, c), 0.0, 1.0)
	var close := 1.0 - d / reach
	return lerpf(0.55, 1.15, central) * lerpf(0.5, 1.5, close)
