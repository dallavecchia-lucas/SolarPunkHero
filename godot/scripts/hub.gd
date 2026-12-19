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
## The doorways open straight onto real tubes now, placed while the chamber is
## still beyond the fog. Nothing is previewed and there is no passage to cross
## between the two: where the hall ends, the intersection begins.
const STUB := 0.0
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
var _bulkheads := {}
var _sealed := {}
var _lamps: Array[OmniLight3D] = []


func _ready() -> void:
	_build_materials()
	_build_floor_and_roof()
	_build_walls()
	_build_galleries()
	_build_services()
	_build_detail()
	_build_lights()
	_build_bulkheads()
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
	_mats["wall"] = _textured("factory_wall", 0.8, false)
	_mats["crate"] = _textured("container_side", 0.5, false)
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
		mat.set_meta("rough_map", true)   # so a zone re-skin swaps it too
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	# same reason as the shafts: the key light is from above, and half of this
	# room is read from underneath
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.42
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


## Real lamps, not just ambient. The chamber is the one place the player stops
## moving and looks around, and a flat ambient wash makes a 60 m room read as a
## grey shed. Seven lights: one in each corner over the plant, a warm one
## welling up out of the shaft, and two cool ones under the roof.
func _build_lights() -> void:
	for corner in CORNERS:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(cos(corner) * 23.0, 9.0, sin(corner) * 23.0)
		lamp.light_color = Color8(255, 188, 120)
		lamp.light_energy = 3.2
		lamp.omni_range = 30.0
		lamp.shadow_enabled = false
		add_child(lamp)
		_lamps.append(lamp)

	# The corner lamps sit on the diagonals, so the four aprons — the one
	# stretch you look straight down on the way in — were the darkest floor in
	# the room. One lamp over each.
	for face in FACES:
		var dir: Vector3 = face["dir"]
		if absf(dir.y) > 0.5:
			continue
		var lane := OmniLight3D.new()
		lane.position = dir * 24.0 + Vector3(0, 7.5, 0)
		lane.light_color = Color8(255, 198, 138)
		lane.light_energy = 2.6
		lane.omni_range = 26.0
		lane.shadow_enabled = false
		add_child(lane)
		_lamps.append(lane)

	var well := OmniLight3D.new()
	well.position = Vector3(0, -7.0, 0)
	well.light_color = Color8(255, 150, 70)
	well.light_energy = 5.0
	well.omni_range = 46.0
	well.shadow_enabled = false
	add_child(well)
	_lamps.append(well)

	for i in 2:
		var high := OmniLight3D.new()
		high.position = Vector3(16.0 * (1.0 if i == 0 else -1.0), CEILING - 8.0,
			-16.0 * (1.0 if i == 0 else -1.0))
		high.light_color = Color8(206, 226, 255)
		high.light_energy = 2.4
		high.omni_range = 34.0
		high.shadow_enabled = false
		add_child(high)
		_lamps.append(high)


# ---- detail -----------------------------------------------------------------
## The chamber was a shed: four blank walls round a ring of bare deck. This is
## everything that makes it look worked in.
##
## One rule governs where any of it may go. The player flies through this room,
## so two volumes must stay clear: the WELL COLUMN (the shaft of air down the
## middle, which the diver drops through) and the four DOORWAY LANES (a
## corridor-wide channel in from each opening). Everything below lives in the
## corners between those lanes, or high enough overhead to pass under.
const LANE_HALF := 15.0        ## keep-clear half-width of a doorway approach
const COLUMN_R := 14.0         ## keep-clear radius of the well column
const CORNERS := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]


func _build_detail() -> void:
	var parts := {}
	for key in ["struct", "plate", "crate", "walk", "glow"]:
		parts[key] = SurfaceTool.new()
		parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206

	_detail_floor(parts, rng)
	_detail_lanes(parts, rng)
	_detail_walls(parts, rng)
	_detail_ceiling(parts, rng)

	for key in ["struct", "plate", "crate", "walk"]:
		_commit(parts[key], _mats[key])
	_commit(parts["glow"], _glow_mat)


## Is this spot inside one of the channels the player flies along?
func _in_lane(x: float, z: float) -> bool:
	if Vector2(x, z).length() < COLUMN_R:
		return true
	return (absf(x) < LANE_HALF and absf(z) > LANE_HALF) \
		or (absf(z) < LANE_HALF and absf(x) > LANE_HALF)


func _detail_floor(parts: Dictionary, rng: RandomNumberGenerator) -> void:
	var st: SurfaceTool = parts["struct"]
	var plate: SurfaceTool = parts["plate"]
	var crate: SurfaceTool = parts["crate"]
	var glow: SurfaceTool = parts["glow"]

	# hazard band and railing round the lip of the well, broken at the lanes
	_ring(plate, WELL_R + 0.5, WELL_R + 2.4, 0.08, 0.16, 0.0, TAU)
	for i in 48:
		var a := TAU * float(i) / 48.0
		if i % 2 == 0:
			_box_at(glow, a, WELL_R + 1.4, 0.1, Vector3(0.9, 0.06, 0.5), a)
	for corner in CORNERS:
		var a0: float = corner - 0.52
		var a1: float = corner + 0.52
		for rail_y in [0.6, 1.15]:
			_ring(st, WELL_R + 2.2, WELL_R + 2.35, rail_y, 0.1, a0, a1)
		for k in 6:
			var a: float = a0 + (a1 - a0) * float(k) / 5.0
			_box_at(st, a, WELL_R + 2.3, 0.6, Vector3(0.12, 1.2, 0.12))

	# columns carrying the galleries, set between the lanes
	for i in 8:
		var a := PI * 0.25 * float(i) + PI * 0.125
		var r := 25.0
		if _in_lane(cos(a) * r, sin(a) * r):
			continue
		_box_at(st, a, r, CEILING * 0.5, Vector3(1.8, CEILING, 1.8), a)
		_box_at(plate, a, r, 0.6, Vector3(3.0, 1.2, 3.0), a)

	# plant: machinery blocks, pipe stacks and a control desk in each corner
	for corner in CORNERS:
		var r := 24.0
		var base := Vector3(cos(corner) * r, 0.0, sin(corner) * r)
		var basis := Basis(Vector3.UP, -corner)
		# a cluster rather than one slab: a clean rectangle this size reads as
		# a blank panel from across the room
		_box(plate, base + Vector3(0, 1.8, 0), Vector3(5.4, 3.6, 4.2), basis)
		_box(st, base + basis * Vector3(0, 4.1, 0), Vector3(5.8, 0.6, 4.6), basis)
		_box(plate, base + basis * Vector3(3.6, 2.6, -0.6), Vector3(2.4, 5.2, 2.4), basis)
		_box(st, base + basis * Vector3(3.6, 5.5, -0.6), Vector3(2.8, 0.7, 2.8), basis)
		_box(plate, base + basis * Vector3(-3.4, 1.1, 1.0), Vector3(1.8, 2.2, 2.0), basis)
		# ribs across the front, a ladder up the side, pipes off the top
		for k in 4:
			_box(st, base + basis * Vector3(-2.0 + 1.35 * float(k), 1.8, 2.2),
				Vector3(0.3, 3.4, 0.3), basis)
		for k in 6:
			_box(st, base + basis * Vector3(2.6, 0.5 + 0.6 * float(k), 2.2),
				Vector3(0.9, 0.1, 0.1), basis)
		for k in 3:
			var off := basis * Vector3(-1.6 + 1.6 * float(k), 6.0, 0.6)
			_box(st, base + off, Vector3(0.5, 4.2, 0.5))
			_box(st, base + off + Vector3(0, 2.3, 0), Vector3(0.75, 0.4, 0.75))
		_box(glow, base + basis * Vector3(0, 2.4, 2.3), Vector3(2.2, 0.45, 0.2), basis)
		_box(glow, base + basis * Vector3(3.6, 4.6, 0.7), Vector3(1.4, 0.3, 0.15), basis)
		# a desk and a couple of lamps beside it
		_box(st, base + basis * Vector3(4.6, 0.9, 0.0), Vector3(1.2, 1.8, 2.6), basis)
		_box(glow, base + basis * Vector3(4.6, 1.9, 0.0), Vector3(1.0, 0.12, 2.0), basis)

	# crates, drums and spare plate stacked where it is out of the way
	for i in 14:
		var a: float = CORNERS[i % 4] + rng.randf_range(-0.42, 0.42)
		var r: float = rng.randf_range(20.0, 28.0)
		var x := cos(a) * r
		var z := sin(a) * r
		if _in_lane(x, z):
			continue
		var h := rng.randf_range(1.2, 2.6)
		var w := rng.randf_range(1.6, 3.2)
		_box(crate, Vector3(x, h * 0.5, z), Vector3(w, h, w * 0.8),
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)))
		if rng.randf() < 0.45:
			_box(crate, Vector3(x + rng.randf_range(-0.4, 0.4), h + 0.6, z),
				Vector3(w * 0.7, 1.2, w * 0.6), Basis(Vector3.UP, rng.randf()))

	# floor hatches, so the deck itself is not one flat sheet
	for i in 6:
		var a: float = CORNERS[i % 4] + rng.randf_range(-0.6, 0.6)
		var r: float = rng.randf_range(19.5, 27.0)
		if _in_lane(cos(a) * r, sin(a) * r):
			continue
		_box_at(plate, a, r, 0.06, Vector3(3.2, 0.12, 3.2), a)


## Dress the apron between a doorway and the lip of the well. Everything else
## in the room is pushed into the four corners to keep the channels clear,
## which left thirteen metres of bare deck on the one stretch the player
## actually looks at on the way in. A laid deck panel, kerbs, a cable trough,
## bollard lamps, the hall's own aisle lines carried through, and a gantry
## overhead — all outside the flight path, and nothing at all above the deck
## within ten metres of the centreline.
func _detail_lanes(parts: Dictionary, rng: RandomNumberGenerator) -> void:
	var st: SurfaceTool = parts["struct"]
	var plate: SurfaceTool = parts["plate"]
	var crate: SurfaceTool = parts["crate"]
	var walk: SurfaceTool = parts["walk"]
	var glow: SurfaceTool = parts["glow"]

	var near := WELL_R + 2.9          # just clear of the lip's hazard band
	var far := HALF - 0.5             # just inside the doorway wall
	var mid := (near + far) * 0.5
	var span := far - near

	for face in FACES:
		var dir: Vector3 = face["dir"]
		if absf(dir.y) > 0.5:
			continue
		# local +Z runs out along the lane toward the doorway, local X across it
		var basis := Basis.looking_at(-dir, Vector3.UP)
		var axis := dir * mid

		# Grating runs either side of the painted aisle. One wide deck panel
		# was tried here instead and it only swapped a dark flat sheet for a
		# pale one — broken runs catch the lamps unevenly, which is what
		# actually stops a floor reading as empty. Everything sits clear of
		# the deck rather than on it; coplanar faces z-fight, and at this
		# grazing angle that shows up as a field of flickering stripes.
		for s in [-1.0, 1.0]:
			for k in 5:
				var u := -span * 0.5 + span * (float(k) + 0.5) / 5.0
				_box(walk, axis + basis * Vector3(s * 8.7, 0.08, u),
					Vector3(3.2, 0.1, span / 5.0 - 0.5), basis)
				_box(st, axis + basis * Vector3(s * 8.7, 0.13, u),
					Vector3(3.4, 0.06, 0.18), basis)

		# Down the centre, between the painted lines: alternating grate and
		# plate panels with a drain channel through them. All of it flat, so
		# the channel stays clear, but the deck stops being one dark sheet.
		for k in 6:
			var u := -span * 0.5 + span * (float(k) + 0.5) / 6.0
			var depth := span / 6.0 - 0.45
			if k % 2 == 0:
				_box(walk, axis + basis * Vector3(0, 0.07, u),
					Vector3(10.6, 0.1, depth), basis)
			else:
				_box(plate, axis + basis * Vector3(0, 0.07, u),
					Vector3(10.6, 0.1, depth), basis)
			_box(st, axis + basis * Vector3(0, 0.12, u + depth * 0.5 + 0.22),
				Vector3(11.0, 0.07, 0.2), basis)
		_box(st, axis + Vector3(0, 0.1, 0), Vector3(0.7, 0.16, span), basis)

		# kerbs down both edges, a cable trough outside each one
		for s in [-1.0, 1.0]:
			_box(st, axis + basis * Vector3(s * 10.8, 0.24, 0.0),
				Vector3(0.5, 0.48, span), basis)
			_box(plate, axis + basis * Vector3(s * 12.4, 0.32, 0.0),
				Vector3(1.4, 0.64, span), basis)
			# bollard lamps, stood on the kerb and well out of the channel
			for k in 3:
				var u := -span * 0.5 + span * (float(k) + 0.5) / 3.0
				_box(st, axis + basis * Vector3(s * 10.8, 1.0, u),
					Vector3(0.26, 1.1, 0.26), basis)
				_box(glow, axis + basis * Vector3(s * 10.8, 1.62, u),
					Vector3(0.3, 0.14, 0.3), basis)

		# The hall paints two thin lines down its aisle; carry exactly those
		# through the doorway and across to the lip, so the corridor reads as
		# running into the room rather than stopping at a wall. Chevrons were
		# tried here and at this scale they are enormous glowing slabs.
		for s in [-1.0, 1.0]:
			_box(glow, axis + basis * Vector3(s * Tuning.AISLE, 0.17, 0.0),
				Vector3(0.32, 0.06, span), basis)
		_box(glow, dir * (near + 0.3) + Vector3(0, 0.17, 0),
			Vector3(2.0 * Tuning.AISLE + 0.32, 0.06, 0.32), basis)

		# a service gantry across the lane, high above the doorway head, with
		# hangers and a cable bundle slung under it
		for u in [-span * 0.26, span * 0.3]:
			var y := DOOR_H + 5.0
			_box(st, axis + basis * Vector3(0, y, u), Vector3(23.0, 0.7, 1.1), basis)
			_box(plate, axis + basis * Vector3(0, y - 0.6, u),
				Vector3(22.0, 0.5, 0.5), basis)
			for s in [-1.0, 1.0]:
				_box(st, axis + basis * Vector3(s * 9.0, y + 2.2, u),
					Vector3(0.4, 4.4, 0.4), basis)
			for k in 3:
				_box(st, axis + basis * Vector3(-6.0 + 6.0 * float(k), y - 1.1, u),
					Vector3(0.18, 1.2, 0.18), basis)

		# plant pushed back against the kerb line: nothing in the way, but the
		# edges of the lane stop being two bare strips
		for k in 4:
			var s: float = -1.0 if k % 2 == 0 else 1.0
			var u: float = -span * 0.5 + span * rng.randf_range(0.12, 0.88)
			var w := rng.randf_range(1.4, 2.4)
			var h := rng.randf_range(1.0, 2.2)
			_box(crate, axis + basis * Vector3(s * (13.6 + w * 0.5), h * 0.5, u),
				Vector3(w, h, w * 0.9), basis)


func _detail_walls(parts: Dictionary, rng: RandomNumberGenerator) -> void:
	var st: SurfaceTool = parts["struct"]
	var plate: SurfaceTool = parts["plate"]
	var glow: SurfaceTool = parts["glow"]

	for face in FACES:
		var dir: Vector3 = face["dir"]
		if absf(dir.y) > 0.5:
			continue
		var basis := Basis.looking_at(-dir, Vector3.UP)

		for side in [-1.0, 1.0]:
			# ribs and plate courses up the blank panel beside each doorway
			for k in 4:
				var x: float = side * (DOOR_W + 2.2 + 4.0 * float(k))
				if absf(x) > HALF - 1.0:
					continue
				_box(st, basis * Vector3(x, CEILING * 0.5, HALF - 0.5),
					Vector3(0.9, CEILING, 0.7), basis)
			for belt in [9.0, 20.0, 31.0, 41.0]:
				_box(st, basis * Vector3(side * (HALF + DOOR_W) * 0.5, belt, HALF - 0.6),
					Vector3(HALF - DOOR_W, 0.5, 0.5), basis)
			# pipe runs and a vent
			for k in 2:
				var px: float = side * (DOOR_W + 3.0 + 6.5 * float(k))
				_box(st, basis * Vector3(px, CEILING * 0.5, HALF - 1.4),
					Vector3(0.6, CEILING, 0.6), basis)
			_box(plate, basis * Vector3(side * (DOOR_W + 6.0), 14.0, HALF - 1.0),
				Vector3(4.0, 4.0, 0.5), basis)
			# a lit sign by the opening
			_box(glow, basis * Vector3(side * (DOOR_W + 1.6), DOOR_H - 2.0, HALF - 1.2),
				Vector3(1.6, 0.8, 0.2), basis)

		# A duct run across the full width of the wall with risers and grilles.
		# This is the band the player's eye lands on from the hover point, and
		# it was bare.
		_box(plate, basis * Vector3(0, 24.0, HALF - 2.4), Vector3(HALF * 2.0 - 4.0, 2.6, 2.6), basis)
		for k in 5:
			var dx: float = -HALF + 7.0 + (HALF * 2.0 - 14.0) * float(k) / 4.0
			_box(st, basis * Vector3(dx, 28.0, HALF - 2.4), Vector3(1.6, 8.0, 1.6), basis)
			_box(st, basis * Vector3(dx, 22.0, HALF - 2.4), Vector3(2.2, 1.0, 2.2), basis)
		for k in 4:
			var gx: float = -HALF + 9.0 + (HALF * 2.0 - 18.0) * float(k) / 3.0
			if absf(gx) < DOOR_W + 1.0:
				continue
			_box(plate, basis * Vector3(gx, 15.0, HALF - 1.1), Vector3(3.4, 4.6, 0.5), basis)
			for g in 5:
				_box(st, basis * Vector3(gx, 13.2 + 0.9 * float(g), HALF - 1.5),
					Vector3(3.2, 0.25, 0.3), basis)

		# diagonal bracing on the blank panels
		for side3 in [-1.0, 1.0]:
			var cx: float = side3 * (HALF + DOOR_W) * 0.5
			for d in 2:
				var tilt := 0.62 * (1.0 if d == 0 else -1.0)
				_box(st, basis * Vector3(cx, 34.0, HALF - 1.6),
					Vector3(0.5, 16.0, 0.5), basis * Basis(Vector3.FORWARD, tilt))

		# wall plant up high, where there was nothing but grey
		for side2 in [-1.0, 1.0]:
			var bx: float = side2 * (DOOR_W + 7.0)
			_box(plate, basis * Vector3(bx, 29.0, HALF - 2.2),
				Vector3(6.0, 7.0, 3.2), basis)
			_box(st, basis * Vector3(bx, 33.5, HALF - 2.2),
				Vector3(1.0, 3.0, 1.0), basis)
			_box(glow, basis * Vector3(bx, 27.0, HALF - 3.9),
				Vector3(4.0, 0.3, 0.3), basis)

		# cable tray and lamps over the lintel
		_box(st, basis * Vector3(0, DOOR_H + 3.0, HALF - 1.0),
			Vector3(DOOR_W * 2.0, 0.6, 0.9), basis)
		for k in 3:
			var lx := (float(k) - 1.0) * DOOR_W * 0.6
			_box(glow, basis * Vector3(lx, DOOR_H + 2.2, HALF - 1.4),
				Vector3(1.8, 0.25, 0.5), basis)

	# a high catwalk right round the room, tying the walls together
	_ring(parts["plate"], HALF - 5.0, HALF - 1.5, 34.0, 0.3, 0.0, TAU)
	for i in 32:
		var a := TAU * float(i) / 32.0
		_box_at(st, a, HALF - 5.0, 34.6, Vector3(0.12, 1.2, 0.12))
		if i % 4 == 0:
			_box_at(glow, a, HALF - 4.4, 33.6, Vector3(0.5, 0.14, 0.9), a)
	for rail_y in [35.2, 35.75]:
		_ring(st, HALF - 5.06, HALF - 4.94, rail_y, 0.1, 0.0, TAU)

	# stair towers linking the two galleries, in the corners
	for corner in CORNERS:
		var basis := Basis(Vector3.UP, -corner)
		var base := Vector3(cos(corner) * 26.0, 0.0, sin(corner) * 26.0)
		for flight in 2:
			var y0: float = 12.0 + 6.0 * float(flight)
			var tilt := atan2(6.0, 7.0)
			var side := 1.0 if flight == 0 else -1.0
			_box(plate, base + basis * Vector3(side * 2.0, y0 + 3.0, 0.0),
				Vector3(2.0, 0.3, 9.2), basis * Basis(Vector3.RIGHT, side * tilt))
		_box(plate, base + Vector3(0, 12.0, 0), Vector3(5.0, 0.3, 3.0), basis)


func _detail_ceiling(parts: Dictionary, rng: RandomNumberGenerator) -> void:
	var st: SurfaceTool = parts["struct"]
	var glow: SurfaceTool = parts["glow"]

	# crane rails and a trolley, kept out of the well column
	for i in 2:
		var basis := Basis(Vector3.UP, -PI * 0.5 * float(i))
		var offset := 21.0 * (1.0 if i == 0 else -1.0)
		_box(st, basis * Vector3(offset, CEILING - 9.0, 0.0),
			Vector3(1.0, 1.0, HALF * 2.0 - 6.0), basis)
		_box(st, basis * Vector3(offset, CEILING - 10.6, rng.randf_range(-8.0, 8.0)),
			Vector3(2.6, 2.2, 3.0), basis)

	# chains and hanging lamps over the working floor
	for i in 10:
		var a: float = CORNERS[i % 4] + rng.randf_range(-0.5, 0.5)
		var r: float = rng.randf_range(19.0, 27.0)
		if _in_lane(cos(a) * r, sin(a) * r):
			continue
		var drop: float = rng.randf_range(6.0, 16.0)
		_box_at(st, a, r, CEILING - drop * 0.5, Vector3(0.14, drop, 0.14))
		_box_at(glow, a, r, CEILING - drop - 0.3, Vector3(1.1, 0.4, 1.1))


# ---- bulkheads --------------------------------------------------------------
## A face with no tube behind it is shut, not left as a hole. Four plated
## leaves with a lit frame — a door that was never opened rather than a gap.
func _build_bulkheads() -> void:
	for i in FACES.size():
		var face: Dictionary = FACES[i]
		var dir: Vector3 = face["dir"]
		var holder := Node3D.new()
		holder.visible = false
		add_child(holder)
		_bulkheads[i] = holder

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var glow := SurfaceTool.new()
		glow.begin(Mesh.PRIMITIVE_TRIANGLES)

		if absf(dir.y) > 0.5:
			var y: float = 0.2 if dir.y < 0.0 else CEILING - 0.2
			_ring(st, 0.0, WELL_R, y, 0.5, 0.0, TAU)
			for k in 8:
				var a := TAU * float(k) / 8.0
				_ring(st, WELL_R * 0.3, WELL_R * 0.95, y + 0.35, 0.3, a, a + 0.26)
				_box_at(glow, a, WELL_R * 0.62, y + 0.6, Vector3(0.8, 0.14, 0.8))
		else:
			var basis := Basis.looking_at(-dir, Vector3.UP)
			for side in [-1.0, 1.0]:
				_box(st, basis * Vector3(side * DOOR_W * 0.5, DOOR_H * 0.5, HALF - 1.2),
					Vector3(DOOR_W, DOOR_H, 0.8), basis)
				for k in 5:
					_box(st, basis * Vector3(side * DOOR_W * 0.5,
						2.0 + 3.8 * float(k), HALF - 1.7), Vector3(DOOR_W - 0.6, 0.5, 0.4), basis)
			_box(glow, basis * Vector3(0, 1.2, HALF - 1.8), Vector3(DOOR_W * 1.6, 0.3, 0.3), basis)
			_box(glow, basis * Vector3(0, DOOR_H - 1.2, HALF - 1.8),
				Vector3(DOOR_W * 1.6, 0.3, 0.3), basis)

		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mats["plate"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		glow.generate_normals()
		var gi := MeshInstance3D.new()
		gi.mesh = glow.commit()
		gi.material_override = _glow_mat
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(gi)


func set_sealed(face: int, sealed: bool) -> void:
	_bulkheads[face].visible = sealed
	_sealed[face] = sealed


# ---- state ------------------------------------------------------------------
## Deal destinations for this crossing. The face you arrived through keeps the
## variant you were already in, because it is the same tube.
func roll(entry: int, current_variant: int) -> void:
	entry_face = entry
	locked = -1

	# the chamber wears the palette of the tube you arrived in, so flying in
	# is a continuation rather than an arrival somewhere else
	var here: Dictionary = Tuning.VARIANTS[current_variant]
	# and its surfaces: the chamber's crates are the hall's containers
	for key in ["struct", "walk", "plate", "wall", "crate"]:
		Tuning.apply_tex(_mats[key], here, "container" if key == "crate" else key)
	for key in ["struct", "walk", "plate", "wall", "crate"]:
		# a light hand: tinted too far toward white, the big floor and wall
		# panels wash out and the textures stop reading at all
		# the wall is kept dark on purpose: it is the biggest surface in the
		# room, and if it sits at mid-grey the lamps have nothing to model and
		# the whole chamber reads as a lit shed
		var lift: float = {"struct": 0.18, "walk": 0.05, "plate": 0.12, "wall": -0.2,
			"crate": 0.14}[key]
		# and darker than the tube it joins, so the chamber reads as a space you
		# are inside rather than a lightbox at the end of the hall
		var tint: Color = (here["wall"] as Color).lerp(
			Color.WHITE if lift >= 0.0 else Color.BLACK, absf(lift)) * 0.72
		_mats[key].albedo_color = tint
		_mats[key].emission = tint * 0.6
	_glow_mat.albedo_color = (here["lamp"] as Color).lerp(Color8(255, 176, 86), 0.7)
	var pool := Tuning.roll_exit_variants()
	var n := 0
	for i in FACES.size():
		if i == entry:
			exit_variants[i] = current_variant
		else:
			exit_variants[i] = pool[n % pool.size()]
			n += 1


## Which exit the player is looking at, or -1. The entry is excluded: you
## cannot pick the way you came in.
func aim(look_dir: Vector3) -> int:
	var best := -1
	var best_dot := -1.0
	for i in FACES.size():
		if i == entry_face or _sealed.get(i, false):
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
