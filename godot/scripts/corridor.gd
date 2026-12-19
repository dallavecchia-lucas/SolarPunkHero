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
## Generous, deliberately: a bay wraps when it is this far behind, and it
## reappears a span further on. Too small a margin and it pops back into view
## inside the fog instead of beyond it.
const BEHIND := 40.0
const BAYS := 13

var _shell: Array[ShaderMaterial] = []
var _shell_meshes: Array[MeshInstance3D] = []
var _shell_root: Node3D
var _clamped := false
var _bays: Array[Node3D] = []
var _mats := {}
var _glow_mat: StandardMaterial3D
var _shaft_mat: ShaderMaterial
var _scroll := 0.0
var _span := 0.0


func _ready() -> void:
	_span = BAYS * Tuning.BAY_LEN
	_shell_root = Node3D.new()
	add_child(_shell_root)
	_build_shell()
	_build_materials()
	_build_bays()
	set_variant(0)


# ---- the shell --------------------------------------------------------------
func _build_shell() -> void:
	var shader: Shader = load("res://shaders/corridor.gdshader")
	for kind in [0, 2, 1, 1]:
		_add_quad(shader, kind)
	_shape_shell(BEHIND, -LENGTH)


## Rebuild the four shell quads to span [far, near] in the shell's own space.
## Cheap — eight triangles — and it is what lets a hall stop dead at the wall
## of an intersection instead of running straight through it.
func _shape_shell(near_z: float, far_z: float) -> void:
	var ceiling := Tuning.CAM_Y + Tuning.TUN_CEIL
	var hw := Tuning.TUN_HW
	var shapes := [
		[[Vector3(-hw, 0, near_z), Vector3(hw, 0, near_z),
			Vector3(hw, 0, far_z), Vector3(-hw, 0, far_z)],
		[Vector2(-hw, -near_z), Vector2(hw, -near_z),
			Vector2(hw, -far_z), Vector2(-hw, -far_z)]],
		[[Vector3(-hw, ceiling, near_z), Vector3(hw, ceiling, near_z),
			Vector3(hw, ceiling, far_z), Vector3(-hw, ceiling, far_z)],
		[Vector2(-hw, -near_z), Vector2(hw, -near_z),
			Vector2(hw, -far_z), Vector2(-hw, -far_z)]],
	]
	for side in [-1.0, 1.0]:
		shapes.append([[Vector3(side * hw, 0, near_z), Vector3(side * hw, ceiling, near_z),
			Vector3(side * hw, ceiling, far_z), Vector3(side * hw, 0, far_z)],
			[Vector2(0, -near_z), Vector2(ceiling, -near_z),
			Vector2(ceiling, -far_z), Vector2(0, -far_z)]])

	for i in _shell_meshes.size():
		var verts: Array = shapes[i][0]
		var uvs: Array = shapes[i][1]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.add_vertex(verts[k])
		st.generate_normals()
		_shell_meshes[i].mesh = st.commit()


func _add_quad(shader: Shader, kind: int) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("deck_tex", load("res://assets/textures/concrete_floor_painted_diff.png"))
	mat.set_shader_parameter("wall_tex", load("res://assets/textures/factory_wall_diff.png"))
	mat.set_shader_parameter("tun_hw", Tuning.TUN_HW)
	mat.set_shader_parameter("aisle", Tuning.AISLE)
	mat.set_shader_parameter("rung_gap", Tuning.RUNG_GAP)
	mat.set_shader_parameter("bay_len", Tuning.BAY_LEN)

	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.extra_cull_margin = LENGTH
	_shell_root.add_child(mi)
	_shell.append(mat)
	_shell_meshes.append(mi)


# ---- bay construction -------------------------------------------------------
## Bay surfaces are lit, unlike the shader-painted shell: the key light is what
## gives beams and gallery slabs their edges, and edges are what sell the scale.
##
## All of them are textured triplanar, because the bay boxes are generated with
## crude UVs and authoring real ones for geometry seen from thirty metres away
## is not worth it. Local rather than world triplanar, so a texture does not
## swim across a bay as it streams past. Filtering is nearest everywhere — that
## single setting is most of what keeps this looking like a PS1 title.
func _build_materials() -> void:
	_mats["struct"] = _textured("rusty_metal", 0.45, 0.92, true)
	_mats["walk"] = _textured("metal_grate_rusty", 0.6, 0.85, false)
	_mats["container"] = _textured("container_side", 0.4, 1.0, false)
	_mats["crate"] = _textured("blue_metal_plate", 0.55, 0.85, false)

	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = load("res://shaders/light_shaft.gdshader")


func _textured(asset: String, scale: float, rough: float,
		with_rough_map: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = rough
	mat.metallic = 0.1
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/%s_nor.png" % asset)
	if with_rough_map:
		mat.roughness_texture = load("res://assets/textures/%s_rough.png" % asset)
		mat.set_meta("rough_map", true)   # so a zone re-skin swaps it too
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	return mat


func _build_bays() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	for i in BAYS:
		var bay := Node3D.new()
		bay.position.z = -i * Tuning.BAY_LEN
		add_child(bay)
		_bays.append(bay)

		var parts := {}
		for key in ["struct", "walk", "container", "crate", "glow", "beam"]:
			parts[key] = SurfaceTool.new()
			parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)

		_build_sides(parts, rng, i)
		_build_roof(parts)

		for key in ["struct", "walk", "container", "crate"]:
			_commit(bay, parts[key], _mats[key])
		_commit(bay, parts["glow"], _glow_mat)
		_commit(bay, parts["beam"], _shaft_mat)


func _commit(bay: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bay.add_child(mi)


## Columns, three gallery decks, railings, pipe runs and ground clutter, both
## sides of the hall.
func _build_sides(parts: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var st: SurfaceTool = parts["struct"]
	var walk: SurfaceTool = parts["walk"]
	var glow: SurfaceTool = parts["glow"]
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
			# the deck slab — grating, so you can see through a gallery floor
			_box(walk, Vector3(s * (hw - depth * 0.5), y, 0), Vector3(depth, 0.35, run))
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
			_box(walk, Vector3(s * (hw - depth - 0.9), mid, 0.5),
				Vector3(1.7, 0.3, length), Basis(Vector3.RIGHT, tilt))

		# containers and crates stacked against the wall
		if (index + int(s)) % 2 == 0:
			var h := rng.randf_range(2.2, 2.8)
			_box(parts["container"], Vector3(s * (hw - depth - 1.9), h * 0.5,
				rng.randf_range(-2.0, 2.0)), Vector3(2.4, h, 5.0))
			if rng.randf() < 0.5:
				_box(parts["crate"], Vector3(s * (hw - depth - 2.1), h + 0.7,
					rng.randf_range(-1.5, 1.5)), Vector3(1.6, 1.4, 2.2))


## Roof trusses across the hall, with a glazed ridge and the light coming down
## through it — the strongest read of height in the reference.
func _build_roof(parts: Dictionary) -> void:
	var st: SurfaceTool = parts["struct"]
	var glow: SurfaceTool = parts["glow"]
	var shafts: SurfaceTool = parts["beam"]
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

	# the zone's own surfaces, where it has any
	for i in _shell.size():
		_shell[i].set_shader_parameter("deck_tex", Tuning.tex(v, "deck"))
		_shell[i].set_shader_parameter("wall_tex", Tuning.tex(v, "wall"))
	for key in ["struct", "walk", "container", "crate"]:
		Tuning.apply_tex(_mats[key], v, key)

	_mats["struct"].albedo_color = v["wall"] * 0.95
	_mats["walk"].albedo_color = v["wall"] * 0.8
	_mats["container"].albedo_color = v["wall"] * 0.75
	_mats["crate"].albedo_color = v["wall"] * 0.8
	_glow_mat.albedo_color = v["lamp"]
	_shaft_mat.set_shader_parameter("tint", v["strip"])


## Keep the hall around the camera, wherever the camera has got to.
##
## The camera genuinely travels now — it is not parked at the origin with the
## world sliding past it — so the hall follows instead. The shell (a finite
## mesh) is re-centred on the camera every frame and its shader scroll is
## compensated by exactly the same amount, which makes the move invisible; the
## bays stay put in space and wrap once they are behind.
##
## `local_z` is the camera's position in this hall's own space, which is
## negative as it advances. Nothing here cares how it got there, so flying in
## through a doorway works the same as running.
func track(local_z: float, grid_boost: float) -> void:
	if not _clamped:
		_shell_root.position.z = local_z
		_scroll = -local_z
	for mat in _shell:
		mat.set_shader_parameter("scroll", _scroll)
		mat.set_shader_parameter("grid_boost", grid_boost)
	if _clamped:
		return
	for bay in _bays:
		while bay.position.z > local_z + BEHIND:
			bay.position.z -= _span
		while bay.position.z < local_z + BEHIND - _span:
			bay.position.z += _span


## Make this hall stop at `far_z` — the wall of an intersection — and start at
## `near_z`. Bays outside the range are hidden rather than moved, so nothing
## pokes through into the chamber.
func clamp_range(near_z: float, far_z: float) -> void:
	_clamped = true
	_shell_root.position.z = 0.0
	_scroll = 0.0
	for mat in _shell:
		mat.set_shader_parameter("scroll", 0.0)
	_shape_shell(near_z, far_z)
	for bay in _bays:
		bay.visible = bay.position.z <= near_z and bay.position.z >= far_z - Tuning.BAY_LEN


## Back to an endless hall that follows the camera.
func release() -> void:
	_clamped = false
	_shape_shell(BEHIND, -LENGTH)
	for bay in _bays:
		bay.visible = true
