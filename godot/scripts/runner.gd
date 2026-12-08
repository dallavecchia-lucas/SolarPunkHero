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

var pose: int = Pose.RUN
var _blend := 1.0          ## 0 = still in the old pose, 1 = fully in `pose`
var _mesh_swapped := true
var _flourish := ""        ## a one-shot clip that owns the body while it runs
var _flourish_t := 0.0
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
	set_pose(Pose.RUN)


## Throw a one-shot acrobatic clip — the vault into an intersection. It owns
## the skeleton until it finishes, then hands over to `after`, wings opening
## as the runner settles.
func flourish(clip: String, speed: float, after: int) -> void:
	if _anim == null or not _anim.has_animation(clip):
		set_pose(after)
		return
	_flourish = clip
	_flourish_t = 0.0
	pose = after
	_blend = 0.0
	_mesh_swapped = false
	_stowed.visible = true          # tumble with the wings stowed...
	_wings.visible = false
	_anim.play(clip)
	_anim.speed_scale = speed


## Change pose. Blended over POSE_BLEND seconds unless `now` is set, because a
## pose that snaps in one frame is exactly the kind of jump that makes a
## transition read as a cut.
func set_pose(next: int, now: bool = false) -> void:
	if next == pose and not now:
		return
	_flourish = ""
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

	# the flourish runs the body outright; when it ends the pose blend takes
	# over from wherever the animation left the bones, so there is no snap
	if _flourish != "":
		_flourish_t += delta
		var clip := _anim.get_animation(_flourish)
		if _anim.current_animation != _flourish \
				or _flourish_t >= clip.length / maxf(0.01, _anim.speed_scale):
			_flourish = ""
			_anim.play("Running")
			_anim.speed_scale = 1.0
		else:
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
