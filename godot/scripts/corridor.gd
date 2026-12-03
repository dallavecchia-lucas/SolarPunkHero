class_name Corridor
extends Node3D
## The hallway. Four quads and a scroll uniform — see shaders/corridor.gdshader.
##
## The corridor is deliberately EMPTY: no collectibles, no obstacles, no rings.
## That matches the canvas build after the hallway cleanup, and it is why this
## node needs no spawner, no object pool and no collision.

const LENGTH := 130.0   ## how far ahead the corridor is drawn, metres
const BEHIND := 6.0     ## how far it extends behind the camera

var _mats: Array[ShaderMaterial] = []
var _scroll := 0.0


func _ready() -> void:
	var shader: Shader = load("res://shaders/corridor.gdshader")
	var ceil_y := Tuning.CAM_Y + Tuning.TUN_CEIL
	var hw := Tuning.TUN_HW

	# floor — UV is (lateral metres, depth metres)
	_add_surface(shader, 0, [
		Vector3(-hw, 0, BEHIND), Vector3(hw, 0, BEHIND),
		Vector3(hw, 0, -LENGTH), Vector3(-hw, 0, -LENGTH),
	], [
		Vector2(-hw, -BEHIND), Vector2(hw, -BEHIND),
		Vector2(hw, LENGTH), Vector2(-hw, LENGTH),
	])

	# ceiling
	_add_surface(shader, 2, [
		Vector3(-hw, ceil_y, BEHIND), Vector3(hw, ceil_y, BEHIND),
		Vector3(hw, ceil_y, -LENGTH), Vector3(-hw, ceil_y, -LENGTH),
	], [
		Vector2(-hw, -BEHIND), Vector2(hw, -BEHIND),
		Vector2(hw, LENGTH), Vector2(-hw, LENGTH),
	])

	# walls — UV is (height above floor, depth metres), so the lamp fixtures
	# sit at a fixed height no matter how tall the tunnel gets
	for side in [-1.0, 1.0]:
		_add_surface(shader, 1, [
			Vector3(side * hw, 0, BEHIND), Vector3(side * hw, ceil_y, BEHIND),
			Vector3(side * hw, ceil_y, -LENGTH), Vector3(side * hw, 0, -LENGTH),
		], [
			Vector2(0, -BEHIND), Vector2(ceil_y, -BEHIND),
			Vector2(ceil_y, LENGTH), Vector2(0, LENGTH),
		])

	set_variant(0)


func _add_surface(shader: Shader, kind: int, verts: Array, uvs: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	st.generate_normals()

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("lane_w", Tuning.LANE_W)
	mat.set_shader_parameter("tun_hw", Tuning.TUN_HW)
	mat.set_shader_parameter("rung_gap", Tuning.RUNG_GAP)
	mat.set_shader_parameter("lamp_gap", Tuning.LAMP_GAP)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	# the corridor is always around the camera, so never cull it
	mi.extra_cull_margin = LENGTH
	add_child(mi)
	_mats.append(mat)


## Repaint the hallway as one of the four variants (SERVICE / FURNACE / ...).
func set_variant(index: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index % Tuning.VARIANTS.size()]
	for i in _mats.size():
		var mat := _mats[i]
		mat.set_shader_parameter("base_color", v["wall"])
		mat.set_shader_parameter("grid_color", v["grid"])
		mat.set_shader_parameter("strip_color", v["strip"])
		mat.set_shader_parameter("lamp_color", v["lamp"])
		var b: Vector3 = v["bright"]
		# surfaces were added floor, ceiling, wall, wall
		mat.set_shader_parameter("bright", [b.x, b.z, b.y, b.y][i])


## Advance the hallway by `metres`. This is the entire "streaming" system.
func advance(metres: float, grid_boost: float) -> void:
	_scroll += metres
	for mat in _mats:
		mat.set_shader_parameter("scroll", _scroll)
		mat.set_shader_parameter("grid_boost", grid_boost)
