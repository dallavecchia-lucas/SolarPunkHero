class_name Shaft
extends Node3D
## A vertical CLIMB / FALL tube: a round shaft with conduits down its walls and
## hexagonal balconies jutting inward from them.
##
## Built along +Y, with the camera inside it. The wall is one static mesh with a
## scrolling uniform (same approach as the hallway); the balconies are real
## geometry, recycled as they pass, because they need to read as solid masses
## you drop past rather than as a texture.

const TUN_R := Tuning.TUN_HW        ## the shaft is a round tube of the corridor's width
const HEIGHT := 140.0
const BALCONY_GAP := 11.0           ## world-depth between balcony levels
const LEVELS := 20                  ## recycled levels, covering LEVELS * GAP metres

var _wall_mat: ShaderMaterial
var _levels: Array[Node3D] = []
var _scroll := 0.0
var _span := 0.0


func _ready() -> void:
	_span = LEVELS * BALCONY_GAP
	_build_wall()
	_build_balconies()
	set_variant(0)


func _build_wall() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = TUN_R
	cyl.bottom_radius = TUN_R
	cyl.height = HEIGHT
	cyl.radial_segments = 28
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = load("res://shaders/shaft.gdshader")
	_wall_mat.set_shader_parameter("v_scale", HEIGHT)
	_wall_mat.set_shader_parameter("wall_tex",
		load("res://assets/textures/corrugated_iron_02_diff.jpg"))
	_wall_mat.set_shader_parameter("circumference", TAU * TUN_R)
	_wall_mat.set_shader_parameter("ring_gap", BALCONY_GAP)

	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = _wall_mat
	mi.extra_cull_margin = HEIGHT
	add_child(mi)


## One hexagonal plate, pointing inward from the wall — the shape the diver
## latches onto in the canvas build.
func _hex_mesh(inner_r: float, width: float, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector2(TUN_R, -width), Vector2(TUN_R, width),
		Vector2(inner_r + width * 0.5, width * 0.75),
		Vector2(inner_r, 0.0),
		Vector2(inner_r + width * 0.5, -width * 0.75),
	]
	for y in [-thickness * 0.5, thickness * 0.5]:
		for i in range(1, pts.size() - 1):
			var tri := [pts[0], pts[i], pts[i + 1]]
			if y > 0.0:
				tri.reverse()
			for p in tri:
				st.set_uv(Vector2(p.x, p.y))
				st.add_vertex(Vector3(p.x, y, p.y))
	# rim
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var quad := [
			Vector3(a.x, -thickness * 0.5, a.y), Vector3(b.x, -thickness * 0.5, b.y),
			Vector3(b.x, thickness * 0.5, b.y), Vector3(a.x, thickness * 0.5, a.y),
		]
		for i2 in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(quad[i2])
	st.generate_normals()
	return st.commit()


func _build_balconies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	for level in LEVELS:
		var holder := Node3D.new()
		holder.position.y = level * BALCONY_GAP
		add_child(holder)
		_levels.append(holder)

		var count := rng.randi_range(1, 3)
		var base_ang := rng.randf_range(0.0, TAU)
		for i in count:
			var ang := base_ang + i * (TAU / count) + rng.randf_range(-0.28, 0.28)
			var plate := MeshInstance3D.new()
			plate.mesh = _hex_mesh(TUN_R * rng.randf_range(0.3, 0.46),
				rng.randf_range(0.5, 0.75), 0.22)
			plate.rotation.y = ang
			plate.position.y = rng.randf_range(-0.4, 0.4)
			holder.add_child(plate)


func set_variant(index: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index % Tuning.VARIANTS.size()]
	_wall_mat.set_shader_parameter("base_color", v["wall"])
	_wall_mat.set_shader_parameter("sig_color", v["sig"])

	# the plates are the one lit thing in the tube: the key light gives them
	# edges, which is what makes them read as masses you fall past
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = v["wall"] * 0.5
	plate_mat.roughness = 0.9
	for holder in _levels:
		for plate in holder.get_children():
			(plate as MeshInstance3D).material_override = plate_mat


## Advance the shaft. `direction` is +1 climbing (world streams downward past
## you) and -1 falling.
func advance(metres: float, direction: float) -> void:
	_scroll += metres * direction
	_wall_mat.set_shader_parameter("scroll", _scroll)
	for holder in _levels:
		holder.position.y -= metres * direction
		# wrap the level around to the far end of the span
		while holder.position.y < -_span * 0.5:
			holder.position.y += _span
		while holder.position.y > _span * 0.5:
			holder.position.y -= _span
