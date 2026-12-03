class_name Hub
extends Node3D
## The intersection: a cube you are suspended inside, with five exits.
##
## In the canvas build this was the hardest code in the file — a hand-rolled
## spherical-coords camera, per-exit trompe-l'œil tubes and a bespoke
## projection. In real 3D the exits are just quads in world space and aiming is
## a dot product, which is the single biggest argument for the port.

var exit_variants: Array[int] = []
var locked := -1           ## index into Tuning.EXITS, or -1 when nothing is aimed at

var _doorways: Array[MeshInstance3D] = []
var _doorway_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	_build_chamber()
	_build_doorways()
	roll()


func _build_chamber() -> void:
	var r := Tuning.GATE_CHAMBER_R
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(16, 15, 22)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var box := BoxMesh.new()
	box.size = Vector3(r * 2.0, r * 2.0, r * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	add_child(mi)


func _build_doorways() -> void:
	var shader: Shader = load("res://shaders/doorway.gdshader")
	var r := Tuning.GATE_CHAMBER_R
	for exit_def in Tuning.EXITS:
		var quad := QuadMesh.new()
		quad.size = Vector2(Tuning.TUN_HW * 2.0, Tuning.CAM_Y + Tuning.TUN_CEIL)

		var mat := ShaderMaterial.new()
		mat.shader = shader

		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		add_child(mi)

		# sit just inside the face and face the middle of the cube
		var dir: Vector3 = exit_def["dir"]
		mi.position = dir * (r - 0.02)
		var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3(0, 0, -1)
		mi.look_at_from_position(mi.position, Vector3.ZERO, up)

		_doorways.append(mi)
		_doorway_mats.append(mat)


## Deal a fresh set of destinations: all four variants across the five exits.
func roll() -> void:
	exit_variants = Tuning.roll_exit_variants()
	for i in _doorway_mats.size():
		var v: Dictionary = Tuning.VARIANTS[exit_variants[i]]
		_doorway_mats[i].set_shader_parameter("sig_color", v["sig"])
		_doorway_mats[i].set_shader_parameter("dark_color", v["dark"])


## Resolve where the player is looking into a locked exit, or -1.
## Mirrors updateHubLook() in the canvas build, including LOCK_DOT.
func aim(look_dir: Vector3) -> int:
	var best := -1
	var best_dot := -1.0
	for i in Tuning.EXITS.size():
		var d: float = look_dir.dot(Tuning.EXITS[i]["dir"])
		if d > best_dot:
			best_dot = d
			best = i
	var was := locked
	locked = best if best_dot > Tuning.LOCK_DOT else -1
	for i in _doorway_mats.size():
		_doorway_mats[i].set_shader_parameter("locked", 1.0 if i == locked else 0.0)
	return locked if locked != was else locked


func locked_label() -> String:
	if locked < 0:
		return ""
	var v: Dictionary = Tuning.VARIANTS[exit_variants[locked]]
	return "%s · %s" % [Tuning.EXITS[locked]["label"], v["name"]]
