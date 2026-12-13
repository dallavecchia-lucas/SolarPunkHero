class_name Runner
extends Node3D
## The player character: the fused Meshy model (assets/runner.glb).
##
## The two source exports were the same Mixamo rig with the solar wings stowed
## and deployed, so tools/merge_runner.py fused them onto ONE armature. Here
## that pays off: switching between hallway and shaft is a visibility flip on
## two meshes that share a skeleton, with no second model to keep in sync.
##
## The shafts need poses the model does not ship — a skydive arch and a
## grapple-hauled ascent — so those are authored here as bone deltas over the
## rest pose rather than as animation clips.

enum Pose { RUN, SKYDIVE, ASCEND }

const AHEAD := 3.2       ## distance in front of the camera, along travel
const MODEL_YAW := PI    ## glTF faces +Z, Godot faces -Z
const HEIGHT := 1.7      ## the model stands this tall, origin at its soles

## Belly-to-earth skydive: arched back, arms out and bent up, knees bent.
const POSE_SKYDIVE := {
	"mixamorig_Hips": Vector3(-18, 0, 0),
	"mixamorig_Spine": Vector3(-7, 0, 0),
	"mixamorig_Spine1": Vector3(-7, 0, 0),
	"mixamorig_Spine2": Vector3(-5, 0, 0),
	"mixamorig_Neck": Vector3(-20, 0, 0),
	"mixamorig_LeftShoulder": Vector3(0, 0, -12),
	"mixamorig_RightShoulder": Vector3(0, 0, 12),
	"mixamorig_LeftArm": Vector3(-28, 0, -26),
	"mixamorig_RightArm": Vector3(-28, 0, 26),
	"mixamorig_LeftForeArm": Vector3(-34, 0, 0),
	"mixamorig_RightForeArm": Vector3(-34, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(18, 0, -14),
	"mixamorig_RightUpLeg": Vector3(18, 0, 14),
	"mixamorig_LeftLeg": Vector3(-55, 0, 0),
	"mixamorig_RightLeg": Vector3(-55, 0, 0),
}

## Hauled upward by the grapple, back to the floor: one arm thrown toward the
## line, the other trailing, legs loose — the pose in the concept art.
const POSE_ASCEND := {
	"mixamorig_Hips": Vector3(14, 0, 0),
	"mixamorig_Spine": Vector3(6, 0, 0),
	"mixamorig_Spine1": Vector3(6, 0, 0),
	"mixamorig_Spine2": Vector3(4, 0, 0),
	"mixamorig_Neck": Vector3(18, 0, 0),
	"mixamorig_RightShoulder": Vector3(0, 0, 18),
	"mixamorig_RightArm": Vector3(-20, 0, 52),
	"mixamorig_RightForeArm": Vector3(-12, 0, 0),
	"mixamorig_LeftShoulder": Vector3(0, 0, -8),
	"mixamorig_LeftArm": Vector3(25, 0, -28),
	"mixamorig_LeftForeArm": Vector3(-38, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-46, 0, -12),
	"mixamorig_RightUpLeg": Vector3(-22, 0, 10),
	"mixamorig_LeftLeg": Vector3(72, 0, 0),
	"mixamorig_RightLeg": Vector3(44, 0, 0),
}

## Tilt off the travel axis, degrees. Without it a diver aligned with a tube
## read end-on just looks like someone standing up.
const TILT := {Pose.RUN: 0.0, Pose.SKYDIVE: 16.0, Pose.ASCEND: -24.0}

const POSE_BLEND := 0.55   ## seconds to open or stow the wings
const VAULT_TIME := 1.6    ## seconds for the somersault into a crossing
const DIVE_TIME := 1.35    ## seconds for the dive back out of one

## The vault, authored as four held shapes rather than a stock clip. A library
## tumble reads as falling over in mid-air; this is a takeoff, a tucked
## rotation, an opening-out and a settle, which is what a somersault actually
## is. The body's rotation is driven alongside it in step().
## The set: a tall, proud take-off. Chest open, arms thrown overhead, trail leg
## left behind — the shape a gymnast holds for the instant before they leave
## the floor. Read from behind it is a long vertical silhouette.
const POSE_LAUNCH := {
	"mixamorig_Hips": Vector3(-20, 0, 0),
	"mixamorig_Spine": Vector3(-14, 0, 0),
	"mixamorig_Spine1": Vector3(-12, 0, 0),
	"mixamorig_Spine2": Vector3(-8, 0, 0),
	"mixamorig_Neck": Vector3(18, 0, 0),
	"mixamorig_LeftArm": Vector3(16, 0, -104),
	"mixamorig_RightArm": Vector3(16, 0, 104),
	"mixamorig_LeftForeArm": Vector3(-8, 0, 0),
	"mixamorig_RightForeArm": Vector3(-8, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(18, 0, -6),
	"mixamorig_RightUpLeg": Vector3(-26, 0, 6),
	"mixamorig_LeftLeg": Vector3(-26, 0, 0),
	"mixamorig_RightLeg": Vector3(34, 0, 0),
}
## The ball. Knees to the chest, heels to the seat, arms wrapped round the
## shins, chin tucked. The old tuck left the limbs splayed, which from a chase
## camera is indistinguishable from falling over — this one is a sphere.
const POSE_TUCK := {
	"mixamorig_Hips": Vector3(58, 0, 0),
	"mixamorig_Spine": Vector3(30, 0, 0),
	"mixamorig_Spine1": Vector3(28, 0, 0),
	"mixamorig_Spine2": Vector3(20, 0, 0),
	"mixamorig_Neck": Vector3(32, 0, 0),
	"mixamorig_LeftArm": Vector3(48, 0, -10),
	"mixamorig_RightArm": Vector3(48, 0, 10),
	"mixamorig_LeftForeArm": Vector3(-142, 0, 0),
	"mixamorig_RightForeArm": Vector3(-142, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-126, 0, -8),
	"mixamorig_RightUpLeg": Vector3(-126, 0, 8),
	"mixamorig_LeftLeg": Vector3(144, 0, 0),
	"mixamorig_RightLeg": Vector3(144, 0, 0),
}
## The kick-out: everything thrown wide at once, the moment that sells the
## height. Arms swept back and level, legs long and slightly split.
const POSE_OPEN := {
	"mixamorig_Hips": Vector3(-24, 0, 0),
	"mixamorig_Spine": Vector3(-14, 0, 0),
	"mixamorig_Spine1": Vector3(-10, 0, 0),
	"mixamorig_Neck": Vector3(-18, 0, 0),
	"mixamorig_LeftArm": Vector3(-20, 0, -82),
	"mixamorig_RightArm": Vector3(-20, 0, 82),
	"mixamorig_LeftForeArm": Vector3(-6, 0, 0),
	"mixamorig_RightForeArm": Vector3(-6, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(14, 0, -20),
	"mixamorig_RightUpLeg": Vector3(4, 0, 20),
	"mixamorig_LeftLeg": Vector3(-22, 0, 0),
	"mixamorig_RightLeg": Vector3(-38, 0, 0),
}

## Leaving a crossing, mirrored from the vault. Suspended over the well the
## runner is weightless with the wings out; it folds them, spears along the
## doorway it picked, then swings its legs under and lands running. Without
## this the pose simply flipped to RUN and the runner pedalled through the
## air for two seconds on the way out.
## Arms swept back against the ribs, legs straight and together behind. From
## the chase camera that is a narrow arrow, which is the whole point — an
## open-limbed dive seen end-on is indistinguishable from standing about.
const POSE_DIVE := {
	"mixamorig_Hips": Vector3(-6, 0, 0),
	"mixamorig_Spine": Vector3(-16, 0, 0),
	"mixamorig_Spine1": Vector3(-12, 0, 0),
	"mixamorig_Neck": Vector3(-30, 0, 0),
	"mixamorig_LeftArm": Vector3(0, 0, -58),
	"mixamorig_RightArm": Vector3(0, 0, 58),
	"mixamorig_LeftForeArm": Vector3(-18, 0, 0),
	"mixamorig_RightForeArm": Vector3(-18, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(26, 0, -3),
	"mixamorig_RightUpLeg": Vector3(26, 0, 3),
	"mixamorig_LeftLeg": Vector3(-10, 0, 0),
	"mixamorig_RightLeg": Vector3(-18, 0, 0),
}
## Feet planted, knees loaded, one arm down to catch the landing.
const POSE_LAND := {
	"mixamorig_Hips": Vector3(24, 0, 0),
	"mixamorig_Spine": Vector3(16, 0, 0),
	"mixamorig_Spine1": Vector3(10, 0, 0),
	"mixamorig_Neck": Vector3(-16, 0, 0),
	"mixamorig_LeftArm": Vector3(-12, 0, -76),
	"mixamorig_RightArm": Vector3(28, 0, 38),
	"mixamorig_LeftForeArm": Vector3(-26, 0, 0),
	"mixamorig_RightForeArm": Vector3(-62, 0, 0),
	"mixamorig_LeftUpLeg": Vector3(-54, 0, -11),
	"mixamorig_RightUpLeg": Vector3(-32, 0, 11),
	"mixamorig_LeftLeg": Vector3(76, 0, 0),
	"mixamorig_RightLeg": Vector3(52, 0, 0),
}

var pose: int = Pose.RUN
var _blend := 1.0          ## 0 = still in the old pose, 1 = fully in `pose`
var _mesh_swapped := true
var _vaulting := false     ## the authored somersault owns the body while true
var _vault_t := 0.0
var _vault_driven := false ## advanced by drive_vault() rather than by delta
var _diving := false       ## the authored exit owns the body while true
var _dive_t := 0.0
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _stowed: MeshInstance3D
var _wings: MeshInstance3D
var _model: Node3D
var _t := 0.0


func _ready() -> void:
	var scn: PackedScene = load("res://assets/runner.glb")
	_model = scn.instantiate()
	_model.rotation.y = MODEL_YAW
	add_child(_model)

	# A hero light riding the camera side of the rig. The world's key light
	# comes from above, which is fine in the hall but turns the runner into a
	# silhouette in a shaft — climbing means the camera looks at their
	# underside, falling means they are backlit by the furnace.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.4, 1.3, 1.8)
	fill.light_energy = 1.9
	fill.omni_range = 5.0
	fill.light_color = Color8(255, 236, 214)
	fill.shadow_enabled = false
	add_child(fill)

	_skeleton = _model.find_child("Skeleton3D", true, false)
	_anim = _model.find_child("AnimationPlayer", true, false)
	_stowed = _model.find_child("body_stowed", true, false)
	_wings = _model.find_child("body_wings", true, false)

	# glTF clips import without looping, so "Running" played once and then
	# stopped — the runner slid along frozen in the last frame of its stride.
	for clip in ["Running", "Walking"]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	set_pose(Pose.RUN, true)


## Throw the vault into an intersection: a full forward somersault, tucked.
## It owns the skeleton until it finishes and then hands over to `after`.
## A `driven` vault ignores the clock and is advanced by drive_vault() instead,
## so the flip can be pinned to a distance rather than to a duration.
func vault(after: int, driven: bool = false) -> void:
	_vaulting = true
	_vault_t = 0.0
	_vault_driven = driven
	pose = after
	_blend = 1.0
	_mesh_swapped = true
	_stowed.visible = true          # somersault with the wings stowed...
	_wings.visible = false
	_anim.stop()


## Advance a driven vault to `p` (0 at the doorway, 1 over the middle). It only
## ever moves forward, so drifting sideways on the way in cannot wind the
## somersault back.
func drive_vault(p: float) -> void:
	if _vaulting and _vault_driven:
		_vault_t = maxf(_vault_t, clampf(p, 0.0, 1.0) * VAULT_TIME)


## Hand a driven vault back to its clock, so it always finishes even if the
## distance that was driving it stops being measured.
func release_vault() -> void:
	_vault_driven = false


## Throw the dive out of a crossing. Owns the skeleton until it lands running.
func dive() -> void:
	_diving = true
	_vaulting = false
	_dive_t = 0.0
	pose = Pose.RUN
	_blend = 1.0
	_mesh_swapped = true
	_anim.stop()


## How far through the dive, 0 at the throw and 1 on the landing. The launch
## uses it to bring the camera and the runner down together.
func dive_progress() -> float:
	if not _diving:
		return 1.0
	return clampf(_dive_t / DIVE_TIME, 0.0, 1.0)


## Change pose. Blended over POSE_BLEND seconds unless `now` is set, because a
## pose that snaps in one frame is exactly the kind of jump that makes a
## transition read as a cut.
func set_pose(next: int, now: bool = false) -> void:
	if next == pose and not now:
		return
	_vaulting = false
	_diving = false
	pose = next
	_blend = 1.0 if now else 0.0
	_mesh_swapped = false
	if now:
		_swap_mesh()
	# the animation keeps running underneath a shaft pose, so there is
	# something to blend FROM
	if pose == Pose.RUN and _anim.current_animation != "Running":
		_anim.play("Running")


func _swap_mesh() -> void:
	var flying := pose != Pose.RUN
	_stowed.visible = not flying
	_wings.visible = flying
	_mesh_swapped = true
	if flying:
		_anim.stop()
	elif _anim.current_animation != "Running":
		_anim.play("Running")


## Extra pitch to add to the camera-aligned rig rotation, in radians.
func tilt() -> float:
	return deg_to_rad(TILT[pose])


func step(delta: float, speed: float) -> void:
	_t += delta

	if _vaulting:
		_step_vault(0.0 if _vault_driven else delta)
		return
	if _diving:
		_step_dive(delta)
		return
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / POSE_BLEND)
		# swap the mesh at the half-way point, where the silhouette is closest
		if not _mesh_swapped and _blend >= 0.5:
			_swap_mesh()
	_anim.speed_scale = clampf(speed / Tuning.BASE_SPEED, 0.6, 2.2)
	if pose == Pose.RUN and _blend >= 1.0:
		return
	var table: Dictionary = POSE_SKYDIVE if pose == Pose.SKYDIVE else POSE_ASCEND
	var weight := _blend if pose != Pose.RUN else 1.0 - _blend
	_apply_pose(table, weight)


## Drive the somersault: four shapes, and a body rotation that carries real
## angular momentum — quick through the tuck, slowing as the limbs open out.
func _step_vault(delta: float) -> void:
	_vault_t += delta
	var t := clampf(_vault_t / VAULT_TIME, 0.0, 1.0)

	var from: Dictionary
	var to: Dictionary
	var k: float
	if t < 0.14:
		from = POSE_LAUNCH            # set — held, so the take-off registers
		to = POSE_LAUNCH
		k = 0.0
	elif t < 0.34:
		from = POSE_LAUNCH            # snap into the ball
		to = POSE_TUCK
		k = (t - 0.14) / 0.20
	elif t < 0.54:
		from = POSE_TUCK              # hold the ball through the fast rotation
		to = POSE_TUCK
		k = 0.0
	elif t < 0.76:
		from = POSE_TUCK              # kick out
		to = POSE_OPEN
		k = (t - 0.54) / 0.22
	else:
		from = POSE_OPEN
		to = POSE_ASCEND
		k = (t - 0.76) / 0.24
	k = k * k * (3.0 - 2.0 * k)
	_apply_pose(_mix_tables(from, to, k), 1.0)

	# One full turn, eased so it is fast tucked and slow opening — and taken
	# about the HIPS. The model's origin is at its feet, so rotating there
	# swings the whole body round on a two-metre arc instead of somersaulting.
	# Angular momentum is conserved, so a tucked body spins FASTER: slow while
	# extended at the set, quick through the ball, slow again on the kick-out.
	# The old curve was fastest at the start, while the limbs were still out,
	# which is why the turn read as being knocked over rather than driven.
	var spin_t := clampf((t - 0.10) / 0.80, 0.0, 1.0)
	var spun: float = spin_t * spin_t * spin_t * (spin_t * (spin_t * 6.0 - 15.0) + 10.0)
	var turn := Basis(Vector3.RIGHT, -TAU * spun)
	var pivot := Vector3(0, HEIGHT * 0.56, 0)   # hips, in model space
	# A somersault that stays at one height reads as a flip, not a jump: lift
	# the body on a ballistic arc that peaks with the tuck, and carry it a
	# little forward, the way a vault off a running take-off actually travels.
	var arc := Vector3(0.0, sin(PI * t) * 1.35, -0.55 * t)
	_model.transform = Transform3D(turn * Basis(Vector3.UP, MODEL_YAW),
		pivot - turn * pivot + arc)

	# The wings come out on the landing, not on the way over. Deploying them
	# during the kick-out meant you saw them open halfway across the room and
	# then glide the rest of the way, which is the dullest part of the arrival.
	if t >= 0.96 and not _wings.visible:
		_stowed.visible = false
		_wings.visible = true

	if t >= 1.0:
		_vaulting = false
		_vault_driven = false
		_stowed.visible = false
		_wings.visible = true
		_model.transform = Transform3D(Basis(Vector3.UP, MODEL_YAW), Vector3.ZERO)
		_blend = 1.0
		_mesh_swapped = true


## Drive the exit: fold, spear out along the doorway, swing the legs under,
## land. The pitch goes out and comes back, so the net rotation is nothing —
## it is a dive and a recovery rather than a turn.
func _step_dive(delta: float) -> void:
	_dive_t += delta
	var t := clampf(_dive_t / DIVE_TIME, 0.0, 1.0)

	var from: Dictionary
	var to: Dictionary
	var k: float
	if t < 0.26:
		from = POSE_ASCEND            # the shape it was suspended in
		to = POSE_DIVE
		k = t / 0.26
	elif t < 0.58:
		from = POSE_DIVE              # held, travelling out of the doorway
		to = POSE_DIVE
		k = 0.0
	elif t < 0.86:
		from = POSE_DIVE
		to = POSE_LAND                # legs swing under
		k = (t - 0.58) / 0.28
	else:
		from = POSE_LAND
		to = {}                       # {} is the rest pose: the run's own stance
		k = (t - 0.86) / 0.14
	k = k * k * (3.0 - 2.0 * k)
	_apply_pose(_mix_tables(from, to, k), 1.0)

	var pitch := -deg_to_rad(74.0)
	if t < 0.58:
		pitch *= smoothstep(0.0, 0.26, t)
	else:
		pitch *= 1.0 - smoothstep(0.58, 0.94, t)
	var turn := Basis(Vector3.RIGHT, pitch)
	var pivot := Vector3(0, HEIGHT * 0.56, 0)
	_model.transform = Transform3D(turn * Basis(Vector3.UP, MODEL_YAW),
		pivot - turn * pivot)

	# the wings fold away as the body commits to the dive
	if t >= 0.14 and _wings.visible:
		_wings.visible = false
		_stowed.visible = true

	if t >= 1.0:
		_diving = false
		_model.transform = Transform3D(Basis(Vector3.UP, MODEL_YAW), Vector3.ZERO)
		set_pose(Pose.RUN, true)


func _mix_tables(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in a:
		out[key] = (a[key] as Vector3).lerp(b.get(key, Vector3.ZERO), k)
	for key in b:
		if not a.has(key):
			out[key] = (Vector3.ZERO as Vector3).lerp(b[key], k)
	return out


## Lay a pose table over the rest pose, with a slow flutter so the diver is
## never perfectly still in the airstream.
func _apply_pose(table: Dictionary, weight: float = 1.0) -> void:
	# `weight` eases the whole table in or out over the rest pose, which is
	# what turns a pose change into a movement rather than a jump
	for i in _skeleton.get_bone_count():
		var rest := _skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		var current := _skeleton.get_bone_pose_rotation(i)
		_skeleton.set_bone_pose_rotation(i, current.slerp(rest, weight))

	var flutter := sin(_t * 2.6) * 2.5
	var flutter2 := sin(_t * 1.9 + 1.0) * 3.0
	for bone_name in table:
		var idx := _skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		var e: Vector3 = table[bone_name]
		if bone_name.ends_with("ForeArm"):
			e += Vector3(flutter, 0, 0)
		elif bone_name.ends_with("Leg"):
			e += Vector3(flutter2, 0, 0)
		var delta := Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
		var rest := _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		var posed := rest * delta
		_skeleton.set_bone_pose_rotation(idx,
			_skeleton.get_bone_pose_rotation(idx).slerp(posed, weight))
