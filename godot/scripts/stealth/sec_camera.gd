class_name SecCamera
extends Node3D
## A wall-mounted security camera. Same cone, same meter, same three tiers as a
## guard — but it cannot be fought: once it has you, the only answer is to
## break its line or EMP it before the alarm wind-up completes.
##
## A lure detonating within EMP_RADIUS blinds it for EMP_TIME seconds, and an
## EMP inside the wind-up cancels the call.

enum State { SWEEP, SUSPICIOUS, ALARM, DISABLED }

var level: Level
var spec: Dictionary
var state: int = State.SWEEP
var facing := Vector2(0, 1)
var awareness := 0.0
var alarm_t := 0.0
var emp_t := 0.0
var interest := Vector2.ZERO
var suspicious_t := 0.0
var shave_armed := false
var shave_spent := false

var cone: VisionCone
var _t := 0.0
var _lens: StandardMaterial3D
var _head: Node3D


func setup(lvl: Level, s: Dictionary) -> void:
	level = lvl
	spec = s


func _ready() -> void:
	var p: Vector3 = spec["pos"]
	position = p
	# bracket, head, lens
	var bracket := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.5, 0.12)
	bracket.mesh = bm
	bracket.position = Vector3(0, 0.25, 0)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color8(60, 62, 70)
	bracket.material_override = dark
	add_child(bracket)
	_head = Node3D.new()
	add_child(_head)
	var body := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.34, 0.3, 0.62)
	body.mesh = hm
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color8(210, 214, 220)
	body.material_override = shell
	_head.add_child(body)
	var lens := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.09
	lm.height = 0.18
	lens.mesh = lm
	_lens = StandardMaterial3D.new()
	_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens.material_override = _lens
	lens.position = Vector3(0, 0, -0.32)
	_head.add_child(lens)

	cone = VisionCone.new()
	add_child(cone)
	cone.setup(level, float(spec.get("range", StealthTuning.CAMERA_RANGE)), StealthTuning.CAMERA_HALF_DEG)
	cone.set_limits(spec.get("clip", Rect2()), float(spec.get("near", 0.08)))
	reset()


func reset() -> void:
	state = State.SWEEP
	facing = spec["facing"]
	awareness = 0.0
	alarm_t = 0.0
	emp_t = 0.0
	_t = randf() * TAU
	shave_armed = false
	shave_spent = false


func is_active() -> bool:
	return state != State.DISABLED


func eye() -> Vector3:
	return global_position


func emp() -> void:
	state = State.DISABLED
	emp_t = StealthTuning.EMP_TIME
	alarm_t = 0.0
	awareness = 0.0


func perceive(delta: float, player_head: Vector3) -> String:
	if state == State.DISABLED:
		return ""
	var seen := cone.sees(player_head)
	var event := ""
	if seen > 0.0:
		awareness = minf(1.0, awareness + seen * StealthTuning.AWARE_RATE * 0.9 * delta)
		interest = Vector2(player_head.x, player_head.z)
		if state == State.SWEEP and awareness >= StealthTuning.AWARE_SUSPECT:
			state = State.SUSPICIOUS
			suspicious_t = 2.0
			event = "suspect"
		elif state == State.SUSPICIOUS:
			suspicious_t = 2.0
			if awareness >= 1.0:
				state = State.ALARM
				alarm_t = 0.0
				event = "spotted"
	else:
		awareness = maxf(0.0, awareness - StealthTuning.AWARE_DECAY * delta)
	return event


func think(delta: float) -> String:
	_t += delta
	var out := ""
	var base: Vector2 = spec["facing"]
	match state:
		State.SWEEP:
			var arc := deg_to_rad(float(spec["sweep"]))
			facing = base.rotated(arc * sin(_t * 0.5))
		State.SUSPICIOUS:
			# holds on the last glimpse
			var to := interest - Vector2(global_position.x, global_position.z)
			if to.length() > 0.1:
				var ang := facing.angle_to(to.normalized())
				facing = facing.rotated(clampf(ang, -2.0 * delta, 2.0 * delta))
			suspicious_t -= delta
			if suspicious_t <= 0.0:
				state = State.SWEEP
		State.ALARM:
			alarm_t += delta
			if alarm_t >= StealthTuning.RADIO_WINDUP:
				out = "radio"
				state = State.SUSPICIOUS
				suspicious_t = 4.0
		State.DISABLED:
			emp_t -= delta
			if emp_t <= 0.0:
				state = State.SWEEP
	_head.rotation.y = atan2(-facing.x, -facing.y) - rotation.y
	_head.rotation.x = -0.45
	var tint := StealthTuning.COL_CALM
	match state:
		State.SUSPICIOUS:
			tint = StealthTuning.COL_SUSPECT
		State.ALARM:
			tint = StealthTuning.COL_ALERT
	if state == State.SWEEP and awareness > 0.0:
		tint = tint.lerp(StealthTuning.COL_SUSPECT, clampf(awareness / StealthTuning.AWARE_SUSPECT, 0.0, 1.0))
	var on := 0.0 if state == State.DISABLED else 1.0
	cone.aim(eye(), facing, StealthTuning.CAMERA_HALF_DEG,
		float(spec.get("range", StealthTuning.CAMERA_RANGE)), float(spec["floor"]), tint, on)
	var flick := 0.5 + 0.5 * sin(_t * 40.0)
	_lens.albedo_color = tint if on > 0.0 else Color8(80, 160, 255) * flick
	return out
