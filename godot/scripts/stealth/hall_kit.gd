class_name HallKit
extends RefCounted
## The hall, as a kit: the same architecture the runner crosses — 28 m wall to
## wall, 19 m to the roof trusses, three gallery levels, columns on a 9 m bay,
## pipe runs, glazed ridge and the light falling through it — but built as a
## finite, static piece that can be laid down anywhere and turned to face any
## of the four ways, so a level can be made of several and they can meet.
##
## Geometry is built in the hall's own space (x lateral, -z forward, exactly as
## in corridor.gd) under a node turned onto the hall's heading, so the shell
## shader's metre UVs and every spacing below are the runner's own numbers.
## Each bay is merged down to a few meshes, as in the runner, so the lights in
## reach of any one mesh stay few.
##
## Solid things are NOT this file's business: level.gd registers the boxes
## that collide and occlude, and asks this kit only to draw them.

const HW := 14.0                 ## half-width, wall to wall
const CEIL := 19.0               ## deck to roof
const BAY := 9.0
const DECK_YS := [4.8, 9.4, 14.0]
const DECK_DEPTH := 4.2
const AISLE := 6.0

var _variant_mats := {}          ## variant index -> {key: Material}
var _shell_shader: Shader
var _shaft_shader: Shader


func _init() -> void:
	_shell_shader = load("res://shaders/corridor.gdshader")
	_shaft_shader = load("res://shaders/light_shaft.gdshader")


## The node a hall's geometry hangs under: hall space -> world.
static func frame(h: Dictionary) -> Transform3D:
	var dir: Vector2 = h["dir"]
	var o: Vector2 = h["origin"]
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Vector3(o.x, 0, o.y))


func mats(variant: int) -> Dictionary:
	if _variant_mats.has(variant):
		return _variant_mats[variant]
	var v: Dictionary = Tuning.VARIANTS[variant]
	var wall: Color = v["wall"]
	var m := {}
	m["struct"] = _textured("rusty_metal", 0.45, 0.92, wall * 1.15, true, true)
	m["walk"] = _textured("metal_grate_rusty", 0.6, 0.85, wall * 1.0, true, false)
	m["container"] = _textured("container_side", 0.4, 1.0, Color8(190, 200, 190), true, false)
	m["crate"] = _textured("rusty_metal", 0.8, 0.9, Color8(255, 225, 175), true, false)
	m["machine"] = _textured("metal_plate", 0.4, 0.6, wall.lightened(0.55), true, false)
	m["drum"] = _textured("blue_metal_plate", 0.9, 0.7, Color8(200, 215, 235), true, false)
	m["wagon"] = _textured("rusty_metal", 0.5, 0.9, Color8(150, 120, 100), true, true)
	m["plain"] = _textured("corrugated_iron_02", 0.35, 0.9, Color8(220, 220, 225), false, false)
	m["planter"] = _textured("corrugated_iron_02", 0.6, 0.9, Color8(150, 175, 130), false, false)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color8(70, 150, 70)
	leaf.roughness = 1.0
	m["leaf"] = leaf
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = v["lamp"]
	m["glow"] = glow
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color8(255, 140, 60)
	m["hot"] = hot
	var signal_red := StandardMaterial3D.new()
	signal_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	signal_red.albedo_color = Color8(255, 70, 50)
	m["signal"] = signal_red
	var panel := StandardMaterial3D.new()
	panel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	panel.albedo_color = Color8(90, 255, 170)
	m["panel"] = panel
	var shaft := ShaderMaterial.new()
	shaft.shader = _shaft_shader
	shaft.set_shader_parameter("tint", v["strip"])
	shaft.set_shader_parameter("strength", 0.4)
	m["beam"] = shaft
	_variant_mats[variant] = m
	return m


func _textured(asset: String, scale: float, rough: float, tint: Color, normal: bool,
		rough_map: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
	if normal and ResourceLoader.exists("res://assets/textures/%s_nor.png" % asset):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/%s_nor.png" % asset)
	if rough_map:
		mat.roughness_texture = load("res://assets/textures/%s_rough.png" % asset)
	mat.roughness = rough
	mat.metallic = 0.1
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	return mat


# ---- the shell ------------------------------------------------------------------
## Deck, roof, both side walls and both end walls, in the runner's own shader.
## `h.gaps` cuts doorways: {side: "left"/"right" (a, b in depth) or
## "start"/"end" (a, b across), h: opening height}; the wall above the opening
## is kept as a lintel.
func build_shell(root: Node3D, h: Dictionary) -> void:
	var length: float = h["length"]
	var v: Dictionary = Tuning.VARIANTS[h["variant"]]
	var deck := _shell_mat(0, v)
	var wall := _shell_mat(1, v)
	var roof := _shell_mat(2, v)
	_quad(root, deck, [Vector3(-HW, 0, 0), Vector3(HW, 0, 0), Vector3(HW, 0, -length),
		Vector3(-HW, 0, -length)], [Vector2(-HW, 0), Vector2(HW, 0), Vector2(HW, length),
		Vector2(-HW, length)])
	_quad(root, roof, [Vector3(-HW, CEIL, 0), Vector3(HW, CEIL, 0), Vector3(HW, CEIL, -length),
		Vector3(-HW, CEIL, -length)], [Vector2(-HW, 0), Vector2(HW, 0), Vector2(HW, length),
		Vector2(-HW, length)])
	for side in ["left", "right"]:
		var x := -HW if side == "left" else HW
		for piece in wall_pieces(h, side):
			var a: float = piece[0]
			var b: float = piece[1]
			_quad(root, wall, [Vector3(x, piece[2], -a), Vector3(x, piece[3], -a),
				Vector3(x, piece[3], -b), Vector3(x, piece[2], -b)],
				[Vector2(piece[2], a), Vector2(piece[3], a), Vector2(piece[3], b), Vector2(piece[2], b)])
	for end in ["start", "end"]:
		var z := 0.0 if end == "start" else -length
		for piece in wall_pieces(h, end):
			var a: float = piece[0]
			var b: float = piece[1]
			_quad(root, wall, [Vector3(a, piece[2], z), Vector3(a, piece[3], z),
				Vector3(b, piece[3], z), Vector3(b, piece[2], z)],
				[Vector2(piece[2], a), Vector2(piece[3], a), Vector2(piece[3], b), Vector2(piece[2], b)])


## A wall as [a, b, y0, y1] pieces once its doorways are cut: full-height runs
## between the openings, lintels over them. Side walls run in depth, end walls
## across. level.gd builds the walls' collision from the same pieces.
static func wall_pieces(h: Dictionary, side: String) -> Array:
	var extent: Vector2
	if side in ["left", "right"]:
		extent = Vector2(0.0, h["length"])
	else:
		extent = Vector2(-HW, HW)
	var gaps: Array = []
	for g in h.get("gaps", []):
		if g["side"] == side:
			gaps.append(g)
	var out: Array = []
	for span in _solid_spans(extent.x, extent.y, gaps):
		out.append([span.x, span.y, 0.0, CEIL])
	for g in gaps:
		out.append([g["a"], g["b"], g["h"], CEIL])
	return out


static func _solid_spans(a: float, b: float, open: Array) -> Array:
	var spans := [Vector2(a, b)]
	for o in open:
		var out := []
		for s in spans:
			if o["b"] <= s.x or o["a"] >= s.y:
				out.append(s)
				continue
			if o["a"] > s.x:
				out.append(Vector2(s.x, o["a"]))
			if o["b"] < s.y:
				out.append(Vector2(o["b"], s.y))
		spans = out
	return spans


func _shell_mat(kind: int, v: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shell_shader
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("deck_tex", load("res://assets/textures/concrete_floor_painted_diff.png"))
	mat.set_shader_parameter("wall_tex", load("res://assets/textures/factory_wall_diff.png"))
	mat.set_shader_parameter("tun_hw", HW)
	mat.set_shader_parameter("aisle", AISLE)
	mat.set_shader_parameter("rung_gap", Tuning.RUNG_GAP)
	mat.set_shader_parameter("bay_len", BAY)
	mat.set_shader_parameter("base_color", v["wall"])
	mat.set_shader_parameter("grid_color", v["grid"])
	mat.set_shader_parameter("strip_color", v["strip"])
	mat.set_shader_parameter("lamp_color", v["lamp"])
	var b: Vector3 = v["bright"]
	# a touch brighter than the runner: here the deck is where the threats are
	mat.set_shader_parameter("bright", [b.x * 1.25, b.y, b.z][kind])
	return mat


func _quad(root: Node3D, mat: Material, verts: Array, uvs: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


# ---- the bays -------------------------------------------------------------------
## Columns, three gallery decks with railings, pipe runs, strip lights, a stair
## flight every third bay, roof trusses, the glazed ridge and the light through
## it — one bay every 9 m, as in the runner. Where a doorway is cut in a side
## wall, whatever would stand in it (the column, the low gallery, the bottom
## pipe run) is left out of that bay; `h.skip` drops a gallery level over a
## stretch, for a ramp to climb through.
func build_bays(root: Node3D, h: Dictionary) -> void:
	var length: float = h["length"]
	var m := mats(h["variant"])
	var count := int(floor(length / BAY))
	for i in count:
		var vc := BAY * 0.5 + i * BAY
		var bay := Node3D.new()
		bay.position = Vector3(0, 0, -vc)
		root.add_child(bay)
		var parts := {}
		for key in ["struct", "walk", "glow", "beam"]:
			parts[key] = SurfaceTool.new()
			parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			var name := "left" if side < 0 else "right"
			var cut := 0.0
			var column := true
			for g in h.get("gaps", []):
				if g["side"] != name:
					continue
				if g["b"] > vc - BAY * 0.5 and g["a"] < vc + BAY * 0.5:
					cut = maxf(cut, g["h"])
				if g["b"] > vc - 1.2 and g["a"] < vc + 1.2:
					column = false
			var levels := []
			for level in DECK_YS.size():
				var skip := float(DECK_YS[level]) - 0.4 < cut
				for k in h.get("skip", []):
					if k["side"] == side and k["level"] == level and vc > k["v0"] and vc < k["v1"]:
						skip = true
				levels.append(not skip)
			_bay_side(parts, side, i, column, levels, cut)
		_bay_roof(parts, i)
		for key in parts:
			commit(bay, parts[key], m[key])


func _bay_side(parts: Dictionary, s: float, index: int, column: bool, levels: Array,
		cut: float) -> void:
	var st: SurfaceTool = parts["struct"]
	var walk: SurfaceTool = parts["walk"]
	var glow: SurfaceTool = parts["glow"]
	var run := BAY - 0.6
	# the structural column, floor to roof
	if column:
		box(st, Vector3(s * (HW - 0.6), CEIL * 0.5, 0), Vector3(1.2, CEIL, 1.2))
	# pipe runs hugging the wall behind the galleries
	for p in [Vector3(0.38, 2.4, 0), Vector3(0.26, 7.1, 0), Vector3(0.32, 11.8, 0)]:
		if p.y > cut:
			box(st, Vector3(s * (HW - 0.45), p.y, 0), Vector3(p.x, p.x, BAY))
	for level in DECK_YS.size():
		if not levels[level]:
			continue
		var y: float = DECK_YS[level]
		var inner := s * (HW - DECK_DEPTH)
		box(walk, Vector3(s * (HW - DECK_DEPTH * 0.5), y - 0.17, 0), Vector3(DECK_DEPTH, 0.35, run))
		for rail_y in [y + 0.65, y + 1.2]:
			box(st, Vector3(inner, rail_y, 0), Vector3(0.1, 0.1, run))
		for k in 5:
			var pz := -run * 0.5 + run * (float(k) / 4.0)
			box(st, Vector3(inner, y + 0.6, pz), Vector3(0.12, 1.2, 0.12))
		if level < 2 and (index + level) % 2 == 0:
			box(glow, Vector3(s * (HW - DECK_DEPTH + 0.7), y - 0.38, 0), Vector3(0.5, 0.12, run * 0.4))
	# a stair flight between the first two decks, every third bay
	if index % 3 == 1 and levels[0] and levels[1]:
		var rise: float = DECK_YS[1] - DECK_YS[0]
		var mid := (DECK_YS[0] + DECK_YS[1]) * 0.5
		box(walk, Vector3(s * (HW - DECK_DEPTH - 0.9), mid, 0.5),
			Vector3(1.7, 0.3, sqrt(rise * rise + 36.0)), Basis(Vector3.RIGHT, atan2(rise, 6.0)))


func _bay_roof(parts: Dictionary, index: int) -> void:
	var st: SurfaceTool = parts["struct"]
	var glow: SurfaceTool = parts["glow"]
	var shafts: SurfaceTool = parts["beam"]
	var tie := CEIL - 3.4
	box(st, Vector3(0, tie, 0), Vector3(HW * 2.0, 0.45, 0.5))
	for s in [-1.0, 1.0]:
		var rise := CEIL - tie
		box(st, Vector3(s * HW * 0.5, (tie + CEIL) * 0.5, 0),
			Vector3(sqrt(HW * HW + rise * rise), 0.4, 0.4), Basis(Vector3.FORWARD, s * atan2(rise, HW)))
	for k in 7:
		var x := lerpf(-HW * 0.82, HW * 0.82, float(k) / 6.0)
		var top := lerpf(CEIL, tie, absf(x) / HW)
		box(st, Vector3(x, (tie + top) * 0.5, 0), Vector3(0.22, top - tie, 0.22))
	box(glow, Vector3(0, CEIL - 0.25, 0), Vector3(5.0, 0.2, BAY * 0.92))
	if index % 2 == 0:
		box(glow, Vector3(0, tie - 0.5, 0), Vector3(0.9, 0.3, 0.9))
	for s in [-1.0, 1.0]:
		_light_shaft(shafts, s * 2.0, s * 7.5, 0.0, CEIL - 0.4)


func _light_shaft(st: SurfaceTool, top_x: float, bottom_x: float, z: float, top_y: float) -> void:
	var w := 2.6
	var verts := [
		Vector3(top_x - w, top_y, z - w), Vector3(top_x + w, top_y, z + w),
		Vector3(bottom_x + w * 2.2, 0.0, z + w * 2.2), Vector3(bottom_x - w * 2.2, 0.0, z - w * 2.2),
	]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])


# ---- primitives ---------------------------------------------------------------
static func box(st: SurfaceTool, centre: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var c := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z),
		Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	for face in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = c[face[i]]
			st.set_uv(Vector2(p.x + p.z, p.y))
			st.add_vertex(centre + basis * p)


## An upright cylinder (n-sided prism) — tanks, drums, the column's collars.
static func prism(st: SurfaceTool, centre: Vector3, radius: float, height: float, n: int = 10) -> void:
	var y0 := centre.y - height * 0.5
	var y1 := centre.y + height * 0.5
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * radius, 0, sin(a0) * radius) + Vector3(centre.x, 0, centre.z)
		var p1 := Vector3(cos(a1) * radius, 0, sin(a1) * radius) + Vector3(centre.x, 0, centre.z)
		for v in [Vector3(p0.x, y0, p0.z), Vector3(p1.x, y0, p1.z), Vector3(p1.x, y1, p1.z),
				Vector3(p0.x, y0, p0.z), Vector3(p1.x, y1, p1.z), Vector3(p0.x, y1, p0.z)]:
			st.set_uv(Vector2(0, 0))
			st.add_vertex(v)
		for v in [Vector3(centre.x, y1, centre.z), Vector3(p0.x, y1, p0.z), Vector3(p1.x, y1, p1.z)]:
			st.set_uv(Vector2(0, 0))
			st.add_vertex(v)


static func commit(parent: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
