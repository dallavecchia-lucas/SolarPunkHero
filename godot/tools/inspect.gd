extends Node3D
func _ready() -> void:
	print("START")
	var scn: PackedScene = load("res://assets/runner.glb")
	print("loaded: ", scn)
	var n: Node = scn.instantiate()
	print("instantiated")
	add_child(n)
	_dump(n, 0)
	print("END")
	get_tree().quit()
func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is MeshInstance3D:
		extra = " [surfaces=%d aabb=%s]" % [n.mesh.get_surface_count(), str(n.get_aabb().size)]
	if n is AnimationPlayer:
		extra = " [anims=%s]" % str(n.get_animation_list())
	if n is Skeleton3D:
		extra = " [bones=%d]" % n.get_bone_count()
	print("  ".repeat(d), n.name, " (", n.get_class(), ")", extra)
	for c in n.get_children():
		_dump(c, d + 1)
