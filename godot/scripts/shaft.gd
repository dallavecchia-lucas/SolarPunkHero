class_name Shaft
extends Node3D
## A vertical CLIMB / FALL shaft: concentric ring galleries down a deep well,
## with pipework, ladders, chains and a furnace burning somewhere far below.
##
## Built along +Y with the camera inside it, and structured exactly like the
## hall: a scrolling shader shell (the wall) plus real geometry that streams
## past (the levels). A level is one merged set of meshes — catwalk ring,
## railing, brackets, pipe run, ladder, lamps, chains — instanced LEVELS times
## and wrapped as it passes, so the shaft is endless for a fixed cost.
##
## The well down the middle is kept clear: the rings reach in to WELL_R and the
## diver's cross-section is clamped inside that, so you fall through the hole
## rather than through the catwalks.

const TUN_R := Tuning.TUN_HW        ## shaft radius — matches the hall's half-width
const HEIGHT := 150.0
const LEVEL_GAP := 11.0             ## height between ring galleries
const LEVELS := 16
const WELL_R := 9.6                 ## inner edge of the galleries: the clear drop
const SEGMENTS := 28                ## facets around a ring

var _wall_mat: ShaderMaterial
var _mats := {}
var _glow_mat: StandardMaterial3D
var _levels: Array[Node3D] = []
var _furnace: Node3D
var _scroll := 0.0
var _span := 0.0


func _ready() -> void:
	_span = LEVELS * LEVEL_GAP
	_build_materials()
	_build_wall()
	_build_levels()
	_build_furnace()
	set_variant(0)


func _build_materials() -> void:
	_mats["struct"] = _textured("rusty_metal", 0.45, true)
	_mats["walk"] = _textured("metal_grate_rusty", 0.7, false)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _textured(asset: String, scale: float, with_rough: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.9
	mat.metallic = 0.1
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/%s_nor.png" % asset)
	if with_rough:
		mat.roughness_texture = load("res://assets/textures/%s_rough.png" % asset)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	return mat


func _build_wall() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = TUN_R
	cyl.bottom_radius = TUN_R
	cyl.height = HEIGHT
	cyl.radial_segments = SEGMENTS
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = load("res://shaders/shaft.gdshader")
	_wall_mat.set_shader_parameter("v_scale", HEIGHT)
	_wall_mat.set_shader_parameter("ring_gap", LEVEL_GAP)
	_wall_mat.set_shader_parameter("wall_tex",
		load("res://assets/textures/corrugated_iron_02_diff.png"))
	_wall_mat.set_shader_parameter("circumference", TAU * TUN_R)

	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = _wall_mat
	mi.extra_cull_margin = HEIGHT
	add_child(mi)


# ---- the ring galleries -----------------------------------------------------
func _build_levels() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	for i in LEVELS:
		var level := Node3D.new()
		level.position.y = i * LEVEL_GAP - _span * 0.5
		add_child(level)
		_levels.append(level)

		var parts := {}
		for key in ["struct", "walk", "glow"]:
			parts[key] = SurfaceTool.new()
			parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)

		_build_gallery(parts, rng, i)
		_build_services(parts, rng, i)

		for key in ["struct", "walk"]:
			_commit(level, parts[key], _mats[key])
		_commit(level, parts["glow"], _glow_mat)


func _commit(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## One ring gallery: grating deck, railing, and the brackets carrying it.
## Most levels are a full ring; some are broken, which is what stops the shaft
## reading as a stack of identical donuts.
func _build_gallery(parts: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var walk: SurfaceTool = parts["walk"]
	var st: SurfaceTool = parts["struct"]

	var start := rng.randf_range(0.0, TAU)
	var sweep := TAU
	if index % 3 == 2:
		sweep = TAU * rng.randf_range(0.55, 0.78)   # a broken ring
	var inner := WELL_R + rng.randf_range(-0.4, 0.5)

	_ring(walk, inner, TUN_R - 0.1, 0.0, 0.3, start, start + sweep)

	# railing along the inner edge: two rails and posts
	for rail_y in [0.62, 1.18]:
		_ring(st, inner - 0.06, inner + 0.06, rail_y, 0.1, start, start + sweep)
	var posts := int(sweep / TAU * 20.0)
	for i in posts + 1:
		var a := start + sweep * (float(i) / maxf(1.0, float(posts)))
		_box_at(st, a, inner, 0.62, Vector3(0.12, 1.25, 0.12))

	# brackets under the deck, carrying it back to the wall
	for i in 10:
		var a := start + sweep * (float(i) / 10.0)
		_box_at(st, a, (inner + TUN_R) * 0.5, -0.45,
			Vector3(TUN_R - inner, 0.3, 0.3), a)


## Everything that makes the shaft feel worked in: pipe runs down the wall, a
## ladder between levels, lamps, and chains hanging through the well.
func _build_services(parts: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var st: SurfaceTool = parts["struct"]
	var glow: SurfaceTool = parts["glow"]

	# vertical pipe runs, hugging the wall. One module tall, so they join up
	# seamlessly as levels wrap past.
	for i in 7:
		var a := TAU * (float(i) / 7.0) + 0.2
		var r := TUN_R - rng.randf_range(0.5, 1.1)
		var w := rng.randf_range(0.28, 0.62)
		_box_at(st, a, r, LEVEL_GAP * 0.5, Vector3(w, LEVEL_GAP + 0.2, w))

	# a ladder from this level up to the next
	var ladder_a := TAU * rng.randf()
	for side in [-1.0, 1.0]:
		var offset: float = side * 0.32
		_box_at(st, ladder_a + offset / TUN_R, WELL_R + 0.55, LEVEL_GAP * 0.5,
			Vector3(0.1, LEVEL_GAP, 0.1))
	for i in int(LEVEL_GAP / 0.55):
		_box_at(st, ladder_a, WELL_R + 0.55, 0.4 + i * 0.55, Vector3(0.7, 0.07, 0.07))

	# lamps on the railing, the warm dots in the reference
	for i in 4:
		var a := TAU * (float(i) / 4.0) + float(index) * 0.3
		_box_at(glow, a, WELL_R + 0.3, 1.45, Vector3(0.2, 0.2, 0.2))

	# strip lights under the deck. These matter more than they sound: the key
	# light comes from above, so climbing means looking at the UNDERSIDE of
	# every gallery, and without these the shaft reads as black rings.
	for i in 3:
		var a0 := TAU * (float(i) / 3.0) + float(index) * 0.4
		_ring(glow, WELL_R + 0.85, WELL_R + 1.05, -0.28, 0.1, a0, a0 + 0.85)

	# chains hanging through the well, swaying slightly from level to level
	for i in 2:
		var a := TAU * (float(i) / 2.0) + float(index) * 0.17
		var r := rng.randf_range(WELL_R * 0.5, WELL_R * 0.82)
		_box_at(st, a, r, LEVEL_GAP * 0.5, Vector3(0.1, LEVEL_GAP + 0.2, 0.1))


## The furnace light at the bottom of the shaft. It never arrives — it is the
## reason the shaft reads as deep rather than as a tube.
func _build_furnace() -> void:
	_furnace = Node3D.new()
	add_child(_furnace)

	var glow := ShaderMaterial.new()
	glow.shader = load("res://shaders/furnace.gdshader")

	var disc := CylinderMesh.new()
	disc.top_radius = TUN_R * 0.92
	disc.bottom_radius = TUN_R * 0.92
	disc.height = 0.1
	disc.radial_segments = SEGMENTS
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	mi.material_override = glow
	mi.position.y = -62.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_furnace.add_child(mi)

	# a second, nearer veil so the light reads as filling the shaft, not as a
	# lid sitting at the bottom of it
	var veil := mi.duplicate()
	veil.position.y = -34.0
	veil.scale = Vector3(0.7, 1.0, 0.7)
	_furnace.add_child(veil)

	# daylight at the top. Climbing needs somewhere to be going, the same way
	# falling needs something to be falling toward.
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/furnace.gdshader")
	sky_mat.set_shader_parameter("core_color", Color8(214, 238, 255))
	sky_mat.set_shader_parameter("edge_color", Color8(96, 132, 168))
	sky_mat.set_shader_parameter("strength", 1.15)
	var sky := mi.duplicate()
	sky.material_override = sky_mat
	sky.position.y = 66.0
	sky.scale = Vector3(1.25, 1.0, 1.25)
	_furnace.add_child(sky)


# ---- primitives -------------------------------------------------------------
## An annulus (or arc of one) lying flat at height `y`.
func _ring(st: SurfaceTool, r_in: float, r_out: float, y: float, thickness: float,
		a0: float, a1: float) -> void:
	var steps := maxi(4, int(SEGMENTS * (a1 - a0) / TAU))
	var half := thickness * 0.5
	for i in steps:
		var b := a0 + (a1 - a0) * (float(i) / steps)
		var c := a0 + (a1 - a0) * (float(i + 1) / steps)
		var pts := [
			Vector2(cos(b), sin(b)) * r_in, Vector2(cos(c), sin(c)) * r_in,
			Vector2(cos(c), sin(c)) * r_out, Vector2(cos(b), sin(b)) * r_out,
		]
		# top and bottom faces
		for face in [[0, 1, 2, 3], [3, 2, 1, 0]]:
			var h := half if face[0] == 0 else -half
			for k in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = pts[face[k]]
				st.set_uv(Vector2(p.x, p.y))
				st.add_vertex(Vector3(p.x, y + h, p.y))
		# inner rim, so the ring has visible thickness from the well
		for k in [0, 1, 2, 0, 2, 3]:
			var quad := [
				Vector3(pts[0].x, y - half, pts[0].y), Vector3(pts[1].x, y - half, pts[1].y),
				Vector3(pts[1].x, y + half, pts[1].y), Vector3(pts[0].x, y + half, pts[0].y),
			]
			st.set_uv(Vector2(quad[k].x + quad[k].z, quad[k].y))
			st.add_vertex(quad[k])


## A box placed at polar (angle, radius), optionally turned to face the centre.
func _box_at(st: SurfaceTool, angle: float, radius: float, y: float, size: Vector3,
		yaw: float = INF) -> void:
	var basis := Basis.IDENTITY
	if yaw != INF:
		basis = Basis(Vector3.UP, -yaw)
	var centre := Vector3(cos(angle) * radius, y, sin(angle) * radius)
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


# ---- palette and motion -----------------------------------------------------
func set_variant(index: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index % Tuning.VARIANTS.size()]
	_wall_mat.set_shader_parameter("base_color", v["wall"])
	_wall_mat.set_shader_parameter("sig_color", v["sig"])
	# lean the tint off the textures: full-strength variant colour buries the
	# rust and grating the shaft is built out of
	_mats["struct"].albedo_color = (v["wall"] as Color).lerp(Color.WHITE, 0.4)
	_mats["walk"].albedo_color = (v["wall"] as Color).lerp(Color.WHITE, 0.25)
	# work lamps are sodium everywhere, whatever the variant: a cyan strip
	# light reads as sci-fi, and this place is a foundry
	_glow_mat.albedo_color = (v["lamp"] as Color).lerp(Color8(255, 176, 86), 0.7)


## Advance the shaft. `direction` is +1 climbing (the world streams downward
## past you) and -1 falling.
func advance(metres: float, direction: float) -> void:
	_scroll += metres * direction
	_wall_mat.set_shader_parameter("scroll", _scroll)
	for level in _levels:
		level.position.y -= metres * direction
		while level.position.y < -_span * 0.5:
			level.position.y += _span
		while level.position.y > _span * 0.5:
			level.position.y -= _span
