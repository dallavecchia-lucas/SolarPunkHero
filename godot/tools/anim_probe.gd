extends Node3D
func _ready() -> void:
	var r := Runner.new()
	add_child(r)
	await get_tree().process_frame
	var sk: Skeleton3D = r._skeleton
	var anim: AnimationPlayer = r._anim
	var bone := sk.find_bone("mixamorig_RightUpLeg")
	print("anim playing=", anim.is_playing(), " current=", anim.current_animation,
		" pose=", r.pose, " blend=", r._blend)
	for i in 6:
		for k in 5:
			r.step(1.0 / 30.0, Tuning.BASE_SPEED)
			await get_tree().process_frame
		print("t=%.2f thigh=%s playing=%s pos=%.3f" % [i * 5.0 / 30.0,
			str(sk.get_bone_pose_rotation(bone).get_euler().round()),
			str(anim.is_playing()), anim.current_animation_position])
	get_tree().quit()
