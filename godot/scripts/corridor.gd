class_name Corridor
extends Node3D
## The hall the runner crosses: 28 m wall to wall, 19 m to the roof trusses,
## with three gallery levels up each side.
##
## Two layers, for two different jobs:
##
##   SHELL — floor, roof and walls, four static quads with a scrolling shader.
##   Infinite and free, exactly as the old corridor was.
##
##   BAYS — columns, galleries, railings, pipework, roof trusses, skylights and
##   the light falling through them. Real geometry, because a room this size
##   has to have depth you pass THROUGH, not a texture on a distant wall.
##   A pool of bays is recycled, each merged down to three meshes so the whole
##   hall is a few dozen draw calls.
##
## The hall is still empty of gameplay objects: no collectibles, no obstacles.
## Only sentinels stand in it.

const LENGTH := 150.0
const BEHIND := 10.0
const BAYS := 13

var _shell: Array[ShaderMaterial] = []
var _bays: Array[Node3D] = []
var _struct_mat: StandardMaterial3D
var _clutter_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _shaft_mat: ShaderMaterial
var _scroll := 0.0
var _span := 0.0


func _ready() -> void:
	_span = BAYS * Tuning.BAY_LEN
	_build_shell()
	_build_materials()
	_build_bays()
	set_variant(0)


# ---- the shell --------------------------------------------------------------
func _build_shell() -> void:
	var shader: Shader = load("res://shaders/corridor.gdshader")
	var ceiling := Tuning.CAM_Y + Tuning.TUN_CEIL
	var hw := Tuning.TUN_HW

	_add_quad(shader, 0, [
		Vector3(-hw, 0, BEHIND), Vector3(hw, 0, BEHIND),
		Vector3(hw, 0, -LENGTH), Vector3(-hw, 0, -LENGTH),
	], [
		Vector2(-hw, -BEHIND), Vector2(hw, -BEHIND),
		Vector2(hw, LENGTH), Vector2(-hw, LENGTH),
	])

	_add_quad(shader, 2, [
		Vector3(-hw, ceiling, BEHIND), Vector3(hw, ceiling, BEHIND),
		Vector3(hw, ceiling, -LENGTH), Vector3(-hw, ceiling, -LENGTH),
	], [
		Vector2(-hw, -BEHIND), Vector2(hw, -BEHIND),
		Vector2(hw, LENGTH), Vector2(-hw, LENGTH),
	])

	for side in [-1.0, 1.0]:
		_add_quad(shader, 1, [
			Vector3(side * hw, 0, BEHIND), Vector3(side * hw, ceiling, BEHIND),
			Vector3(side * hw, ceiling, -LENGTH), Vector3(side * hw, 0, -LENGTH),
		], [
			Vector2(0, -BEHIND), Vector2(ceiling, -BEHIND),
			Vector2(ceiling, LENGTH), Vector2(0, LENGTH),
		])


func _add_quad(shader: Shader, kind: int, verts: Array, uvs: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	st.generate_normals()

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("deck_tex", load("res://assets/textures/brushed_concrete_diff.jpg"))
	mat.set_shader_parameter("wall_tex", load("res://assets/textures/factory_wall_diff.jpg"))
	mat.set_shader_parameter("tun_hw", Tuning.TUN_HW)
	mat.set_shader_parameter("aisle", Tuning.AISLE)
	mat.set_shader_parameter("rung_gap", Tuning.RUNG_GAP)
	mat.set_shader_parameter("bay_len", Tuning.BAY_LEN)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.extra_cull_margin = LENGTH
	add_child(mi)
	_shell.append(mat)


# ---- bay construction -------------------------------------------------------
func _build_materials() -> void:
	# lit, unlike the shader-painted shell: the key light is what gives beams
	# and gallery slabs their edges, and edges are what sell the scale
	# Triplanar, because the bay boxes are generated with crude UVs — mapping
	# them properly would mean authoring UVs for geometry that is only ever
	# seen from thirty metres away. Local, not world, so the texture does not
	# swim across a bay as it streams past.
	_struct_mat = StandardMaterial3D.new()
	_struct_mat.roughness = 0.92
	_struct_mat.metallic = 0.1
	_struct_mat.albedo_texture = load("res://assets/textures/rusty_metal_diff.jpg")
	_struct_mat.normal_enabled = true
	_struct_mat.normal_texture = load("res://assets/textures/rusty_metal_nor.jpg")
	_struct_mat.roughness_texture = load("res://assets/textures/rusty_metal_rough.jpg")
	_struct_mat.uv1_triplanar = true
	_struct_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)

	# crates and containers read as separate objects, so they get their own
	# darker, flatter material rather than looking like cast structure
	_clutter_mat = StandardMaterial3D.new()
	_clutter_mat.roughness = 1.0
	_clutter_mat.albedo_texture = load("res://assets/textures/container_side_diff.jpg")
	_clutter_mat.normal_enabled = true
	_clutter_mat.normal_texture = load("res://assets/textures/container_side_nor.jpg")
	_clutter_mat.uv1_triplanar = true
	_clutter_mat.uv1_scale = Vector3(0.4, 0.4, 0.4)

	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = load("res://shaders/light_shaft.gdshader")


func _build_bays() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	for i in BAYS:
		var bay := Node3D.new()
		bay.position.z = -i * Tuning.BAY_LEN
		add_child(bay)
		_bays.append(bay)

		var structure := SurfaceTool.new()
		structure.begin(Mesh.PRIMITIVE_TRIANGLES)
		var glow := SurfaceTool.new()
		glow.begin(Mesh.PRIMITIVE_TRIANGLES)
		var shafts := SurfaceTool.new()
		shafts.begin(Mesh.PRIMITIVE_TRIANGLES)
		var clutter := SurfaceTool.new()
		clutter.begin(Mesh.PRIMITIVE_TRIANGLES)

		_build_sides(structure, glow, clutter, rng, i)
		_build_roof(structure, glow, shafts)

		_commit(bay, structure, _struct_mat)
		_commit(bay, clutter, _clutter_mat)
		_commit(bay, glow, _glow_mat)
		_commit(bay, shafts, _shaft_mat)


func _commit(bay: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bay.add_child(mi)


## Columns, three gallery decks, railings, pipe runs and ground clutter, both
## sides of the hall.
func _build_sides(st: SurfaceTool, glow: SurfaceTool, clutter: SurfaceTool,
		rng: RandomNumberGenerator, index: int) -> void:
	var hw := Tuning.TUN_HW
	var ceiling := Tuning.CAM_Y + Tuning.TUN_CEIL
	var depth: float = Tuning.DECK_DEPTH
	var run: float = Tuning.BAY_LEN - 0.6

	for s in [-1.0, 1.0]:
		# the structural column, floor to roof
		_box(st, Vector3(s * (hw - 0.6), ceiling * 0.5, 0), Vector3(1.2, ceiling, 1.2))

		# pipe runs hugging the wall behind the galleries
		for p in [Vector3(0.38, 2.4, 0), Vector3(0.26, 7.1, 0), Vector3(0.32, 11.8, 0)]:
			_box(st, Vector3(s * (hw - 0.45), p.y, 0), Vector3(p.x, p.x, Tuning.BAY_LEN))

		for level in Tuning.DECK_YS.size():
			var y: float = Tuning.DECK_YS[level]
			var inner: float = s * (hw - depth)
			# the deck slab
			_box(st, Vector3(s * (hw - depth * 0.5), y, 0), Vector3(depth, 0.35, run))
			# railing: two rails and a few posts along the inner edge
			for rail_y in [y + 0.65, y + 1.2]:
				_box(st, Vector3(inner, rail_y, 0), Vector3(0.1, 0.1, run))
			for k in 5:
				var pz := -run * 0.5 + run * (float(k) / 4.0)
				_box(st, Vector3(inner, y + 0.6, pz), Vector3(0.12, 1.2, 0.12))
			# strip lights under the lower galleries only, and in short runs:
			# continuous neon up every level turned the hall into a shopfront
			if level < 2 and (index + level) % 2 == 0:
				_glow_box(glow, Vector3(s * (hw - depth + 0.7), y - 0.32, 0),
					Vector3(0.5, 0.12, run * 0.4))

		# a stair flight between the first two decks, every third bay
		if index % 3 == 0:
			var rise: float = Tuning.DECK_YS[1] - Tuning.DECK_YS[0]
			var mid := (Tuning.DECK_YS[0] + Tuning.DECK_YS[1]) * 0.5
			var length := sqrt(rise * rise + 36.0)
			var tilt := atan2(rise, 6.0)
			_box(st, Vector3(s * (hw - depth - 0.9), mid, 0.5),
				Vector3(1.7, 0.3, length), Basis(Vector3.RIGHT, tilt))

		# containers and crates stacked against the wall
		if (index + int(s)) % 2 == 0:
			var h := rng.randf_range(2.2, 2.8)
			_box(clutter, Vector3(s * (hw - depth - 1.9), h * 0.5,
				rng.randf_range(-2.0, 2.0)), Vector3(2.4, h, 5.0))
			if rng.randf() < 0.5:
				_box(clutter, Vector3(s * (hw - depth - 2.1), h + 0.7,
					rng.randf_range(-1.5, 1.5)), Vector3(1.6, 1.4, 2.2))


## Roof trusses across the hall, with a glazed ridge and the light coming down
## through it — the strongest read of height in the reference.
func _build_roof(st: SurfaceTool, glow: SurfaceTool, shafts: SurfaceTool) -> void:
	var hw := Tuning.TUN_HW
	var ceiling := Tuning.CAM_Y + Tuning.TUN_CEIL
	var tie := ceiling - 3.4

	# tie beam and the two sloping chords of the truss
	_box(st, Vector3(0, tie, 0), Vector3(hw * 2.0, 0.45, 0.5))
	for s in [-1.0, 1.0]:
		var span := hw
		var rise := ceiling - tie
		var length := sqrt(span * span + rise * rise)
		var tilt := atan2(rise, span)
		_box(st, Vector3(s * hw * 0.5, (tie + ceiling) * 0.5, 0),
			Vector3(length, 0.4, 0.4), Basis(Vector3.FORWARD, s * tilt))
	# web members
	for k in 7:
		var x := lerpf(-hw * 0.82, hw * 0.82, float(k) / 6.0)
		var top := lerpf(ceiling, tie, absf(x) / hw)
		_box(st, Vector3(x, (tie + top) * 0.5, 0), Vector3(0.22, top - tie, 0.22))

	# glazed ridge between trusses, and the shafts of light through it
	_glow_box(glow, Vector3(0, ceiling - 0.25, 0),
		Vector3(5.0, 0.2, Tuning.BAY_LEN * 0.92))
	# a lamp slung over the aisle, every other bay
	_glow_box(glow, Vector3(0, tie - 0.5, 0), Vector3(0.9, 0.3, 0.9))
	for s in [-1.0, 1.0]:
		_light_shaft(shafts, s * 2.0, s * 7.5, 0.0, ceiling - 0.4)


## A slab of daylight: a quad from the glazing down to the deck, leaning the
## way the light falls.
func _light_shaft(st: SurfaceTool, top_x: float, bottom_x: float, z: float,
		top_y: float) -> void:
	var w := 2.6
	var verts := [
		Vector3(top_x - w, top_y, z - w), Vector3(top_x + w, top_y, z + w),
		Vector3(bottom_x + w * 2.2, 0.0, z + w * 2.2),
		Vector3(bottom_x - w * 2.2, 0.0, z - w * 2.2),
	]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])


# ---- primitives -------------------------------------------------------------
func _box(st: SurfaceTool, centre: Vector3, size: Vector3,
		basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7],
		[1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0],
	]
	for face in faces:
		for i in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = corners[face[i]]
			st.set_uv(Vector2(v.x + v.z, v.y))
			st.add_vertex(centre + basis * v)


func _glow_box(st: SurfaceTool, centre: Vector3, size: Vector3) -> void:
	_box(st, centre, size)


# ---- palette and motion -----------------------------------------------------
func set_variant(index: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index % Tuning.VARIANTS.size()]
	for i in _shell.size():
		var mat := _shell[i]
		mat.set_shader_parameter("base_color", v["wall"])
		mat.set_shader_parameter("grid_color", v["grid"])
		mat.set_shader_parameter("strip_color", v["strip"])
		mat.set_shader_parameter("lamp_color", v["lamp"])
		var b: Vector3 = v["bright"]
		# surfaces were added floor, ceiling, wall, wall
		mat.set_shader_parameter("bright", [b.x, b.z, b.y, b.y][i])

	_struct_mat.albedo_color = v["wall"] * 0.95
	_clutter_mat.albedo_color = v["wall"] * 0.75
	_glow_mat.albedo_color = v["lamp"]
	_shaft_mat.set_shader_parameter("tint", v["strip"])


## Advance the hall. The shell scrolls in its shader; the bays physically move
## and wrap, so you pass between the columns rather than past a picture.
func advance(metres: float, grid_boost: float) -> void:
	_scroll += metres
	for mat in _shell:
		mat.set_shader_parameter("scroll", _scroll)
		mat.set_shader_parameter("grid_boost", grid_boost)
	for bay in _bays:
		bay.position.z += metres
		while bay.position.z > BEHIND:
			bay.position.z -= _span
