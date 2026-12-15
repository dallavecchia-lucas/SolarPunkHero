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
## In the well the same thumb flies and climbs (spec §6). Step off an edge
## and the solar wings open: drag sideways banks, pull down flares to a
## near-hover, push up tucks into a dive, release folds them and you drop
## (touch again to open). Stand on a hook pad and the snap-hook comes up on its
## one anchor: release or tap fires and reels you up; on the line, pull down
## brakes; under a lip, hold to hang tight out of sight, and push up or let
## go to climb over.
##
## The intersection's crossing is the runner's, and the director drives it:
## LEAP is the somersault through the doorway and the hover over the well,
## DIVE the dive back out through another doorway.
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
## MANTLE: over a railing onto a deck. LEAP: the intersection's somersault
## through the doorway, and the weightless hover over the well that follows.
## DIVE: the dive out of it through a doorway.
enum Mode { GROUND, GLIDE, FALL, AIM, ZIP, HANG, MANTLE, LEAP, DIVE }

## The intersection belongs to the runner, and so do its moves: LEAP is the
## somersault through the doorway and the weightless hover over the well, DIVE
## the dive back out through another doorway. Both are the runner's own pose
## tables and its full turn about the hips; the director places the body each
## frame (in REAL seconds), so they land crisply while the world is slowed.
const HIP_H := Runner.HEIGHT * 0.56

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
var home_to: Variant = null      ## a fold-drop is steered onto this (a guard)
var anchor: Dictionary = {}      ## the anchor marked, zipped to or hung from
var aim_list: Array = []         ## {anchor, ang, dist}, left to right
var aim_i := 0
var braking := false
var tight := 0.0                 ## hanging: 0 swung out .. 1 pulled in under the lip
var hang_t := 0.0
var events: Array = []           ## {type, ...}: drained by the director each frame
var _zip_speed := 0.0
var _land_t := 0.0
var _burst_t := 0.0
var _bank := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_dir := Vector2.ZERO
var _mantle_t := 0.0
var flip := 0.0                  ## LEAP: how far through the somersault (1 = hanging, wings out)
var _leap_xf := Transform3D()    ## LEAP / DIVE: where the director has put the body
var dive_t := 0.0                ## DIVE: how far through the dive out, 0..1
var boost := 0.0                 ## the run-in to a doorway: 0 jog .. 1 sprint
var _auto_open_y := -INF         ## dropped into the well: the wings open below this
var _zip_max := StealthTuning.HOOK_SPEED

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
	home_to = null
	anchor = {}
	aim_list = []
	tight = 0.0
	_land_t = 0.0
	_burst_t = 0.0
	_bank = 0.0
	flip = 0.0
	dive_t = 0.0
	boost = 0.0
	_auto_open_y = -INF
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
			return 0.55
		Mode.ZIP, Mode.HANG:
			return 1.7
		Mode.MANTLE:
			return 1.2
		Mode.LEAP, Mode.DIVE:
			return 1.0
	return lerpf(StealthTuning.STAND_HEAD, StealthTuning.CROUCH_HEAD, smoothstep(0.15, 0.9, creep))


func head() -> Vector3:
	return Vector3(pos.x, feet_y + head_height(), pos.y)


func body_top() -> float:
	match mode:
		Mode.GLIDE, Mode.FALL:
			return 0.7
		Mode.ZIP, Mode.HANG:
			return 2.0
		Mode.MANTLE:
			return 1.2
		Mode.LEAP, Mode.DIVE:
			return 1.4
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
			_aim(delta)
		Mode.ZIP:
			_zip(delta, vert, held)
		Mode.HANG:
			_hang(delta, vert, held)
		Mode.MANTLE:
			_mantle(delta)
		Mode.LEAP, Mode.DIVE:
			pass                     # the director places it, in real time
		_:
			_ground(delta, steer_px)
	moved = pos.distance_to(before) if mode == Mode.GROUND else 0.0


func _ground(delta: float, steer_px: float) -> void:
	var before := pos
	if knock_t > 0.0:
		knock_t -= delta
		var k := clampf(knock_t / 0.45, 0.0, 1.0)
		pos += _knock_dir * StealthTuning.KNOCKBACK * 2.2 * k * delta
		pos = level.collide(pos, StealthTuning.RADIUS, feet_y, body_top())
		_settle(before)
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

	var target := StealthTuning.JOG_SPEED * lerpf(1.0, StealthTuning.CREEP_SPEED_FRAC, creep) \
		* lerpf(1.0, StealthTuning.SPRINT_MULT, boost * (1.0 - creep))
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
	if not _settle(before):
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
## is a take-off — or not, by the deck stepped off (`from` is where the feet
## were): the descent's decks open the wings, the catwalk's hatch drops you
## folded, and the climb's decks do not let you off at all: their edge is as
## good as a wall. A vault over a railing is a drop.
## Returns false if we left the ground.
func _settle(from: Vector2, vault: bool = false) -> bool:
	var support := level.floor_y(pos, feet_y)
	if support < feet_y - 0.6 and level.in_shaft(pos):
		var how := level.shaft.launch_from(from, feet_y)
		if how == "":
			pos = from
			speed = 0.0
			return true
		_take_off(how == "glide" and not vault)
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
		_settle(_vault_from, true)
	_sync_transform()


# ---- the wings ---------------------------------------------------------------------
func _take_off(open: bool) -> void:
	mode = Mode.GLIDE if open else Mode.FALL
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
	_set_wings(false)
	_emit("fold")
	return true


## Touch again while dropping: open them.
func unfold() -> bool:
	if mode != Mode.FALL:
		return false
	mode = Mode.GLIDE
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
		vy = maxf(vy - StealthTuning.FOLD_GRAVITY * delta, -StealthTuning.FOLD_MAX_FALL)
		if feet_y < _auto_open_y:
			_auto_open_y = -INF
			unfold()                 # dropped into the well: clear of the floor, the wings snap open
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
## A hook pad underfoot with its anchor open: stop and lock on to it.
func _try_aim() -> void:
	var list := level.shaft.aim_candidates(pos, feet_y, facing)
	if list.is_empty():
		return
	mode = Mode.AIM
	aim_list = list
	aim_i = 0
	anchor = list[0]["anchor"]
	speed = 0.0
	_emit("aim")


func _aim(delta: float) -> void:
	speed = 0.0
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
	_zip_max = _reel_speed(anchor)
	braking = false
	_emit("fire")
	return true


## A long line reels faster, so no line takes much over three seconds.
func _reel_speed(a: Dictionary) -> float:
	return maxf(StealthTuning.HOOK_SPEED, hand_point().distance_to(a["pos"]) / StealthTuning.REEL_TIME)


func _zip(delta: float, vert: float, held: bool) -> void:
	braking = held and vert > 0.35
	var want := 0.0 if braking else _zip_max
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
	# tucked in under the lip while the thumb is on the glass (and for a
	# moment after arriving); swung out, in plain view, when it is not
	var want := 1.0 if held or hang_t < StealthTuning.HANG_GRACE else 0.0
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


## Lift (or push up) while hanging: over the rail onto the deck — behind
## whoever is leaning on it. Up is the only way off a hang: the climb never
## drops you back into the pipe.
func climb() -> void:
	if mode != Mode.HANG:
		return
	_start_mantle(anchor["climb"], -(anchor["out"] as Vector2))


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


# ---- the intersection ---------------------------------------------------------------
## The somersault and the hover. `xf` is the body's frame (feet at the origin,
## facing -Z) and `p` how far through the flip: the director moves both.
func set_leap(xf: Transform3D, p: float) -> void:
	if mode != Mode.LEAP:
		mode = Mode.LEAP
		vaulting = false
		knock_t = 0.0
		speed = 0.0
		creep = 0.0
		_lateral = 0.0
		anchor = {}
		_set_wings(false)
		_emit("leap")
	flip = clampf(p, 0.0, 1.0)
	_place_frame(xf)
	# the wings come out on the landing, not on the way over (the runner's rule)
	if flip >= 0.96 and _wings != null and not _wings.visible:
		_set_wings(true)


## The dive out through a doorway: fold, spear out, swing the legs under.
func set_dive(xf: Transform3D, t: float) -> void:
	if mode != Mode.DIVE:
		mode = Mode.DIVE
		_emit("dive")
	dive_t = clampf(t, 0.0, 1.0)
	if dive_t >= 0.14 and _wings != null and _wings.visible:
		_set_wings(false)
	_place_frame(xf)


func _place_frame(xf: Transform3D) -> void:
	_leap_xf = xf
	pos = Vector2(xf.origin.x, xf.origin.z)
	feet_y = xf.origin.y
	var f := Vector2(-xf.basis.z.x, -xf.basis.z.z)
	if f.length() > 0.2:
		facing = f.normalized()
		heading = facing
	_sync_transform()


## The dive has put her feet on the deck: running, out through the doorway.
func land_running(at: Vector3, dir: Vector2) -> void:
	mode = Mode.GROUND
	pos = Vector2(at.x, at.z)
	feet_y = at.y
	heading = dir.normalized()
	facing = heading
	speed = StealthTuning.JOG_SPEED
	running = true
	creep = 0.0
	_lateral = 0.0
	_set_wings(false)
	_emit("land", {"impact": 0.0})
	_sync_transform()


## UP: the hook, thrown from the hover at the first anchor up the pipe, and
## the reel takes over.
func hook_to(a: Dictionary) -> void:
	anchor = a
	mode = Mode.ZIP
	_zip_speed = 5.0
	_zip_max = _reel_speed(a)
	braking = false
	_set_wings(false)
	_emit("fire")


## Dropping from the hover, before the wings snap open on their own.
func auto_opening() -> bool:
	return mode == Mode.FALL and _auto_open_y > -INF


## DOWN: folded, straight down the well, and the wings snap open once she is
## clear of the chamber's floor.
func drop_into_well(dir: Vector2) -> void:
	heading = dir.normalized()
	facing = heading
	speed = 2.0
	_take_off(false)
	vy = -3.0
	_auto_open_y = StealthTuning.DROP_OPEN_Y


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
	if mode == Mode.LEAP or mode == Mode.DIVE:
		_sync_runner_move()
		return
	var yaw := atan2(-facing.x, -facing.y)
	var b := Basis(Vector3.UP, yaw)
	var origin := world_pos()
	if airborne():
		var pitch := deg_to_rad(18.0)
		if mode == Mode.GLIDE:
			pitch = deg_to_rad(lerpf(74.0, 98.0, dive) - 30.0 * flare)
		b = b * Basis(Vector3.FORWARD, _bank * 0.55) * Basis(Vector3.RIGHT, -pitch)
		# pivot about the hips, which ride a little above the "feet" point
		origin = origin + Vector3.UP * 0.45 - b * Vector3(0, 1.0, 0)
	elif mode == Mode.GROUND or mode == Mode.AIM:
		b = b * Basis(Vector3.FORWARD, -_lean * 0.12)
	global_transform = Transform3D(b, origin)


## The runner's two moves, taken about the HIPS (the model's origin is its
## soles, and turning there swings the whole body round on a two-metre arc).
## The somersault: one full forward turn, slow at the set, fast through the
## tuck, slow again opening out. The dive: pitched out to 74 degrees and back,
## so the net rotation is nothing.
func _sync_runner_move() -> void:
	var turn: Basis
	if mode == Mode.LEAP:
		var spin_t := clampf((flip - 0.10) / 0.80, 0.0, 1.0)
		var spun := spin_t * spin_t * spin_t * (spin_t * (spin_t * 6.0 - 15.0) + 10.0)
		turn = Basis(Vector3.RIGHT, -TAU * spun)
	else:
		var pitch := -deg_to_rad(74.0)
		if dive_t < 0.58:
			pitch *= smoothstep(0.0, 0.26, dive_t)
		else:
			pitch *= 1.0 - smoothstep(0.58, 0.94, dive_t)
		turn = Basis(Vector3.RIGHT, pitch)
	var b := _leap_xf.basis
	var pivot := Vector3(0, HIP_H, 0)
	global_transform = Transform3D(b * turn, _leap_xf.origin + b * (pivot - turn * pivot))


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
			rig.apply(Runner.POSE_DIVE, 1.0)
		Mode.ZIP:
			rig.apply(POSE_ZIP, 1.0)
		Mode.HANG:
			rig.apply(POSE_HANG, 1.0)
			rig.apply(POSE_TIGHT, tight)
		Mode.MANTLE:
			rig.apply(POSE_VAULT, sin(PI * clampf(_mantle_t / StealthTuning.MANTLE_TIME, 0.0, 1.0)))
		Mode.LEAP:
			_pose_leap()
		Mode.DIVE:
			_pose_dive()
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


## The runner's somersault, phase by phase: set, snap into the ball, hold it
## through the fast turn, kick out — and open into the runner's hover, wings
## spread.
func _pose_leap() -> void:
	var t := flip
	var from: Dictionary
	var to: Dictionary
	var k: float
	if t < 0.14:
		from = Runner.POSE_LAUNCH
		to = Runner.POSE_LAUNCH
		k = 0.0
	elif t < 0.34:
		from = Runner.POSE_LAUNCH
		to = Runner.POSE_TUCK
		k = (t - 0.14) / 0.20
	elif t < 0.54:
		from = Runner.POSE_TUCK
		to = Runner.POSE_TUCK
		k = 0.0
	elif t < 0.76:
		from = Runner.POSE_TUCK
		to = Runner.POSE_OPEN
		k = (t - 0.54) / 0.22
	else:
		from = Runner.POSE_OPEN
		to = Runner.POSE_ASCEND
		k = (t - 0.76) / 0.24
	k = k * k * (3.0 - 2.0 * k)
	rig.apply(PoseRig.mix(from, to, k), 1.0)


## The runner's dive out of a crossing: from the hover into the dive, held
## out through the doorway, the legs swung under, and onto the run.
func _pose_dive() -> void:
	var t := dive_t
	var from: Dictionary
	var to: Dictionary
	var k: float
	if t < 0.26:
		from = Runner.POSE_ASCEND
		to = Runner.POSE_DIVE
		k = t / 0.26
	elif t < 0.58:
		from = Runner.POSE_DIVE
		to = Runner.POSE_DIVE
		k = 0.0
	elif t < 0.86:
		from = Runner.POSE_DIVE
		to = Runner.POSE_LAND
		k = (t - 0.58) / 0.28
	else:
		from = Runner.POSE_LAND
		to = {}
		k = (t - 0.86) / 0.14
	k = k * k * (3.0 - 2.0 * k)
	rig.apply(PoseRig.mix(from, to, k), 1.0)


func vault_progress() -> float:
	return clampf(_vault_t / StealthTuning.VAULT_TIME, 0.0, 1.0) if vaulting else 0.0
