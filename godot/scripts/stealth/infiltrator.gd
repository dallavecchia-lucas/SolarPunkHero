class_name Infiltrator
extends Node3D
## The player: the runner model, and the lane-free movement that drives it.
##
## Position is 2D on the deck (x, z) plus the height of the floor underneath.
## Every frame:
##
##   heading   turns toward whatever the level's flow wants here, at a rate
##             that is slower at a jog — so corners taken fast swing wide
##   speed     jog, throttled down to 35% by the creep
##   lateral   the thumb's sideways drag, applied as a displacement across the
##             heading (a slider, not a stick), capped at STEER_MAX_SPEED
##   collide   pushed out of every box at this height; the push is what lets
##             you hold position against a crate while a cone sweeps over it
##
## Release vaults, if there is something to vault. Lasers are checked against
## the hitbox, which drops with the stance.
##
## Mixamo axes for the pose tables, measured on the T-pose rest with
## tools/pose_view: on an arm, z lowers (left negative, right positive) and x
## swings it forward; on a forearm z bends the elbow down; UpLeg x negative
## lifts the thigh, Leg x positive bends the knee; Spine/Neck x positive bow
## forward and y twists.

const MODEL_YAW := PI

## Running to creeping is a blend of two clips; these sit on top.
const POSE_VAULT := {
	"mixamorig_Spine": Vector3(26, 0, 0),
	"mixamorig_LeftArm": Vector3(70, 0, -55),
	"mixamorig_RightArm": Vector3(40, 0, 70),
	"mixamorig_LeftForeArm": Vector3(0, 0, -10),
	"mixamorig_LeftUpLeg": Vector3(-95, 0, -20),
	"mixamorig_RightUpLeg": Vector3(-60, 0, 15),
	"mixamorig_LeftLeg": Vector3(110, 0, 0),
	"mixamorig_RightLeg": Vector3(120, 0, 0),
}
## Behind the guard, forearm across the throat, the other hand locking it.
const POSE_CHOKE := {
	"mixamorig_Spine": Vector3(14, 0, 0),
	"mixamorig_LeftArm": Vector3(85, 0, -20),
	"mixamorig_LeftForeArm": Vector3(-95, 0, 0),
	"mixamorig_RightArm": Vector3(80, 0, 25),
	"mixamorig_RightForeArm": Vector3(85, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-25, 0, -8),
	"mixamorig_RightUpLeg": Vector3(10, 0, 8),
	"mixamorig_LeftLeg": Vector3(35, 0, 0),
	"mixamorig_RightLeg": Vector3(25, 0, 0),
}
## Low slide, lead leg out to take the guard's feet.
const POSE_SWEEP := {
	"mixamorig_Hips": Vector3(-28, 0, 0),
	"mixamorig_Spine": Vector3(20, 0, 0),
	"mixamorig_LeftArm": Vector3(10, 0, -45),
	"mixamorig_RightArm": Vector3(50, 0, 40),
	"mixamorig_LeftUpLeg": Vector3(-70, 0, -10),
	"mixamorig_LeftLeg": Vector3(8, 0, 0),
	"mixamorig_RightUpLeg": Vector3(-10, 0, 10),
	"mixamorig_RightLeg": Vector3(115, 0, 0),
}
## Forearm up across the face, catching the baton.
const POSE_PARRY := {
	"mixamorig_Spine": Vector3(-6, 18, 0),
	"mixamorig_LeftArm": Vector3(70, 0, 25),
	"mixamorig_LeftForeArm": Vector3(-110, 0, 0),
	"mixamorig_RightArm": Vector3(35, 0, 60),
	"mixamorig_RightForeArm": Vector3(70, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-30, 0, -10),
	"mixamorig_LeftLeg": Vector3(30, 0, 0),
	"mixamorig_RightLeg": Vector3(20, 0, 0),
}
## A driving palm strike, right arm fully extended.
const POSE_STRIKE := {
	"mixamorig_Spine": Vector3(18, -24, 0),
	"mixamorig_RightArm": Vector3(88, 0, 5),
	"mixamorig_RightForeArm": Vector3(5, 0, 0),
	"mixamorig_LeftArm": Vector3(30, 0, -60),
	"mixamorig_LeftForeArm": Vector3(-80, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-45, 0, -6),
	"mixamorig_LeftLeg": Vector3(40, 0, 0),
	"mixamorig_RightUpLeg": Vector3(18, 0, 6),
}
## Both hands brought down across the collar.
const POSE_SLAM := {
	"mixamorig_Spine": Vector3(34, 20, 0),
	"mixamorig_Neck": Vector3(10, 0, 0),
	"mixamorig_LeftArm": Vector3(70, 0, -55),
	"mixamorig_LeftForeArm": Vector3(-30, 0, 0),
	"mixamorig_RightArm": Vector3(85, 0, 50),
	"mixamorig_RightForeArm": Vector3(20, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-40, 0, -8),
	"mixamorig_LeftLeg": Vector3(45, 0, 0),
}
## Knocked back: arms flung, torso thrown back.
const POSE_HIT := {
	"mixamorig_Spine": Vector3(-26, 0, 0),
	"mixamorig_Neck": Vector3(-20, 0, 0),
	"mixamorig_LeftArm": Vector3(-20, 0, -35),
	"mixamorig_RightArm": Vector3(-20, 0, 35),
	"mixamorig_LeftUpLeg": Vector3(-35, 0, -6),
	"mixamorig_LeftLeg": Vector3(50, 0, 0),
}
## Standing still, ready: the start line and any frozen moment.
const POSE_READY := {
	"mixamorig_Spine": Vector3(8, 0, 0),
	"mixamorig_LeftArm": Vector3(14, 0, -72),
	"mixamorig_RightArm": Vector3(14, 0, 72),
	"mixamorig_LeftForeArm": Vector3(-25, 0, 0),
	"mixamorig_RightForeArm": Vector3(25, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-8, 0, -3),
	"mixamorig_RightUpLeg": Vector3(4, 0, 3),
	"mixamorig_LeftLeg": Vector3(10, 0, 0),
	"mixamorig_RightLeg": Vector3(6, 0, 0),
}

var level: Level
var pos := Vector2.ZERO
var feet_y := 0.0
var heading := Vector2(0, -1)    ## where the flow is taking us
var facing := Vector2(0, -1)     ## where the body points (heading + drift)
var speed := 0.0
var creep := 0.0                 ## smoothed stance, 0 jog .. 1 full creep
var running := false             ## false at the start line until the first touch
var moved := 0.0                 ## metres actually covered last frame
var step_phase := 0.0
var blocked_ahead := false

var vaulting := false
var _vault := {}
var _vault_t := 0.0
var _vault_from := Vector2.ZERO
var _vault_dir := Vector2.ZERO
var _vault_len := 0.0
var _vault_floor := 0.0

var knock_t := 0.0
var _knock_dir := Vector2.ZERO
var _lateral := 0.0               ## metres of thumb drag not yet walked

var overlay: Dictionary = {}     ## a CQC pose, laid over everything
var overlay_w := 0.0
var _overlay_from: Dictionary = {}
var _overlay_k := 1.0
var _overlay_time := 0.12

var _model: Node3D
var _tree: AnimationTree
var _anim: AnimationPlayer
var rig: PoseRig
var _lean := 0.0


func _ready() -> void:
	var scn: PackedScene = load("res://assets/runner.glb")
	_model = scn.instantiate()
	_model.rotation.y = MODEL_YAW
	add_child(_model)
	var wings: Node3D = _model.find_child("body_wings", true, false)
	if wings != null:
		wings.visible = false        # wings stay stowed: this is a ground op
	_anim = _model.find_child("AnimationPlayer", true, false)
	var skel: Skeleton3D = _model.find_child("Skeleton3D", true, false)
	rig = PoseRig.new(skel)
	for clip in ["Running", "Cautious_Crouch_Walk_Forward", "Walking"]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			PoseRig.pin_root(_anim.get_animation(clip))
	_anim.stop()
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_build_tree()

	# a soft key from the camera side, as in the hall: the deck lamps are all
	# overhead and would otherwise leave the runner a dark shape
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.6, 2.2, 2.4)
	fill.light_energy = 1.1
	fill.omni_range = 5.0
	fill.light_color = Color8(255, 236, 214)
	add_child(fill)


## Run and creep are blended by the stance, continuously — the analog throttle
## is visible in the body, not just in the speed.
func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var run := AnimationNodeAnimation.new()
	run.animation = "Running"
	var sneak := AnimationNodeAnimation.new()
	sneak.animation = "Cautious_Crouch_Walk_Forward"
	var blend := AnimationNodeBlend2.new()
	blend.sync = true
	var scale := AnimationNodeTimeScale.new()
	bt.add_node("run", run)
	bt.add_node("sneak", sneak)
	bt.add_node("blend", blend)
	bt.add_node("scale", scale)
	bt.connect_node("blend", 0, "run")
	bt.connect_node("blend", 1, "sneak")
	bt.connect_node("scale", 0, "blend")
	bt.connect_node("output", 0, "scale")
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_anim.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


func place(at: Vector2, dir: Vector2) -> void:
	pos = at
	heading = dir.normalized()
	facing = heading
	feet_y = level.floor_y(pos, 1000.0)       # stood on the highest floor here
	speed = 0.0
	creep = 0.0
	vaulting = false
	knock_t = 0.0
	_lateral = 0.0
	running = false
	overlay = {}
	overlay_w = 0.0
	_sync_transform()


func right() -> Vector2:
	return Vector2(-heading.y, heading.x)


func head_height() -> float:
	return lerpf(StealthTuning.STAND_HEAD, StealthTuning.CROUCH_HEAD, smoothstep(0.15, 0.9, creep))


func head() -> Vector3:
	return Vector3(pos.x, feet_y + head_height(), pos.y)


func body_top() -> float:
	return lerpf(1.75, 0.92, smoothstep(0.2, 0.9, creep))


func world_pos() -> Vector3:
	return Vector3(pos.x, feet_y, pos.y)


## One frame of the run. `steer_px` is the thumb's sideways drag since the
## last frame; `want_creep` the thumb's pull-down.
func move(delta: float, steer_px: float, want_creep: float) -> void:
	creep = move_toward(creep, want_creep, delta * 6.0)
	var before := pos

	if knock_t > 0.0:
		knock_t -= delta
		var k := clampf(knock_t / 0.45, 0.0, 1.0)
		pos += _knock_dir * StealthTuning.KNOCKBACK * 2.2 * k * delta
		pos = level.collide(pos, StealthTuning.RADIUS, feet_y, body_top())
		feet_y = level.floor_y(pos, feet_y)
		moved = pos.distance_to(before)
		_sync_transform()
		return

	if vaulting:
		_step_vault(delta)
		moved = pos.distance_to(before)
		return

	if not running:
		moved = 0.0
		_sync_transform()
		return

	var want := level.heading_at(pos)
	if want != Vector2.ZERO:
		var rate := lerpf(StealthTuning.TURN_RATE_JOG, StealthTuning.TURN_RATE_CREEP, creep)
		var ang := heading.angle_to(want)
		heading = heading.rotated(clampf(ang, -rate * delta, rate * delta)).normalized()

	var target := StealthTuning.JOG_SPEED * lerpf(1.0, StealthTuning.CREEP_SPEED_FRAC, creep)
	speed = lerpf(speed, target, clampf(delta * StealthTuning.ACCEL, 0.0, 1.0))

	_lateral += steer_px * StealthTuning.STEER_M_PER_PX
	var cap := StealthTuning.STEER_MAX_SPEED * delta
	var side := clampf(_lateral, -cap, cap)
	_lateral -= side

	var step := heading * speed * delta + right() * side
	var wanted := pos + step
	pos = level.collide(wanted, StealthTuning.RADIUS, feet_y, body_top())
	# drag into a wall is spent, not banked for later
	if absf(side) > 0.0001 and (pos - before).dot(right()) * signf(side) < absf(side) * 0.5:
		_lateral = 0.0
	blocked_ahead = (pos - before).dot(heading) < speed * delta * 0.35
	feet_y = level.floor_y(pos, feet_y)
	moved = pos.distance_to(before)

	var vel := (pos - before) / maxf(delta, 0.0001)
	if vel.length() > 0.3:
		facing = facing.slerp(vel.normalized(), clampf(delta * 10.0, 0.0, 1.0)).normalized()
	_lean = lerpf(_lean, clampf(side / maxf(delta, 0.0001) / StealthTuning.STEER_MAX_SPEED, -1.0, 1.0),
		clampf(delta * 8.0, 0.0, 1.0))

	var stride := lerpf(1.7, 0.75, creep)
	step_phase += moved / stride
	_sync_transform()


## Release: clear whatever is straight ahead, if it is low enough to clear.
func try_vault() -> bool:
	if vaulting or knock_t > 0.0 or not running:
		return false
	var t := level.vault_target(pos, heading, feet_y)
	if t.is_empty():
		return false
	vaulting = true
	_vault = t
	_vault_t = 0.0
	_vault_from = pos
	_vault_dir = heading
	_vault_floor = feet_y
	_vault_len = float(t["far"]) + StealthTuning.RADIUS + 0.35
	return true


func _step_vault(delta: float) -> void:
	_vault_t += delta
	var dur := StealthTuning.VAULT_TIME * clampf(_vault_len / 2.4, 0.75, 1.3)
	var t := clampf(_vault_t / dur, 0.0, 1.0)
	var ignore: Variant = _vault.get("box")
	var at := _vault_from + _vault_dir * _vault_len * t
	pos = level.collide(at, StealthTuning.RADIUS, _vault_floor, 0.2, ignore)
	var floor_here := level.floor_y(pos, _vault_floor)
	var clear := float(_vault["top"]) - _vault_floor + 0.18
	feet_y = maxf(floor_here, _vault_floor + clear * sin(PI * t) * 1.1)
	speed = maxf(speed, StealthTuning.VAULT_MIN_SPEED)
	if t >= 1.0:
		vaulting = false
		feet_y = level.floor_y(pos, _vault_floor)
	_sync_transform()


## The laser this body is breaking right now, if any. A vault is in the air.
func laser_contact() -> Variant:
	if vaulting:
		return null
	return level.laser_hit(pos, feet_y, body_top())


func knock_back(from: Vector2) -> void:
	_knock_dir = (pos - from).normalized() if pos.distance_to(from) > 0.01 else -heading
	knock_t = 0.45
	vaulting = false


func set_overlay(table: Dictionary, blend: float = 0.12) -> void:
	_overlay_from = overlay
	overlay = table
	_overlay_k = 0.0
	_overlay_time = maxf(blend, 0.001)
	overlay_w = 1.0


func clear_overlay(blend: float = 0.25) -> void:
	set_overlay({}, blend)


func face(dir: Vector2) -> void:
	if dir.length() > 0.001:
		facing = dir.normalized()
	_sync_transform()


func _sync_transform() -> void:
	var yaw := atan2(-facing.x, -facing.y)
	var tilt := Basis(Vector3.FORWARD, -_lean * 0.12)
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * tilt, world_pos())


## Animate in game time; the CQC overlay blends in REAL time so a pose lands
## crisply even at 15% speed.
func animate(delta: float, real_dt: float) -> void:
	var still := not running or (speed < 0.2 and not vaulting)
	_tree.set("parameters/blend/blend_amount", smoothstep(0.1, 0.85, creep))
	var rate := 1.0
	if running:
		rate = clampf(speed / lerpf(StealthTuning.JOG_SPEED, StealthTuning.JOG_SPEED * 0.4, creep), 0.35, 1.4)
		if blocked_ahead:
			rate *= 0.5
	_tree.set("parameters/scale/scale", rate)
	_tree.advance(delta)

	if still and overlay.is_empty():
		rig.apply(POSE_READY, 1.0)
	if vaulting:
		var t := clampf(_vault_t / StealthTuning.VAULT_TIME, 0.0, 1.0)
		rig.apply(POSE_VAULT, sin(PI * t))
	if knock_t > 0.0:
		rig.apply(POSE_HIT, clampf(knock_t / 0.3, 0.0, 1.0))

	_overlay_k = minf(1.0, _overlay_k + real_dt / _overlay_time)
	if not overlay.is_empty() or not _overlay_from.is_empty():
		var k := _overlay_k * _overlay_k * (3.0 - 2.0 * _overlay_k)
		var from_w := 0.0 if _overlay_from.is_empty() else 1.0
		var to_w := 0.0 if overlay.is_empty() else 1.0
		var table := PoseRig.mix(_overlay_from, overlay, k)
		rig.apply(table, lerpf(from_w, to_w, k))
		if _overlay_k >= 1.0:
			_overlay_from = {}


func vault_progress() -> float:
	return clampf(_vault_t / StealthTuning.VAULT_TIME, 0.0, 1.0) if vaulting else 0.0
