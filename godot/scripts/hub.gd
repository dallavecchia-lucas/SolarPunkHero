class_name Hub
extends Node3D
## The intersection: a junction hall where a vertical shaft meets four
## galleries, built in the same language as the shafts — grating, rusted
## steel, pipe runs, ring galleries, warm sodium light.
##
## It is a PLACE, not a transition effect. There is no cut into it and no cut
## out of it: the camera flies in through one of its doorways, hovers over the
## well while you choose, and flies out through another. Everything here is
## solid geometry with real holes in it, so the hall you came from is visible
## behind you the whole time you are deciding.
##
## Layout, all in metres:
##
##   60 x 60 footprint, 46 to the roof
##   a 17 m-radius well in the middle of the floor, and the same hole above
##   four doorways in the walls, 28 wide by 19 high — the hall's own section
##   two gallery rings inside, at 12 m and 24 m

const HALF := 30.0            ## half the chamber's footprint
const CEILING := 46.0
const WELL_R := Tuning.SHAFT_WELL
const DOOR_W := Tuning.TUN_HW         ## half-width of a hall doorway
const DOOR_H := Tuning.CAM_Y + Tuning.TUN_CEIL
const HOVER_Y := 7.0          ## where the camera comes to rest over the well
## Long on purpose. The real tube is placed at the far end of this, so it has
## to appear beyond the fog — otherwise it pops into existence in plain view
## the moment you commit.
const STUB := 70.0
const SEGMENTS := 36

## The six faces, in chamber space. One of them is where you came in.
const FACES := [
	{"key": "north", "dir": Vector3(0, 0, -1), "label": "NORTH"},
	{"key": "south", "dir": Vector3(0, 0, 1), "label": "SOUTH"},
	{"key": "west", "dir": Vector3(-1, 0, 0), "label": "WEST"},
	{"key": "east", "dir": Vector3(1, 0, 0), "label": "EAST"},
	{"key": "up", "dir": Vector3(0, 1, 0), "label": "UP"},
	{"key": "down", "dir": Vector3(0, -1, 0), "label": "DOWN"},
]

var entry_face := 1           ## index into FACES: the way you came in
var exit_variants := {}       ## face index -> variant index
var locked := -1

var _mats := {}
var _glow_mat: StandardMaterial3D
var _stub_mats := {}
var _stubs := {}


func _ready() -> void:
	_build_materials()
	_build_floor_and_roof()
	_build_walls()
	_build_galleries()
	_build_services()
	_build_stubs()
	_build_deeps()


## What the well looks down onto, and what the roof opening looks up at. The
## chamber sits on the same shaft the FALL and CLIMB sections run through, so
## it gets the same fire below and the same daylight above.
func _build_deeps() -> void:
	# far enough out that a launch down the well is long over before the
	# chamber (and these with it) is hidden — otherwise you fly through them
	for spec in [[-165.0, Color8(255, 158, 56), Color8(191, 46, 15), 1.0],
			[CEILING + 175.0, Color8(214, 238, 255), Color8(96, 132, 168), 0.8]]:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/furnace.gdshader")
		mat.set_shader_parameter("core_color", spec[1])
		mat.set_shader_parameter("edge_color", spec[2])
		mat.set_shader_parameter("strength", spec[3])
		var disc := CylinderMesh.new()
		disc.top_radius = WELL_R * 1.9
		disc.bottom_radius = WELL_R * 1.9
		disc.height = 0.1
		disc.radial_segments = SEGMENTS
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = mat
		mi.position.y = spec[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ---- materials --------------------------------------------------------------
func _build_materials() -> void:
	_mats["struct"] = _textured("rusty_metal", 0.5, true)
	_mats["walk"] = _textured("metal_grate_rusty", 1.1, false)
	_mats["plate"] = _textured("metal_plate", 0.8, false)
	_mats["wall"] = _textured("factory_wall", 0.42, false)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _textured(asset: String, scale: float, with_rough: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.9
	mat.metallic = 0.1
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
	var normal := "res://assets/textures/%s_nor.png" % asset
	if ResourceLoader.exists(normal):
		mat.normal_enabled = true
		mat.normal_texture = load(normal)
	if with_rough:
		mat.roughness_texture = load("res://assets/textures/%s_rough.png" % asset)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	# same reason as the shafts: the key light is from above, and half of this
	# room is read from underneath
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.28
	return mat


# ---- shell ------------------------------------------------------------------
## Floor and roof are square slabs with a round hole punched through the
## middle — the well the shaft runs through.
func _build_floor_and_roof() -> void:
	for y in [0.0, CEILING]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in SEGMENTS:
			var a0 := TAU * float(i) / SEGMENTS
			var a1 := TAU * float(i + 1) / SEGMENTS
			var inner0 := Vector2(cos(a0), sin(a0)) * WELL_R
			var inner1 := Vector2(cos(a1), sin(a1)) * WELL_R
			var outer0 := _square_edge(a0)
			var outer1 := _square_edge(a1)
			var quad := [inner0, inner1, outer1, outer0]
			var order := [0, 1, 2, 0, 2, 3] if y == 0.0 else [3, 2, 1, 3, 1, 0]
			for k in order:
				var p: Vector2 = quad[k]
				st.set_uv(Vector2(p.x, p.y))
				st.add_vertex(Vector3(p.x, y, p.y))
		_commit(st, _mats["walk"] if y == 0.0 else _mats["struct"])

	# a rim around the well, so the hole has a lip rather than an edge
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(rim, WELL_R - 0.5, WELL_R + 0.4, 0.3, 0.6, 0.0, TAU)
	_commit(rim, _mats["plate"])


## Where the square boundary sits at a given angle.
func _square_edge(angle: float) -> Vector2:
	var d := Vector2(cos(angle), sin(angle))
	var scale := HALF / maxf(absf(d.x), absf(d.y))
	return d * scale


## Four walls, each with a doorway cut out of it: built as three panels around
## the hole rather than a quad with a texture of a door on it.
func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := SurfaceTool.new()
	frame.begin(Mesh.PRIMITIVE_TRIANGLES)

	for face in FACES:
		var dir: Vector3 = face["dir"]
		if absf(dir.y) > 0.5:
			continue
		var basis := Basis.looking_at(-dir, Vector3.UP)
		# panel either side of the doorway, and the lintel over it
		_panel(st, basis, -(HALF + DOOR_W) * 0.5, CEILING * 0.5, HALF - DOOR_W, CEILING)
		_panel(st, basis, (HALF + DOOR_W) * 0.5, CEILING * 0.5, HALF - DOOR_W, CEILING)
		_panel(st, basis, 0.0, (DOOR_H + CEILING) * 0.5, DOOR_W * 2.0, CEILING - DOOR_H)
		# a heavy frame around the opening
		for side in [-1.0, 1.0]:
			_box(frame, basis * Vector3(side * DOOR_W, DOOR_H * 0.5, HALF),
				Vector3(1.0, DOOR_H, 1.6), basis)
		_box(frame, basis * Vector3(0, DOOR_H, HALF),
			Vector3(DOOR_W * 2.0 + 2.0, 1.0, 1.6), basis)

	_commit(st, _mats["wall"])
	_commit(frame, _mats["plate"])


func _panel(st: SurfaceTool, basis: Basis, x: float, y: float, w: float,
		h: float) -> void:
	if w <= 0.01 or h <= 0.01:
		return
	_box(st, basis * Vector3(x, y, HALF), Vector3(w, h, 0.8), basis)


# ---- galleries and services -------------------------------------------------
## Two ring galleries around the well, the same construction as the shafts',
## so the chamber reads as a landing ON the shaft rather than a different room.
func _build_galleries() -> void:
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	for level in [12.0, 24.0]:
		var inner := WELL_R + 3.0
		_ring(walk, inner, HALF - 2.0, level, 0.35, 0.0, TAU)
		for rail_y in [0.62, 1.18]:
			_ring(st, inner - 0.06, inner + 0.06, level + rail_y, 0.1, 0.0, TAU)
		for i in 28:
			var a := TAU * float(i) / 28.0
			_box_at(st, a, inner, level + 0.62, Vector3(0.12, 1.25, 0.12))
			if i % 4 == 0:
				_box_at(st, a, (inner + HALF) * 0.5, level - 0.5,
					Vector3(HALF - inner, 0.3, 0.35), a)
		# under-deck lighting, as in the shaft
		for i in 6:
			var a0 := TAU * float(i) / 6.0
			_ring(glow, inner + 0.6, inner + 0.85, level - 0.3, 0.12, a0, a0 + 0.55)

	_commit(walk, _mats["walk"])
	_commit(st, _mats["struct"])
	_commit(glow, _glow_mat)


## Pipe runs up the corners, lamps, and gantries over the well.
func _build_services() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205

	# corner pipe stacks
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var base := Vector3(cx * (HALF - 2.0), CEILING * 0.5, cz * (HALF - 2.0))
			for i in 5:
				var off := Vector3(cx * rng.randf_range(0.0, 2.4), 0.0,
					cz * rng.randf_range(0.0, 2.4))
				var w := rng.randf_range(0.3, 0.8)
				_box(st, base + off, Vector3(w, CEILING, w))

	# Gantries over the well — as two cantilevers with the middle left out.
	# A full span crosses the column the player falls down, and the camera
	# flies straight through the beam and its light strip.
	var gap: float = Tuning.SHAFT_LIMIT + 4.0
	for i in 2:
		var angle := PI * 0.5 * float(i) + 0.4
		var basis := Basis(Vector3.UP, -angle)
		var reach: float = HALF - 2.0 - gap
		for side in [-1.0, 1.0]:
			var mid: float = side * (gap + reach * 0.5)
			var at := basis * Vector3(0, CEILING - 5.0, mid)
			_box(st, at, Vector3(2.4, 0.4, reach), basis)
			_box(st, at + Vector3(0, 1.0, 0), Vector3(0.3, 2.0, reach), basis)
			_box(glow, at - Vector3(0, 0.4, 0), Vector3(0.5, 0.12, reach * 0.85), basis)

	# lamps around the well rim: the ring of light you hover inside
	for i in 16:
		var a := TAU * float(i) / 16.0
		_box_at(glow, a, WELL_R + 1.6, 1.1, Vector3(0.3, 0.3, 0.3))
		_box_at(st, a, WELL_R + 1.6, 0.5, Vector3(0.16, 1.1, 0.16))

	_commit(st, _mats["struct"])
	_commit(glow, _glow_mat)


# ---- exit stubs -------------------------------------------------------------
## Each doorway opens onto a real piece of tube, tinted with the variant that
## lies that way. Previously these were painted rectangles; now you are looking
## down an actual passage, and the one you pick simply continues.
func _build_stubs() -> void:
	for i in FACES.size():
		var face: Dictionary = FACES[i]
		var dir: Vector3 = face["dir"]
		var holder := Node3D.new()
		add_child(holder)
		_stubs[i] = holder

		var mat := _textured("factory_wall", 0.42, false)
		mat.emission_energy_multiplier = 0.4
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_stub_mats[i] = mat

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dressing := SurfaceTool.new()
		dressing.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lights := SurfaceTool.new()
		lights.begin(Mesh.PRIMITIVE_TRIANGLES)

		if absf(dir.y) > 0.5:
			# a length of shaft above or below the chamber, dressed like one:
			# an undressed tube reads as a fog-filled hole, not as a way out
			var sign := signf(dir.y)
			var base: float = 0.0 if sign < 0.0 else CEILING
			for ring_i in 5:
				var ry: float = base + sign * (9.0 + 13.0 * float(ring_i))
				_ring(dressing, WELL_R - 4.0, WELL_R, ry, 0.35, 0.0, TAU)
				_ring(dressing, WELL_R - 4.06, WELL_R - 3.94, ry + 0.8, 0.1, 0.0, TAU)
				for k in 14:
					var a := TAU * float(k) / 14.0
					_box_at(dressing, a, WELL_R - 4.0, ry + 0.6,
						Vector3(0.12, 1.2, 0.12))
					if k % 3 == 0:
						_box_at(lights, a, WELL_R - 3.4, ry + 1.3,
							Vector3(0.26, 0.26, 0.26))
				for k in 8:
					var a := TAU * float(k) / 8.0
					_box_at(dressing, a, WELL_R - 0.8, base + sign * STUB * 0.5,
						Vector3(0.5, STUB, 0.5))
			for seg in SEGMENTS:
				var a0 := TAU * float(seg) / SEGMENTS
				var a1 := TAU * float(seg + 1) / SEGMENTS
				var y0: float = 0.0 if sign < 0.0 else CEILING
				var y1: float = y0 + sign * STUB
				var p0 := Vector2(cos(a0), sin(a0)) * WELL_R
				var p1 := Vector2(cos(a1), sin(a1)) * WELL_R
				var quad := [
					Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y),
					Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y),
				]
				for k in [0, 2, 1, 0, 3, 2]:
					st.set_uv(Vector2(quad[k].x + quad[k].z, quad[k].y))
					st.add_vertex(quad[k])
		else:
			# a length of hall beyond the doorway
			var basis := Basis.looking_at(-dir, Vector3.UP)
			var z0 := HALF
			var z1 := HALF + STUB
			var corners := [
				Vector3(-DOOR_W, 0.0, 0.0), Vector3(DOOR_W, 0.0, 0.0),
				Vector3(DOOR_W, DOOR_H, 0.0), Vector3(-DOOR_W, DOOR_H, 0.0),
			]
			for c in 4:
				var a: Vector3 = corners[c]
				var b: Vector3 = corners[(c + 1) % 4]
				var quad := [
					basis * Vector3(a.x, a.y, z0), basis * Vector3(b.x, b.y, z0),
					basis * Vector3(b.x, b.y, z1), basis * Vector3(a.x, a.y, z1),
				]
				for k in [0, 1, 2, 0, 2, 3]:
					st.set_uv(Vector2(quad[k].x + quad[k].z, quad[k].y))
					st.add_vertex(quad[k])
			# lamps down the sides of the stub
			for k in 8:
				var lz := HALF + 6.0 + 8.0 * float(k)
				for side in [-1.0, 1.0]:
					_box(lights, basis * Vector3(side * (DOOR_W - 0.8), DOOR_H - 1.2, lz),
						Vector3(0.3, 0.3, 2.2), basis)

		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)

		dressing.generate_normals()
		var dress_mi := MeshInstance3D.new()
		dress_mi.mesh = dressing.commit()
		dress_mi.material_override = _mats["struct"]
		dress_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(dress_mi)

		lights.generate_normals()
		var light_mi := MeshInstance3D.new()
		light_mi.mesh = lights.commit()
		light_mi.material_override = _glow_mat
		light_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(light_mi)


# ---- state ------------------------------------------------------------------
## Deal destinations for this crossing. The face you arrived through keeps the
## variant you were already in, because it is the same tube.
func roll(entry: int, current_variant: int) -> void:
	entry_face = entry
	locked = -1

	# the chamber wears the palette of the tube you arrived in, so flying in
	# is a continuation rather than an arrival somewhere else
	var here: Dictionary = Tuning.VARIANTS[current_variant]
	for key in ["struct", "walk", "plate", "wall"]:
		# a light hand: tinted too far toward white, the big floor and wall
		# panels wash out and the textures stop reading at all
		var lift: float = {"struct": 0.18, "walk": 0.05, "plate": 0.12, "wall": 0.1}[key]
		# and darker than the tube it joins, so the chamber reads as a space you
		# are inside rather than a lightbox at the end of the hall
		var tint: Color = (here["wall"] as Color).lerp(Color.WHITE, lift) * 0.72
		_mats[key].albedo_color = tint
		_mats[key].emission = tint * 0.45
	_glow_mat.albedo_color = (here["lamp"] as Color).lerp(Color8(255, 176, 86), 0.7)
	var pool := Tuning.roll_exit_variants()
	var n := 0
	for i in FACES.size():
		if i == entry:
			exit_variants[i] = current_variant
		else:
			exit_variants[i] = pool[n % pool.size()]
			n += 1
		var v: Dictionary = Tuning.VARIANTS[exit_variants[i]]
		_stub_mats[i].albedo_color = (v["wall"] as Color).lerp(Color.WHITE, 0.2)
		_stub_mats[i].emission = v["dark"]


## Which exit the player is looking at, or -1. The entry is excluded: you
## cannot pick the way you came in.
func aim(look_dir: Vector3) -> int:
	var best := -1
	var best_dot := -1.0
	for i in FACES.size():
		if i == entry_face:
			continue
		var d: float = look_dir.dot(FACES[i]["dir"])
		if d > best_dot:
			best_dot = d
			best = i
	locked = best if best_dot > Tuning.LOCK_DOT else -1
	return locked


func locked_label() -> String:
	if locked < 0:
		return ""
	var v: Dictionary = Tuning.VARIANTS[exit_variants[locked]]
	var kind := "SHAFT" if absf((FACES[locked]["dir"] as Vector3).y) > 0.5 else "HALL"
	return "%s · %s %s" % [FACES[locked]["label"], v["name"], kind]


# ---- primitives -------------------------------------------------------------
func _commit(st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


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
		for face in [[0, 1, 2, 3], [3, 2, 1, 0]]:
			var h := half if face[0] == 0 else -half
			for k in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = pts[face[k]]
				st.set_uv(Vector2(p.x, p.y))
				st.add_vertex(Vector3(p.x, y + h, p.y))


func _box_at(st: SurfaceTool, angle: float, radius: float, y: float, size: Vector3,
		yaw: float = INF) -> void:
	var basis := Basis.IDENTITY
	if yaw != INF:
		basis = Basis(Vector3.UP, -yaw)
	_box(st, Vector3(cos(angle) * radius, y, sin(angle) * radius), size, basis)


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
