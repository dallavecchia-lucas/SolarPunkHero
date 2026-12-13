class_name PoseRig
extends RefCounted
## Authored poses laid over whatever the animation put on the skeleton.
##
## The same convention runner.gd uses: a table maps Mixamo bone names to an
## euler delta in degrees, applied in the bone's own space on top of its rest
## orientation. Both character models are Mixamo rigs with the same 28 bones,
## so one table drives either.
##
## Call apply() AFTER the animation has been advanced for the frame, or the
## animation overwrites it.

var skel: Skeleton3D
var _idx := {}
var _rest := {}


func _init(skeleton: Skeleton3D) -> void:
	skel = skeleton


func bone(name: String) -> int:
	if not _idx.has(name):
		_idx[name] = skel.find_bone(name) if skel != null else -1
	return _idx[name]


## Lay `table` over the current pose with `weight` (0..1). Bones missing from
## the table keep what the animation gave them.
func apply(table: Dictionary, weight: float) -> void:
	if skel == null or weight <= 0.001:
		return
	for bone_name in table:
		var i := bone(bone_name)
		if i < 0:
			continue
		var e: Vector3 = table[bone_name]
		var q := Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
		if not _rest.has(i):
			_rest[i] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var posed: Quaternion = _rest[i] * q
		skel.set_bone_pose_rotation(i, skel.get_bone_pose_rotation(i).slerp(posed, weight))


## World position of a bone, for anchoring prompts to the body.
func world(name: String) -> Vector3:
	var i := bone(name)
	if i < 0:
		return skel.global_position
	return skel.global_transform * skel.get_bone_global_pose(i).origin


static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in a:
		out[key] = (a[key] as Vector3).lerp(b.get(key, Vector3.ZERO), k)
	for key in b:
		if not a.has(key):
			out[key] = Vector3.ZERO.lerp(b[key], k)
	return out


static func mirror(t: Dictionary) -> Dictionary:
	var out := {}
	for key in t:
		var e: Vector3 = t[key]
		var other: String = key
		if "Left" in key:
			other = key.replace("Left", "Right")
		elif "Right" in key:
			other = key.replace("Right", "Left")
		out[other] = Vector3(e.x, -e.y, -e.z)
	return out


## Strip the horizontal root motion baked into a clip's hips track, keeping
## the vertical bob. Some Mixamo clips walk the body forward through the loop
## and snap it back at the wrap; our bodies are moved by code, so the model
## must stay over its collider.
static func pin_root(anim: Animation, bone_name: String = "mixamorig_Hips") -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not str(anim.track_get_path(t)).ends_with(":" + bone_name):
			continue
		var n := anim.track_get_key_count(t)
		if n == 0:
			return
		var first: Vector3 = anim.track_get_key_value(t, 0)
		for k in n:
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
		return
