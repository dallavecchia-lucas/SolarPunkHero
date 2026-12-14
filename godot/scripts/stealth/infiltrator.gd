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
## In the core shaft the same thumb flies and climbs (spec §6). Step off an
## edge holding and the solar wings open: drag sideways banks, pull down
## flares to a near-hover, push up tucks into a dive, release folds them and
## you drop (touch again to open). Stand on a hook pad and the snap-hook comes
## up: drag sideways moves the mark across the anchors in reach, release fires
## and reels you up; on the line, pull down brakes; under a lip, pull down
## hangs tight out of sight, push up climbs over, release lets the line pay
## out to the ledge below.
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

## Aiming the snap-hook: launcher arm up and out, the other steadying it.
const POSE_AIM := {
	"mixamorig_Spine": Vector3(-8, 0, 0),
	"mixamorig_Neck": Vector3(-20, 0, 0),
	"mixamorig_RightArm": Vector3(80, 0, -40),
	"mixamorig_RightForeArm": Vector3(8, 0, 0),
	"mixamorig_LeftArm": Vector3(55, 0, -40),
	"mixamorig_LeftForeArm": Vector3(-45, 0, 0),
}
## On the line: both hands on the reel overhead, knees drawn up.
const POSE_ZIP := {
	"mixamorig_Spine": Vector3(-6, 0, 0),
	"mixamorig_Neck": Vector3(-18, 0, 0),
	"mixamorig_LeftArm": Vector3(14, 0, 74),
	"mixamorig_RightArm": Vector3(14, 0, -74),
	"mixamorig_LeftForeArm": Vector3(-24, 0, 0),
	"mixamorig_RightForeArm": Vector3(24, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-48, 0, -6),
	"mixamorig_RightUpLeg": Vector3(-30, 0, 6),
	"mixamorig_LeftLeg": Vector3(70, 0, 0),
	"mixamorig_RightLeg": Vector3(56, 0, 0),
}
## Hanging from a lip at full stretch, legs loose.
const POSE_HANG := {
	"mixamorig_Spine": Vector3(-4, 0, 0),
	"mixamorig_Neck": Vector3(-16, 0, 0),
	"mixamorig_LeftArm": Vector3(8, 0, 80),
	"mixamorig_RightArm": Vector3(8, 0, -80),
	"mixamorig_LeftUpLeg": Vector3(-12, 0, -4),
	"mixamorig_RightUpLeg": Vector3(-4, 0, 4),
	"mixamorig_LeftLeg": Vector3(22, 0, 0),
	"mixamorig_RightLeg": Vector3(12, 0, 0),
}
## Pulled tight under it: elbows bent, knees up, tucked out of sight.
const POSE_TIGHT := {
	"mixamorig_Spine": Vector3(16, 0, 0),
	"mixamorig_Neck": Vector3(6, 0, 0),
	"mixamorig_LeftArm": Vector3(30, 0, 62),
	"mixamorig_RightArm": Vector3(30, 0, -62),
	"mixamorig_LeftForeArm": Vector3(-75, 0, 0),
	"mixamorig_RightForeArm": Vector3(75, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-70, 0, -6),
	"mixamorig_RightUpLeg": Vector3(-62, 0, 6),
	"mixamorig_LeftLeg": Vector3(95, 0, 0),
	"mixamorig_RightLeg": Vector3(90, 0, 0),
}
## Dropping onto a guard: knees up, both fists coming down.
const POSE_AIR_STRIKE := {
	"mixamorig_Spine": Vector3(30, 0, 0),
	"mixamorig_Neck": Vector3(14, 0, 0),
	"mixamorig_LeftArm": Vector3(40, 0, 40),
	"mixamorig_RightArm": Vector3(40, 0, -40),
	"mixamorig_LeftForeArm": Vector3(-50, 0, 0),
	"mixamorig_RightForeArm": Vector3(50, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-80, 0, -10),
	"mixamorig_RightUpLeg": Vector3(-70, 0, 10),
	"mixamorig_LeftLeg": Vector3(100, 0, 0),
	"mixamorig_RightLeg": Vector3(95, 0, 0),
}
## Hauling a guard over the rail: one arm still on the lip, one dragging down.
const POSE_YANK := {
	"mixamorig_Spine": Vector3(24, -20, 0),
	"mixamorig_LeftArm": Vector3(8, 0, 80),
	"mixamorig_RightArm": Vector3(-30, 0, 30),
	"mixamorig_RightForeArm": Vector3(40, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-40, 0, -6),
	"mixamorig_LeftLeg": Vector3(60, 0, 0),
}

## GROUND: running, creeping, vaulting. GLIDE: the solar wings open. FALL:
## wings folded (or sliding down a paid-out line). AIM: stood on a hook pad,
## the mark on an anchor. ZIP: reeling up the line. HANG: under a lip.
## MANTLE: over a railing onto a deck.
enum Mode { GROUND, GLIDE, FALL, AIM, ZIP, HANG, MANTLE }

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

var mode: int = Mode.GROUND
var vy := 0.0
var dive := 0.0                  ## 0..1, the thumb pushed up in a glide
var flare := 0.0                 ## 0..1, pulled down
var hang_drop := false           ## this FALL is a paid-out line, not folded wings
var home_to: Variant = null      ## a fold-drop is steered onto this (a guard)
var anchor: Dictionary = {}      ## the anchor marked, zipped to or hung from
var aim_list: Array = []         ## {anchor, ang, dist}, left to right
var aim_i := 0
var braking := false
var tight := 0.0                 ## hanging: 0 swung out .. 1 pulled in under the lip
var hang_t := 0.0
var events: Array = []           ## {type, ...}: drained by the director each frame
var _aim_px := 0.0
var _aim_ref := Vector2(0, -1)
var _zip_speed := 0.0
var _land_t := 0.0
var _burst_t := 0.0
var _bank := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_dir := Vector2.ZERO
var _mantle_t := 0.0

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
var _stowed: Node3D
var _wings: Node3D


func _ready() -> void:
	var scn: PackedScene = load("res://assets/runner.glb")
	_model = scn.instantiate()
	_model.rotation.y = MODEL_YAW
	add_child(_model)
	_stowed = _model.find_child("body_stowed", true, false)
	_wings = _model.find_child("body_wings", true, false)
	_set_wings(false)                # stowed on the ground; opened in the shaft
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


func _set_wings(on: bool) -> void:
	if _stowed != null:
		_stowed.visible = not on
	if _wings != null:
		_wings.visible = on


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
	mode = Mode.GROUND
	vy = 0.0
	dive = 0.0
	flare = 0.0
	hang_drop = false
	home_to = null
	anchor = {}
	aim_list = []
	tight = 0.0
	_land_t = 0.0
	_burst_t = 0.0
	_bank = 0.0
	events.clear()
	_set_wings(false)
	_sync_transform()


func right() -> Vector2:
	return Vector2(-heading.y, heading.x)


func airborne() -> bool:
	return mode == Mode.GLIDE or mode == Mode.FALL


func on_line() -> bool:
	return mode == Mode.AIM or mode == Mode.ZIP or mode == Mode.HANG


func head_height() -> float:
	match mode:
		Mode.GLIDE, Mode.FALL:
			return 1.7 if hang_drop else 0.55
		Mode.ZIP, Mode.HANG:
			return 1.7
		Mode.MANTLE:
			return 1.2
	return lerpf(StealthTuning.STAND_HEAD, StealthTuning.CROUCH_HEAD, smoothstep(0.15, 0.9, creep))


func head() -> Vector3:
	return Vector3(pos.x, feet_y + head_height(), pos.y)


func body_top() -> float:
	match mode:
		Mode.GLIDE, Mode.FALL:
			return 2.0 if hang_drop else 0.7
		Mode.ZIP, Mode.HANG:
			return 2.0
		Mode.MANTLE:
			return 1.2
	return lerpf(1.75, 0.92, smoothstep(0.2, 0.9, creep))


func world_pos() -> Vector3:
	return Vector3(pos.x, feet_y, pos.y)


## Where the hands are on the line: hanging, the body is HANG_REACH below them.
func hand_point() -> Vector3:
	return world_pos() + Vector3.UP * StealthTuning.HANG_REACH


func _emit(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type, "mode": mode}
	e.merge(extra)
	events.append(e)


## One frame. `steer_px` is the thumb's sideways drag since the last frame;
## `want_creep` the thumb's pull-down on the ground; `vert` the same drag read
## both ways (+ down, - up) for the wings and the line; `held` whether the
## thumb is on the glass at all.
func move(delta: float, steer_px: float, want_creep: float, vert: float = 0.0,
		held: bool = false) -> void:
	_land_t = maxf(0.0, _land_t - delta)
	_burst_t = maxf(0.0, _burst_t - delta)
	if _land_t > 0.0:
		want_creep = 1.0            # touchdown: knees bent, low, silent
	if mode != Mode.GROUND:
		want_creep = 0.0
	creep = move_toward(creep, want_creep, delta * 6.0)
	var before := pos
	match mode:
		Mode.GLIDE, Mode.FALL:
			_fly(delta, steer_px, vert, held)
		Mode.AIM:
			_aim(delta, steer_px)
		Mode.ZIP:
			_zip(delta, vert, held)
		Mode.HANG:
			_hang(delta, vert, held)
		Mode.MANTLE:
			_mantle(delta)
		_:
			_ground(delta, steer_px, held)
	moved = pos.distance_to(before) if mode == Mode.GROUND else 0.0


func _ground(delta: float, steer_px: float, held: bool) -> void:
	var before := pos
	if knock_t > 0.0:
		knock_t -= delta
		var k := clampf(knock_t / 0.45, 0.0, 1.0)
		pos += _knock_dir * StealthTuning.KNOCKBACK * 2.2 * k * delta
		pos = level.collide(pos, StealthTuning.RADIUS, feet_y, body_top())
		_settle(held)
		_sync_transform()
		return

	if vaulting:
		_step_vault(delta)
		return

	if not running:
		_sync_transform()
		return

	var want := level.heading_at(pos, feet_y)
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
	if not _settle(held):
		return

	var vel := (pos - before) / maxf(delta, 0.0001)
	if vel.length() > 0.3:
		facing = facing.slerp(vel.normalized(), clampf(delta * 10.0, 0.0, 1.0)).normalized()
	_lean = lerpf(_lean, clampf(side / maxf(delta, 0.0001) / StealthTuning.STEER_MAX_SPEED, -1.0, 1.0),
		clampf(delta * 8.0, 0.0, 1.0))

	var stride := lerpf(1.7, 0.75, creep)
	step_phase += pos.distance_to(before) / stride
	_sync_transform()

	# a hook pad underfoot, and something up there to hook: stop and aim
	if level.shaft != null and not level.shaft.pad_at(pos, feet_y).is_empty():
		_try_aim()


## Put the feet on whatever is under them. In the shaft, stepping off an edge
## is a take-off: wings open if the thumb is down, folded if it is not.
## Returns false if we left the ground.
func _settle(held: bool) -> bool:
	var support := level.floor_y(pos, feet_y)
	if support < feet_y - 0.6 and level.in_shaft(pos):
		_take_off(held)
		return false
	feet_y = support
	return true


## Release: clear whatever is straight ahead, if it is low enough to clear.
func try_vault() -> bool:
	if mode != Mode.GROUND or vaulting or knock_t > 0.0 or not running:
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
		# over a railing into the shaft: the vault was a release, so the
		# wings are folded and you drop
		feet_y = maxf(feet_y, _vault_floor)
		_settle(false)
	_sync_transform()


# ---- the wings ---------------------------------------------------------------------
func _take_off(open: bool) -> void:
	mode = Mode.GLIDE if open else Mode.FALL
	hang_drop = false
	vaulting = false
	knock_t = 0.0
	vy = 0.0
	speed = maxf(speed, 4.5) if open else speed
	_lateral = 0.0
	home_to = null
	_set_wings(open)
	_emit("takeoff")
	_sync_transform()


## Release in a glide: fold the wings and drop.
func fold() -> bool:
	if mode != Mode.GLIDE:
		return false
	mode = Mode.FALL
	hang_drop = false
	_set_wings(false)
	_emit("fold")
	return true


## Touch again while dropping: open them.
func unfold() -> bool:
	if mode != Mode.FALL:
		return false
	mode = Mode.GLIDE
	hang_drop = false
	home_to = null
	speed = maxf(speed, 3.0)
	_set_wings(true)
	_emit("unfold")
	return true


## A tap in a thermal: a burst of lift.
func burst() -> void:
	_burst_t = StealthTuning.UPDRAFT_TIME


func _fly(delta: float, steer_px: float, vert: float, held: bool) -> void:
	var open := mode == Mode.GLIDE
	# banking: the thumb's sideways drag, spent as a turn rate
	_lateral += steer_px * StealthTuning.GLIDE_TURN_PER_PX
	var cap := StealthTuning.GLIDE_TURN_RATE * delta
	var turn := clampf(_lateral, -cap, cap)
	_lateral -= turn
	if open:
		heading = heading.rotated(turn).normalized()
	else:
		_lateral = 0.0
		turn = 0.0
	_bank = lerpf(_bank, clampf(turn / maxf(cap, 0.0001), -1.0, 1.0), clampf(delta * 5.0, 0.0, 1.0))
	if level.shaft != null:
		heading = level.shaft.steer(pos, feet_y, heading, delta)
	dive = clampf(-vert, 0.0, 1.0) if held and open else 0.0
	flare = clampf(vert, 0.0, 1.0) if held and open else 0.0
	var lift := level.shaft.updraft(pos, feet_y) if level.shaft != null else 0.0
	if open:
		var fwd := StealthTuning.GLIDE_SPEED + (StealthTuning.DIVE_SPEED - StealthTuning.GLIDE_SPEED) * dive \
			- (StealthTuning.GLIDE_SPEED - StealthTuning.FLARE_SPEED) * flare
		var sink := lerpf(StealthTuning.GLIDE_SINK, StealthTuning.DIVE_SINK, dive)
		sink = lerpf(sink, StealthTuning.FLARE_SINK, flare)
		var want_vy := sink + lift
		if _burst_t > 0.0:
			want_vy = maxf(want_vy, StealthTuning.UPDRAFT_BURST)
		speed = lerpf(speed, fwd, clampf(delta * 1.8, 0.0, 1.0))
		vy = lerpf(vy, want_vy, clampf(delta * (4.0 if dive > 0.5 else 2.4), 0.0, 1.0))
	else:
		speed = move_toward(speed, 0.0, delta * 7.0)
		var cap_fall := StealthTuning.HANG_DROP_FALL if hang_drop else StealthTuning.FOLD_MAX_FALL
		vy = maxf(vy - StealthTuning.FOLD_GRAVITY * delta, -cap_fall)
		if level.shaft != null and level.shaft.fan_blocks(pos, feet_y):
			unfold()                 # the fan's blast throws the wings open
			_emit("blown")
	var step := heading * speed * delta
	if home_to != null and mode == Mode.FALL:
		step += ((home_to as Vector2) - pos).limit_length(StealthTuning.AERIAL_HOMING * delta)
	pos = level.collide(pos + step, StealthTuning.RADIUS, feet_y, body_top())
	# a deck edge caught within a hand's height counts as a landing
	var floor_here := level.floor_below(pos, feet_y + 0.35)
	feet_y += vy * delta
	if feet_y <= floor_here:
		_land(floor_here)
		return
	facing = heading
	_sync_transform()


func _land(y: float) -> void:
	var impact := -vy
	feet_y = y
	mode = Mode.GROUND
	hang_drop = false
	vy = 0.0
	dive = 0.0
	flare = 0.0
	home_to = null
	_land_t = StealthTuning.LAND_CROUCH
	creep = 1.0
	speed = minf(speed, StealthTuning.JOG_SPEED * StealthTuning.CREEP_SPEED_FRAC)
	_lateral = 0.0
	_bank = 0.0
	_set_wings(false)
	_emit("land", {"impact": impact})
	_sync_transform()


## CQC has the body for an aerial takedown: it ends on the deck, crouched.
func finish_aerial(y: float) -> void:
	_land(y)
	events.pop_back()                # the takedown makes its own noise, or none


# ---- the snap-hook -----------------------------------------------------------------
func _try_aim() -> void:
	var list := level.shaft.aim_candidates(pos, feet_y, facing)
	if list.is_empty():
		return
	mode = Mode.AIM
	_aim_ref = facing
	aim_list = list
	aim_i = 0
	var best := INF
	for i in list.size():
		if absf(float(list[i]["ang"])) < best:
			best = absf(float(list[i]["ang"]))
			aim_i = i
	anchor = aim_list[aim_i]["anchor"]
	_aim_px = 0.0
	speed = 0.0
	_emit("aim")


func _aim(delta: float, steer_px: float) -> void:
	speed = 0.0
	var list := level.shaft.aim_candidates(pos, feet_y, _aim_ref)
	if list.is_empty():
		mode = Mode.GROUND
		anchor = {}
		_emit("mode")
		return
	var keep := -1
	for i in list.size():
		if is_same(list[i]["anchor"], anchor):
			keep = i
	aim_list = list
	aim_i = keep if keep >= 0 else clampi(aim_i, 0, list.size() - 1)
	_aim_px += steer_px
	while _aim_px >= StealthTuning.AIM_STEP_PX:
		_aim_px -= StealthTuning.AIM_STEP_PX
		aim_i = mini(aim_i + 1, aim_list.size() - 1)
	while _aim_px <= -StealthTuning.AIM_STEP_PX:
		_aim_px += StealthTuning.AIM_STEP_PX
		aim_i = maxi(aim_i - 1, 0)
	anchor = aim_list[aim_i]["anchor"]
	var at: Vector3 = anchor["pos"]
	var to := Vector2(at.x - pos.x, at.z - pos.y)
	if to.length() > 0.1:
		facing = facing.slerp(to.normalized(), clampf(delta * 8.0, 0.0, 1.0)).normalized()
		heading = facing
	_sync_transform()


## Release on a pad: fire at the marked anchor and start reeling.
func fire() -> bool:
	if mode != Mode.AIM or anchor.is_empty():
		return false
	mode = Mode.ZIP
	_zip_speed = 2.0
	braking = false
	_emit("fire")
	return true


func _zip(delta: float, vert: float, held: bool) -> void:
	braking = held and vert > 0.35
	var want := 0.0 if braking else StealthTuning.HOOK_SPEED
	_zip_speed = move_toward(_zip_speed, want, delta * (34.0 if braking else 18.0))
	var hand := hand_point()
	var at: Vector3 = anchor["pos"]
	var to := at - hand
	var d := to.length()
	var stepv := minf(_zip_speed * delta, d)
	hand += to / maxf(d, 0.0001) * stepv
	pos = Vector2(hand.x, hand.z)
	feet_y = hand.y - StealthTuning.HANG_REACH
	var flat := Vector2(to.x, to.z)
	if flat.length() > 0.2:
		facing = facing.slerp(flat.normalized(), clampf(delta * 6.0, 0.0, 1.0)).normalized()
	if d - stepv < 0.03:
		_arrive()
	_sync_transform()


func _arrive() -> void:
	if anchor["kind"] == "rail":
		_start_mantle(anchor["land"], -(anchor["out"] as Vector2))
		return
	mode = Mode.HANG
	hang_t = 0.0
	tight = 1.0                      # the swing carries you in under it first
	_emit("hang")


func _hang(delta: float, vert: float, held: bool) -> void:
	hang_t += delta
	var want := 1.0 if hang_t < StealthTuning.HANG_GRACE else 0.0
	if held and vert > 0.3:
		want = 1.0
	tight = move_toward(tight, want, delta * 3.5)
	if held and vert < -0.55 and hang_t > 0.2:
		climb()
		return
	var out: Vector2 = anchor["out"]
	var at: Vector3 = anchor["pos"]
	pos = Vector2(at.x, at.z) + out * lerpf(StealthTuning.HANG_OUT, -StealthTuning.HANG_IN, tight)
	feet_y = at.y - StealthTuning.HANG_REACH
	facing = -out
	heading = facing
	_sync_transform()


## Push up while hanging: over the rail onto the deck — behind whoever is
## leaning on it.
func climb() -> void:
	if mode != Mode.HANG:
		return
	_start_mantle(anchor["climb"], -(anchor["out"] as Vector2))


## Release while hanging: let the line pay out and drop to the ledge below.
func drop() -> bool:
	if mode != Mode.HANG:
		return false
	mode = Mode.FALL
	hang_drop = true
	vy = 0.0
	speed = 0.0
	anchor = {}
	_emit("drop")
	return true


func _start_mantle(to: Vector3, dir: Vector2) -> void:
	mode = Mode.MANTLE
	_mantle_from = world_pos()
	_mantle_to = to
	_mantle_dir = dir.normalized()
	_mantle_t = 0.0
	_emit("mantle")


func _mantle(delta: float) -> void:
	_mantle_t += delta
	var t := clampf(_mantle_t / StealthTuning.MANTLE_TIME, 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var p := _mantle_from.lerp(_mantle_to, e)
	p.y = lerpf(_mantle_from.y, _mantle_to.y, minf(1.0, t * 1.6)) + sin(PI * t) * 0.45
	pos = Vector2(p.x, p.z)
	feet_y = p.y
	facing = _mantle_dir
	heading = _mantle_dir
	if t >= 1.0:
		mode = Mode.GROUND
		feet_y = _mantle_to.y
		speed = 0.0
		_land_t = 0.5
		creep = 1.0
		anchor = {}
		tight = 0.0
		_emit("mode")
	_sync_transform()


# ---- contact ------------------------------------------------------------------------
## The laser this body is breaking right now, if any. A vault is in the air.
func laser_contact() -> Variant:
	if vaulting or mode == Mode.MANTLE:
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


## Upright on the ground and on the line; laid out along the heading with the
## wings open, banked into the turn, pitched up to flare and down to dive.
func _sync_transform() -> void:
	var yaw := atan2(-facing.x, -facing.y)
	var b := Basis(Vector3.UP, yaw)
	var origin := world_pos()
	if airborne() and not hang_drop:
		var pitch := deg_to_rad(18.0)
		if mode == Mode.GLIDE:
			pitch = deg_to_rad(lerpf(74.0, 98.0, dive) - 30.0 * flare)
		b = b * Basis(Vector3.FORWARD, _bank * 0.55) * Basis(Vector3.RIGHT, -pitch)
		# pivot about the hips, which ride a little above the "feet" point
		origin = origin + Vector3.UP * 0.45 - b * Vector3(0, 1.0, 0)
	elif mode == Mode.GROUND or mode == Mode.AIM:
		b = b * Basis(Vector3.FORWARD, -_lean * 0.12)
	global_transform = Transform3D(b, origin)


## Animate in game time; the CQC overlay blends in REAL time so a pose lands
## crisply even at 15% speed.
func animate(delta: float, real_dt: float) -> void:
	var on_feet := mode == Mode.GROUND or mode == Mode.AIM
	var still := not running or (speed < 0.2 and not vaulting) or mode == Mode.AIM
	_tree.set("parameters/blend/blend_amount", smoothstep(0.1, 0.85, creep))
	var rate := 1.0
	if running:
		rate = clampf(speed / lerpf(StealthTuning.JOG_SPEED, StealthTuning.JOG_SPEED * 0.4, creep), 0.35, 1.4)
		if blocked_ahead:
			rate *= 0.5
	_tree.set("parameters/scale/scale", rate)
	_tree.advance(delta if on_feet else 0.0)

	match mode:
		Mode.GLIDE:
			rig.apply(Runner.POSE_SKYDIVE, 1.0)
			if dive > 0.02:
				rig.apply(Runner.POSE_DIVE, dive)
			if flare > 0.02:
				rig.apply(Runner.POSE_OPEN, flare * 0.8)
		Mode.FALL:
			rig.apply(POSE_HANG if hang_drop else Runner.POSE_DIVE, 1.0)
		Mode.ZIP:
			rig.apply(POSE_ZIP, 1.0)
		Mode.HANG:
			rig.apply(POSE_HANG, 1.0)
			rig.apply(POSE_TIGHT, tight)
		Mode.MANTLE:
			rig.apply(POSE_VAULT, sin(PI * clampf(_mantle_t / StealthTuning.MANTLE_TIME, 0.0, 1.0)))
		_:
			if still and overlay.is_empty():
				rig.apply(POSE_READY, 1.0)
			if mode == Mode.AIM:
				rig.apply(POSE_AIM, 1.0)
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
