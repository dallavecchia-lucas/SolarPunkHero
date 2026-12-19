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

const TUN_R := Tuning.SHAFT_R           ## 26 m: the shaft is its own space
const HEIGHT := 260.0
const LEVEL_GAP := Tuning.SHAFT_LEVEL_GAP
const LEVELS := 15
const WELL_R := Tuning.SHAFT_WELL       ## inner edge of the galleries
const SEGMENTS := 36                    ## facets around a ring

var _wall_mat: ShaderMaterial
var _wall_root: Node3D
var _wall_mesh: MeshInstance3D
var _clamped := false
var _mats := {}
var _glow_mat: StandardMaterial3D
var _levels: Array[Node3D] = []
var _furnace: Node3D
var _scroll := 0.0
var _span := 0.0


func _ready() -> void:
	_span = LEVELS * LEVEL_GAP
	_build_materials()
	_wall_root = Node3D.new()
	add_child(_wall_root)
	_build_wall()
	_build_levels()
	_build_furnace()
	set_variant(0)


func _build_materials() -> void:
	_mats["struct"] = _textured("rusty_metal", 0.45, true)
	_mats["walk"] = _textured("metal_grate_rusty", 0.7, false)
	_mats["plate"] = _textured("metal_plate", 0.5, false)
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
		mat.set_meta("rough_map", true)   # so a zone re-skin swaps it too
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	# A faint self-illumination, which the hall does not need and the shaft
	# cannot do without: the key light comes from above, so every gallery,
	# bridge and platform is seen from underneath and would otherwise be a
	# flat black cut-out.
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.42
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
	_wall_root.add_child(mi)
	_wall_mesh = mi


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
		for key in ["struct", "walk", "plate", "glow"]:
			parts[key] = SurfaceTool.new()
			parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)

		_build_gallery(parts, rng, i)
		_build_services(parts, rng, i)

		for key in ["struct", "walk", "plate"]:
			_commit(level, parts[key], _mats[key])
		_commit(level, parts["glow"], _glow_mat)


func _commit(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## A gallery level. Four kinds, dealt in rotation with jitter, because a stack
## of identical donuts reads as a corridor texture rather than a place:
##
##   RING     a full circuit, wide deck — the main working level
##   BROKEN   an arc of it, with the rest of the circumference open
##   NARROW   a thin catwalk further out, with square landings hung off it
##   SPUR     a short arc plus cantilevered platforms reaching into the well
##
## Bridges are dealt separately, on top of whichever kind came up.
func _build_gallery(parts: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var walk: SurfaceTool = parts["walk"]
	var plate: SurfaceTool = parts["plate"]
	var st: SurfaceTool = parts["struct"]

	var kind := index % 4
	var start := rng.randf_range(0.0, TAU)
	var sweep := TAU
	var inner := WELL_R + rng.randf_range(-0.5, 0.8)

	match kind:
		1:
			sweep = TAU * rng.randf_range(0.5, 0.72)
		2:
			inner = WELL_R + rng.randf_range(3.5, 5.5)   # thin, set back
		3:
			sweep = TAU * rng.randf_range(0.3, 0.45)

	_ring(walk, inner, TUN_R - 0.1, 0.0, 0.35, start, start + sweep)
	_railing(st, inner, 0.0, start, start + sweep)
	_brackets(st, inner, start, sweep)

	# landings and cantilevers, hung off the lighter kinds
	if kind == 2:
		for i in 3:
			var a: float = start + sweep * (0.18 + 0.3 * float(i))
			_platform(plate, st, parts["glow"], a, WELL_R + 1.6, 0.0, 5.0, 4.0)
	elif kind == 3:
		for i in 2:
			var a: float = start + sweep + PI * (0.4 + 0.7 * float(i))
			_platform(plate, st, parts["glow"], a, WELL_R + 2.4, 0.0, 6.5, 5.0)

	# a bridge over the well, on roughly every third level
	if index % 3 == 1:
		_bridge(plate, st, parts["glow"], rng, index)


## Railing: two rails and posts along an arc.
func _railing(st: SurfaceTool, radius: float, y: float, a0: float, a1: float) -> void:
	for rail_y in [0.62, 1.18]:
		_ring(st, radius - 0.06, radius + 0.06, y + rail_y, 0.1, a0, a1)
	var posts := int((a1 - a0) / TAU * 26.0)
	for i in posts + 1:
		var a: float = a0 + (a1 - a0) * (float(i) / maxf(1.0, float(posts)))
		_box_at(st, a, radius, y + 0.62, Vector3(0.12, 1.25, 0.12))


## Diagonal braces carrying a deck back to the wall.
func _brackets(st: SurfaceTool, inner: float, start: float, sweep: float) -> void:
	var count := maxi(4, int(sweep / TAU * 14.0))
	for i in count:
		var a: float = start + sweep * (float(i) / count)
		_box_at(st, a, (inner + TUN_R) * 0.5, -0.5,
			Vector3(TUN_R - inner, 0.3, 0.35), a)


## A square platform cantilevered off the gallery, with its own rail and props.
func _platform(plate: SurfaceTool, st: SurfaceTool, glow: SurfaceTool, angle: float,
		radius: float, y: float, length: float, width: float) -> void:
	var centre_r := radius - length * 0.5
	_box_at(plate, angle, centre_r, y, Vector3(length, 0.3, width), angle)
	_box_at(st, angle, centre_r, y - 0.8, Vector3(length * 0.8, 0.25, 0.25), angle)
	for side in [-1.0, 1.0]:
		var offset_a: float = angle + side * (width * 0.5) / maxf(1.0, centre_r)
		_box_at(st, offset_a, centre_r, y + 0.6, Vector3(length, 0.09, 0.09), angle)
	# a lamp under the lip: nothing lights these from below otherwise
	_box_at(glow, angle, centre_r, y - 0.35, Vector3(length * 0.5, 0.12, 0.3), angle)


## A bridge across the well.
##
## Full-diameter spans would run straight through the diver, so they are dealt
## as either a chord that passes outside the flight path, or a broken span
## whose middle section is missing — which also looks like somewhere a complex
## this old would have given up on repairing.
func _bridge(plate: SurfaceTool, st: SurfaceTool, glow: SurfaceTool,
		rng: RandomNumberGenerator, index: int) -> void:
	var angle := rng.randf_range(0.0, TAU)
	# clear of the diver AND of their wings, but well inside the gallery edge,
	# or the span hides under the decks and never reads as a bridge at all
	var clear: float = Tuning.SHAFT_LIMIT + 2.0
	var width := rng.randf_range(4.0, 6.0)
	var basis := Basis(Vector3.UP, -angle)

	if index % 2 == 1:
		# chord: offset far enough out that the well stays clear
		var offset: float = clear + rng.randf_range(0.0, 2.5)
		var half: float = sqrt(maxf(1.0, TUN_R * TUN_R - offset * offset))
		var centre := Vector3(cos(angle) * offset, 0.0, sin(angle) * offset)
		_bridge_deck(plate, st, glow, centre, basis, half * 2.0, width, angle)
	else:
		# broken span: two cantilevers reaching in, with the middle gone
		var half_gap: float = clear
		var length: float = TUN_R - half_gap
		for side in [-1.0, 1.0]:
			var mid: float = side * (half_gap + length * 0.5)
			var centre := Vector3(-sin(angle) * mid, 0.0, cos(angle) * mid)
			_bridge_deck(plate, st, glow, centre, basis, length, width, angle)


## One deck of bridge: plating, kerb rails and a truss underneath.
func _bridge_deck(plate: SurfaceTool, st: SurfaceTool, glow: SurfaceTool,
		centre: Vector3, basis: Basis, length: float, width: float,
		angle: float) -> void:
	_box_raw(plate, centre, Vector3(width, 0.3, length), basis)
	for side in [-1.0, 1.0]:
		var rail := centre + basis * Vector3(side * width * 0.5, 0.65, 0.0)
		_box_raw(st, rail, Vector3(0.1, 0.1, length), basis)
		for i in int(length / 2.2):
			var post := centre + basis * Vector3(side * width * 0.5, 0.35,
				-length * 0.5 + 1.1 + i * 2.2)
			_box_raw(st, post, Vector3(0.1, 1.3, 0.1), basis)
	# truss below, so the span does not look like a floating plank
	_box_raw(st, centre + basis * Vector3(0, -0.9, 0),
		Vector3(0.3, 1.2, length * 0.98), basis)
	# light runs above and below, so the span reads whether you are falling
	# toward it or climbing under it
	_box_raw(glow, centre + basis * Vector3(0, -0.28, 0),
		Vector3(0.5, 0.12, length * 0.82), basis)
	for side in [-1.0, 1.0]:
		_box_raw(glow, centre + basis * Vector3(side * width * 0.42, 0.2, 0),
			Vector3(0.16, 0.1, length * 0.88), basis)


## The services: this is what stops a big round room reading as a pipe.
##
## Vertical runs are built one module tall so they join seamlessly as levels
## wrap, with bundles, elbows, valve wheels and wall brackets scattered across
## them. Plus ladders, lamps and the chains hanging through the well.
func _build_services(parts: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var st: SurfaceTool = parts["struct"]
	var glow: SurfaceTool = parts["glow"]

	# --- vertical pipe runs, hugging the wall ------------------------------
	for i in 11:
		var a: float = TAU * (float(i) / 11.0) + 0.2
		var r: float = TUN_R - rng.randf_range(0.5, 1.6)
		var w: float = rng.randf_range(0.3, 0.9)
		_box_at(st, a, r, LEVEL_GAP * 0.5, Vector3(w, LEVEL_GAP + 0.2, w))
		# flange collars, so a pipe is not one long prism
		for k in 2:
			var y: float = LEVEL_GAP * (0.3 + 0.4 * float(k))
			_box_at(st, a, r, y, Vector3(w * 1.35, 0.3, w * 1.35))
		# wall brackets
		_box_at(st, a, (r + TUN_R) * 0.5, LEVEL_GAP * 0.22,
			Vector3(TUN_R - r, 0.18, 0.5), a)

	# --- bundles: three small pipes running together -----------------------
	for i in 3:
		var a: float = TAU * rng.randf()
		var r: float = TUN_R - rng.randf_range(0.6, 1.2)
		for k in 3:
			var da: float = (float(k) - 1.0) * 0.5 / r
			_box_at(st, a + da, r, LEVEL_GAP * 0.5,
				Vector3(0.22, LEVEL_GAP + 0.2, 0.22))

	# --- horizontal runs with elbows, wrapping part of the wall ------------
	for i in 2:
		var a0: float = TAU * rng.randf()
		var arc: float = rng.randf_range(0.5, 1.5)
		var y: float = rng.randf_range(2.0, LEVEL_GAP - 2.0)
		var r: float = TUN_R - rng.randf_range(0.8, 1.8)
		var w: float = rng.randf_range(0.3, 0.55)
		_ring(st, r - w * 0.5, r + w * 0.5, y, w, a0, a0 + arc)
		# elbows turning the run up the wall at each end
		for a in [a0, a0 + arc]:
			_box_at(st, a, r, y + 1.1, Vector3(w, 2.2, w))
			_box_at(st, a, r, y + 2.2, Vector3(w * 1.3, w * 1.3, w * 1.3))

	# --- valve wheels and junction boxes -----------------------------------
	for i in 4:
		var a: float = TAU * rng.randf()
		var y: float = rng.randf_range(1.5, LEVEL_GAP - 1.5)
		var r: float = TUN_R - rng.randf_range(1.2, 2.0)
		if rng.randf() < 0.5:
			_valve(st, a, r, y)
		else:
			_box_at(st, a, r, y, Vector3(1.1, 1.4, 0.8), a)

	# --- a ladder from this level up to the next ---------------------------
	var ladder_a := TAU * rng.randf()
	for side in [-1.0, 1.0]:
		var offset: float = side * 0.32
		_box_at(st, ladder_a + offset / TUN_R, WELL_R + 0.55, LEVEL_GAP * 0.5,
			Vector3(0.1, LEVEL_GAP, 0.1))
	for i in int(LEVEL_GAP / 0.55):
		_box_at(st, ladder_a, WELL_R + 0.55, 0.4 + i * 0.55, Vector3(0.7, 0.07, 0.07))

	# --- lamps, and the strip lights under the decks -----------------------
	for i in 6:
		var a: float = TAU * (float(i) / 6.0) + float(index) * 0.3
		_box_at(glow, a, WELL_R + 0.3, 1.45, Vector3(0.22, 0.22, 0.22))
	# The key light comes from above, so climbing means looking at the
	# UNDERSIDE of every gallery — without these the shaft is black rings.
	for i in 4:
		var a0: float = TAU * (float(i) / 4.0) + float(index) * 0.4
		_ring(glow, WELL_R + 0.9, WELL_R + 1.15, -0.3, 0.12, a0, a0 + 0.8)

	# --- chains hanging through the well -----------------------------------
	for i in 2:
		var a: float = TAU * (float(i) / 2.0) + float(index) * 0.17
		var r: float = rng.randf_range(WELL_R * 0.55, WELL_R * 0.85)
		_box_at(st, a, r, LEVEL_GAP * 0.5, Vector3(0.12, LEVEL_GAP + 0.2, 0.12))


## A valve wheel on the wall: rim, hub and spokes.
func _valve(st: SurfaceTool, angle: float, radius: float, y: float) -> void:
	var centre := Vector3(cos(angle) * radius, y, sin(angle) * radius)
	var basis := Basis(Vector3.UP, -angle)
	_box_raw(st, centre, Vector3(0.3, 0.3, 0.5), basis)          # stem
	for i in 4:
		var turn := Basis(Vector3.FORWARD, PI * float(i) / 4.0)
		_box_raw(st, centre + basis * Vector3(0, 0, 0.35),
			Vector3(1.5, 0.12, 0.12), basis * turn)               # spokes
	for i in 8:
		var a := TAU * float(i) / 8.0
		_box_raw(st, centre + basis * Vector3(cos(a) * 0.72, sin(a) * 0.72, 0.35),
			Vector3(0.3, 0.3, 0.14), basis)                       # rim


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
	mi.position.y = -105.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_furnace.add_child(mi)

	# a second, nearer veil so the light reads as filling the shaft, not as a
	# lid sitting at the bottom of it
	var veil := mi.duplicate()
	veil.position.y = -58.0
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
	sky.position.y = 112.0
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
	_box_raw(st, Vector3(cos(angle) * radius, y, sin(angle) * radius), size, basis)


## A box at an explicit position and orientation.
func _box_raw(st: SurfaceTool, centre: Vector3, size: Vector3,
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


# ---- palette and motion -----------------------------------------------------
func set_variant(index: int) -> void:
	var v: Dictionary = Tuning.VARIANTS[index % Tuning.VARIANTS.size()]
	_wall_mat.set_shader_parameter("wall_tex", Tuning.tex(v, "shaft_wall"))
	for key in ["struct", "walk", "plate"]:
		Tuning.apply_tex(_mats[key], v, key)
	_wall_mat.set_shader_parameter("base_color", v["wall"])
	_wall_mat.set_shader_parameter("sig_color", v["sig"])
	# lean the tint off the textures: full-strength variant colour buries the
	# rust and grating the shaft is built out of
	for key in ["struct", "walk", "plate"]:
		var lift: float = {"struct": 0.4, "walk": 0.25, "plate": 0.35}[key]
		var tint: Color = (v["wall"] as Color).lerp(Color.WHITE, lift)
		_mats[key].albedo_color = tint
		_mats[key].emission = tint * 0.55
	# work lamps are sodium everywhere, whatever the variant: a cyan strip
	# light reads as sci-fi, and this place is a foundry
	_glow_mat.albedo_color = (v["lamp"] as Color).lerp(Color8(255, 176, 86), 0.7)


## Keep the shaft around the camera — the same arrangement as the hall. The
## wall is re-centred on the camera's height with its scroll compensated, and
## the gallery levels hold their place in space and wrap as they pass.
func track(local_y: float) -> void:
	# The fire below and the daylight above are distances, not objects: they
	# ride with the camera. Left fixed to the node, a long fall eventually
	# flies THROUGH the furnace disc, which fills the screen with flat orange
	# for a few frames — the single worst flash in the whole run.
	if _furnace != null:
		_furnace.position.y = local_y
	if _clamped:
		return
	_wall_root.position.y = local_y
	_scroll = local_y - HEIGHT * 0.5
	_wall_mat.set_shader_parameter("scroll", _scroll)
	for level in _levels:
		while level.position.y < local_y - _span * 0.5:
			level.position.y += _span
		while level.position.y > local_y + _span * 0.5:
			level.position.y -= _span


## Make this shaft stop at the floor (or roof) of an intersection, so the
## chamber is not drawn inside a tube that carries on through it.
func clamp_range(near_y: float, far_y: float) -> void:
	_clamped = true
	var low: float = minf(near_y, far_y)
	var high: float = maxf(near_y, far_y)
	var cyl := _wall_mesh.mesh as CylinderMesh
	cyl.height = high - low
	_wall_root.position.y = (low + high) * 0.5
	_wall_mat.set_shader_parameter("v_scale", cyl.height)
	_scroll = low
	_wall_mat.set_shader_parameter("scroll", _scroll)
	for level in _levels:
		level.visible = level.position.y >= low and level.position.y <= high


## Back to an endless shaft that follows the camera.
func release() -> void:
	_clamped = false
	var cyl := _wall_mesh.mesh as CylinderMesh
	cyl.height = HEIGHT
	_wall_mat.set_shader_parameter("v_scale", HEIGHT)
	for level in _levels:
		level.visible = true
