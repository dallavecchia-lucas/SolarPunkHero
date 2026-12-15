extends Node3D
## Dev harness: render every 3D asset in the game to its own picture, for the
## asset catalog. Props are built one at a time by the level's own builders on
## a bare studio floor; the big pieces (halls, the intersection, the well and
## its decks) are shot in place in the real level; the characters, gadgets and
## cones are posed on the studio floor.
##
##   OUT=/some/dir godot --path godot --resolution 640x480 res://tools/asset_catalog.tscn
##
## Writes one PNG per entry plus index.txt (id, then the entry's title).

var OUT := "/tmp/claude-0/catalog"
var cam: Camera3D
var _content: Node3D
var _floor: MeshInstance3D
var _key: DirectionalLight3D
var _env: Environment
var _index := PackedStringArray()


## A level that authors exactly one thing, at the origin, in a frame where
## u runs along +x and v along -z.
class Studio extends Level:
	var make: Callable
	var variant := 0
	var column := false

	func _author() -> void:
		_h = {"name": "STUDIO", "variant": variant, "origin": Vector2.ZERO, "dir": Vector2(0, -1),
			"length": 20.0, "gaps": [], "skip": []}
		make.call(self)

	func _build_column() -> void:
		if column:
			core_pos = Vector3.ZERO
			super._build_column()

	func _build_hubs() -> void:
		pass


func _ready() -> void:
	var o := OS.get_environment("OUT")
	if o != "":
		OUT = o
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color8(14, 17, 22)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color8(150, 165, 190)
	_env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_key = DirectionalLight3D.new()
	_key.rotation_degrees = Vector3(-48, 32, 0)
	_key.light_energy = 1.3
	_key.light_color = Color8(255, 244, 228)
	_key.shadow_enabled = true
	add_child(_key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.45
	fill.light_color = Color8(170, 200, 255)
	add_child(fill)
	_floor = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	_floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://assets/textures/concrete_floor_painted_diff.png")
	fm.albedo_color = Color8(120, 124, 132)
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3(0.25, 0.25, 0.25)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_floor.material_override = fm
	add_child(_floor)
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.near = 0.05
	cam.far = 600.0
	add_child(cam)

	var only := OS.get_environment("ONLY")
	for shot in _props():
		if only == "" or only in shot["id"]:
			await _studio_shot(shot)
	for shot in _characters():
		if only == "" or only in shot["id"]:
			await _character_shot(shot)
	if only == "" or only.begins_with("place") or only.begins_with("well") or only.begins_with("hall") \
			or only.begins_with("hub") or only.begins_with("cone"):
		await _in_place(only)
	if only == "" or only.begins_with("run"):
		await _runner_mode(only)
	var f := FileAccess.open(OUT + "/index.txt", FileAccess.WRITE)
	f.store_string("\n".join(_index))
	f.close()
	get_tree().quit()


# ---- the studio props ----------------------------------------------------------
func _props() -> Array:
	return [
		{"id": "crate", "make": func(s: Level) -> void:
			s._crate(-0.9, 0.0)
			s._crate(0.9, 0.3)},
		{"id": "stack", "make": func(s: Level) -> void: s._stack(0.0, 0.0)},
		{"id": "container", "make": func(s: Level) -> void: s._container(-1.22, 1.22, -3.0, 3.0, 1)},
		{"id": "container2", "make": func(s: Level) -> void:
			s._container(-1.22, 1.22, -3.0, 3.0, 2)
			s._container(1.5, 3.94, -3.0, 3.0, 1)},
		{"id": "wagon", "make": func(s: Level) -> void: s._wagon(-1.4, 1.4, -4.0, 4.0)},
		{"id": "wagon_hot", "make": func(s: Level) -> void: s._wagon(-1.4, 1.4, -4.0, 4.0, true),
			"pitch": 38.0},
		{"id": "drum", "make": func(s: Level) -> void:
			s._drum(-0.5, 0.0)
			s._drum(0.5, 0.35)
			s._drum(0.1, -0.6)},
		{"id": "pipe", "make": func(s: Level) -> void: s._pipe(-3.0, 3.0, -0.5, 0.5)},
		{"id": "vent", "make": func(s: Level) -> void: s._vent(0.0, 0.0, false), "pitch": 12.0},
		{"id": "vent_hot", "make": func(s: Level) -> void: s._vent(0.0, 0.0, true), "pitch": 12.0},
		{"id": "press", "make": func(s: Level) -> void: s._press(-1.6, 1.6, -1.2, 1.2)},
		{"id": "conveyor", "make": func(s: Level) -> void: s._conveyor(-0.7, 0.7, -5.0, 5.0)},
		{"id": "planter", "make": func(s: Level) -> void: s._planter(0.0, 0.0, 3.0, 1.4)},
		{"id": "tree", "make": func(s: Level) -> void: s._tree(0.0, 0.0), "pitch": 10.0},
		{"id": "vines", "variant": 2, "make": func(s: Level) -> void:
			s._vb(s._struct(), 0.0, 1.2, -0.6, 0.6, 0.0, 14.0)
			s._vines(2.1, 0.0), "pitch": 8.0, "yaw": 60.0},
		{"id": "furnace", "make": func(s: Level) -> void: s._furnace(-2.0, 2.0, -3.0, 3.0), "yaw": -55.0,
			"cut": 7.0},
		{"id": "crane_container", "make": func(s: Level) -> void: s._crane(0.0, 0.0, "container"),
			"pitch": 14.0, "cut": 14.5},
		{"id": "crane_crucible", "make": func(s: Level) -> void: s._crane(0.0, 0.0, "crucible"),
			"pitch": 14.0, "cut": 14.5},
		{"id": "ramp", "make": func(s: Level) -> void:
			s._ramp(-1.2, 1.2, -6.0, 6.0, 0.0, Level.GAL_Y, 1.1)
			s._walkway(-1.2, 1.2, 6.0, 9.0, Level.GAL_Y, 1.1)
			s._vb("walk0", -1.2, 1.2, 6.0, 9.0, Level.GAL_Y - 0.3, Level.GAL_Y)
			s._vb("struct0", 1.02, 1.18, 6.0, 9.0, Level.GAL_Y + 1.0, Level.GAL_Y + 1.1),
			"yaw": 60.0},
		{"id": "machine", "make": func(s: Level) -> void: s._machine_island(-2.5, 2.5, -9.0, 9.0),
			"yaw": 50.0, "cut": 13.0},
		{"id": "laser_ankle", "make": func(s: Level) -> void:
			s._laser(Vector2(-3, 0), Vector2(3, 0), 0.0, 0.25, 0.4, "ankle")},
		{"id": "laser_waist", "make": func(s: Level) -> void:
			s._laser(Vector2(-3, 0), Vector2(3, 0), 0.0, 1.05, 1.2, "waist")},
		{"id": "door", "make": func(s: Level) -> void:
			s._vb("struct0", -7.0, -3.0, -0.5, 0.5, 0.0, 8.0)
			s._vb("struct0", 3.0, 7.0, -0.5, 0.5, 0.0, 8.0)
			s._door(Rect2(-3.0, -0.5, 6.0, 1.0), 0), "close": true, "yaw": 25.0},
		{"id": "door_open", "make": func(s: Level) -> void:
			s._vb("struct0", -7.0, -3.0, -0.5, 0.5, 0.0, 8.0)
			s._vb("struct0", 3.0, 7.0, -0.5, 0.5, 0.0, 8.0)
			s._door(Rect2(-3.0, -0.5, 6.0, 1.0), 0), "yaw": 25.0},
		{"id": "floors", "make": func(s: Level) -> void:
			var k := 0
			for kind in ["concrete", "rubber", "grate", "gravel", "water"]:
				if kind != "concrete":
					s._surface(Rect2(-7.5 + k * 3.0, -2.0, 2.8, 4.0), kind)
				k += 1
			s._sign("CONCRETE", -6.1, 0.3, -2.4, Vector2(0, 1), Color8(230, 230, 230), 56)
			s._sign("RUBBER", -3.1, 0.3, -2.4, Vector2(0, 1), Color8(230, 230, 230), 56)
			s._sign("GRATE", -0.1, 0.3, -2.4, Vector2(0, 1), Color8(230, 230, 230), 56)
			s._sign("GRAVEL", 2.9, 0.3, -2.4, Vector2(0, 1), Color8(230, 230, 230), 56)
			s._sign("WATER", 5.9, 0.3, -2.4, Vector2(0, 1), Color8(230, 230, 230), 56),
			"pitch": 55.0, "yaw": 0.0, "box": AABB(Vector3(-7.6, 0, -2.0), Vector3(15.2, 0.1, 5.0))},
		{"id": "sign", "make": func(s: Level) -> void:
			s._vb("struct0", -5.0, 5.0, 0.0, 0.4, 0.0, 4.0)
			s._sign("FOUNDRY", 0.0, 2.6, -0.03, Vector2(0, 1), Color8(255, 170, 90), 96)
			s._sign(">>", 0.0, 1.3, -0.03, Vector2(0, 1), Color8(255, 170, 90), 96), "yaw": 15.0, "pitch": 6.0},
		{"id": "lamp", "make": func(s: Level) -> void:
			s._vb("struct0", -0.6, 0.6, -0.6, 0.6, 0.0, 6.0)
			s._vb("glow0", 0.6, 0.72, -0.3, 0.3, 3.65, 3.95)
			s.lights.append({"pos": Vector3(1.4, 3.8, 0.0), "color": Color8(170, 220, 255),
				"range": 15.0, "energy": 1.7}), "yaw": 70.0},
		{"id": "column", "column": true, "make": func(_s: Level) -> void: pass, "pitch": 10.0, "cut": 13.0},
	]


func _clear() -> void:
	if _content != null:
		_content.free()
	_content = Node3D.new()
	add_child(_content)


func _studio_shot(shot: Dictionary) -> void:
	_clear()
	_floor.visible = true
	var s := Studio.new()
	s.make = shot["make"]
	s.variant = int(shot.get("variant", 0))
	s.column = bool(shot.get("column", false))
	_content.add_child(s)
	if shot.get("close", false):
		for d in s.doors:
			s._set_door_y(d, 0.0)
	await _settle(2)
	var box: AABB = shot["box"] if shot.has("box") else _bounds(s, s._mats.get("steam"), float(shot.get("cut", INF)))
	await _frame_and_save(shot["id"], box, float(shot.get("yaw", 35.0)), float(shot.get("pitch", 24.0)))


# ---- characters, gadgets, cones -------------------------------------------------
func _characters() -> Array:
	return [
		{"id": "char_runner"}, {"id": "char_runner_crouch"}, {"id": "char_runner_wings"},
		{"id": "char_guard"}, {"id": "char_guard_suspect"}, {"id": "char_guard_alert"},
		{"id": "char_guard_close"}, {"id": "char_camera"}, {"id": "char_camera_close"}, {"id": "char_lure"}, {"id": "char_gun"}, {"id": "char_ring"},
		{"id": "char_hookline"},
	]


func _character_shot(shot: Dictionary) -> void:
	_clear()
	_floor.visible = true
	var s := Studio.new()
	var id: String = shot["id"]
	s.make = func(_s: Level) -> void: pass
	if id.begins_with("char_camera"):
		s.make = func(t: Level) -> void: t._vb("struct0", -0.6, 0.6, -0.1, 0.4, 0.0, 6.0)
	elif id == "char_hookline":
		s.make = func(t: Level) -> void:
			t._vb("walk0", -2.0, 2.0, -9.0, -6.0, 5.7, 6.0)
			t._vb("struct0", -2.0, 2.0, -6.1, -5.95, 6.0, 7.1)
			for k in 4:
				t._vb("struct0", -1.95 + k * 1.3, -1.85 + k * 1.3, -6.1, -5.95, 6.0, 7.1)
	_content.add_child(s)
	var yaw := 35.0
	var pitch := 14.0
	var box := AABB()
	match id:
		"char_runner", "char_runner_crouch", "char_runner_wings":
			var p := Infiltrator.new()
			p.level = s
			_content.add_child(p)
			p.place(Vector2.ZERO, Vector2(0.6, 1.0))
			if id == "char_runner_crouch":
				p.creep = 1.0
				p.running = true
				p.speed = 1.2
			if id == "char_runner_wings":
				p.mode = Infiltrator.Mode.GLIDE
				p._set_wings(true)
				p.feet_y = 0.6
				p._sync_transform()
				pitch = 30.0
			for i in 12:
				p.animate(1.0 / 30.0, 1.0 / 30.0)
				await get_tree().process_frame
			box = _bounds(p, null, INF)
			yaw = 150.0
		"char_guard", "char_guard_suspect", "char_guard_alert", "char_guard_close":
			var g := Guard.new()
			g.setup(s, {"pos": Vector2.ZERO, "facing": Vector2(0.5, 1.0).normalized(), "kind": "sentry",
				"range": 7.0})
			_content.add_child(g)
			await get_tree().process_frame
			if id == "char_guard_suspect":
				g.state = Guard.State.SUSPICIOUS
			elif id == "char_guard_alert":
				g.state = Guard.State.RADIO
				g.radio_t = 1.0
			for i in 12:
				if id == "char_guard":
					g.think(1.0 / 30.0, Vector2(100, 100))
				else:
					g._aim_cone()
				g.animate(1.0 / 30.0, 1.0 / 30.0)
				await get_tree().process_frame
			box = AABB(Vector3(-3.5, 0, -1.0), Vector3(7.0, 2.0, 9.0))
			yaw = -30.0
			pitch = 38.0
			if id == "char_guard_close":
				g.cone.visible = false
				box = _bounds(g, null, INF)
				yaw = 200.0
				pitch = 12.0
		"char_camera", "char_camera_close":
			var c := SecCamera.new()
			c.setup(s, {"pos": Vector3(0, 4.0, -0.3), "facing": Vector2(0.3, -1.0).normalized(), "range": 10.0, "sweep": 30.0, "floor": 0.0})
			_content.add_child(c)
			for i in 10:
				c.think(1.0 / 30.0)
				await get_tree().process_frame
			box = AABB(Vector3(-4.0, 0, -11.0), Vector3(8.0, 6.0, 11.5))
			yaw = 150.0
			pitch = 32.0
			if id == "char_camera_close":
				c.cone.visible = false
				box = AABB(Vector3(-0.6, 3.6, -0.9), Vector3(1.2, 1.3, 1.3))
				yaw = 210.0
				pitch = 10.0
		"char_lure":
			var l := Lure.new()
			_content.add_child(l)
			l.position = Vector3(0, 0.6, 0)
			box = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 0.9, 0.8))
		"char_gun":
			var gun: Node3D = (load("res://assets/gun.glb") as PackedScene).instantiate()
			_content.add_child(gun)
			gun.position = Vector3(0, 1.0, 0)
			await get_tree().process_frame
			box = _bounds(gun, null, INF)
			yaw = 80.0
		"char_ring":
			var p := Infiltrator.new()
			p.level = s
			_content.add_child(p)
			p.place(Vector2.ZERO, Vector2(0.6, 1.0))
			p.running = true
			p.speed = 4.0
			for i in 8:
				p.animate(1.0 / 30.0, 1.0 / 30.0)
				await get_tree().process_frame
			var ring := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(26, 26)
			ring.mesh = plane
			var rm := ShaderMaterial.new()
			rm.shader = load("res://shaders/noise_ring.gdshader")
			rm.set_shader_parameter("half_size", 13.0)
			rm.set_shader_parameter("radius", 3.9)
			rm.set_shader_parameter("pulse", 0.4)
			ring.material_override = rm
			ring.position = Vector3(0, 0.05, 0)
			_content.add_child(ring)
			box = AABB(Vector3(-4.2, 0, -4.2), Vector3(8.4, 1.8, 8.4))
			pitch = 50.0
		"char_hookline":
			var p := Infiltrator.new()
			p.level = s
			_content.add_child(p)
			p.place(Vector2.ZERO, Vector2(0.0, 1.0))
			p.mode = Infiltrator.Mode.ZIP
			p._set_wings(true)
			p.feet_y = 2.4
			p._sync_transform()
			for i in 6:
				p.animate(1.0 / 30.0, 1.0 / 30.0)
				await get_tree().process_frame
			var line := MeshInstance3D.new()
			var im := ImmediateMesh.new()
			var lm := StandardMaterial3D.new()
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.albedo_color = Color8(140, 235, 255)
			im.surface_begin(Mesh.PRIMITIVE_LINES, lm)
			var hand := p.hand_point()
			for k in 3:
				var o := Vector3(0.012 * (k - 1), 0, 0)
				im.surface_add_vertex(hand + o)
				im.surface_add_vertex(Vector3(0, 7.05, 6.0) + o)
			im.surface_end()
			line.mesh = im
			_content.add_child(line)
			box = AABB(Vector3(-2.0, 1.5, -1.0), Vector3(4.0, 6.0, 10.0))
			yaw = 100.0
			pitch = 10.0
	await _settle(2)
	await _frame_and_save(id, box, yaw, pitch)


# ---- in place: the halls, the intersection, the well ---------------------------
func _in_place(only: String) -> void:
	_clear()
	_floor.visible = false
	_key.shadow_enabled = false
	var lvl := Level.new()
	_content.add_child(lvl)
	# the well's guards, for their pitched cones
	var guards := []
	for spec in lvl.guards:
		if spec.has("pitch") and float(spec["pitch"]) != 0.0:
			var g := Guard.new()
			g.setup(lvl, spec)
			_content.add_child(g)
			guards.append(g)
	await _settle(2)
	for i in 6:
		for g in guards:
			g.think(1.0 / 30.0, Vector2(9999, 9999))
			g.animate(1.0 / 30.0, 1.0 / 30.0)
		await get_tree().process_frame
	cam.fov = 60.0
	var sh: WellShaft = lvl.shaft
	var C := WellShaft.CENTRE
	var at := func(a: float, y: float, b: float) -> Vector3: return Vector3(C.x + a, y, C.y + b)
	var shots := []
	# every hall, from high on its first gallery looking down its length
	for h in lvl.halls:
		var o: Vector2 = h["origin"]
		var d: Vector2 = h["dir"]
		var side := Vector2(-d.y, d.x)
		var len: float = h["length"]
		var eye2 := o + d * 3.0 + side * (HallKit.HW - 6.5)
		var to2 := o + d * minf(len * 0.55, 40.0) - side * 2.0
		shots.append({"id": "hall_" + String(h["name"]).to_lower().replace(" ", "_"),
			"eye": Vector3(eye2.x, 7.0, eye2.y), "to": Vector3(to2.x, 1.0, to2.y)})
	shots.append_array([
		{"id": "hub_hover", "eye": at.call(0, Hub.HOVER_Y, 0), "to": at.call(0, Hub.HOVER_Y - 6.0, -30), "fov": 80.0},
		{"id": "hub_floor", "eye": at.call(-22, 4.0, 24), "to": at.call(8, 6.0, -10), "fov": 75.0},
		{"id": "well_down", "eye": at.call(0, -1.0, 0), "to": at.call(0.5, -40.0, 3.0), "fov": 80.0},
		{"id": "well_up", "eye": at.call(0, Hub.CEILING + 2.0, 0), "to": at.call(0.5, 90.0, 3.0), "fov": 80.0},
		{"id": "well_sw1", "eye": at.call(9, -12.0, -6), "to": at.call(-1, -18.5, -21.0)},
		{"id": "well_c1", "eye": at.call(10, -7.0, -12), "to": at.call(0, -11.0, -23.5)},
		{"id": "well_grid", "eye": at.call(14, -21.0, 14), "to": at.call(0, -26.0, 0)},
		{"id": "well_b3", "eye": at.call(-6, -27.0, 16), "to": at.call(6, -34.0, 0)},
		{"id": "well_breaker", "eye": at.call(15.0, -31.5, 7.0), "to": at.call(23.0, -33.8, 3.0)},
		{"id": "well_fan", "eye": at.call(10, -34.0, 12), "to": at.call(0, -42.0, 0)},
		{"id": "well_thermal", "eye": at.call(4, -10.0, 4), "to": at.call(22, -20.0, -8.5)},
		{"id": "well_storage", "eye": at.call(-8, -7.0, 2), "to": at.call(-22, -12.0, -1)},
		{"id": "well_lurecrate", "eye": at.call(-2.5, -19.8, 18.0), "to": at.call(0, -22.0, 23.5)},
		{"id": "well_w1", "eye": at.call(-4, 57.0, 14), "to": at.call(-20, 52.0, 6)},
		{"id": "well_n2", "eye": at.call(-6, 57.0, 6), "to": at.call(-20, 62.0, -6)},
		{"id": "well_k2", "eye": at.call(-14, 76.0, 14), "to": at.call(4, 69.0, 0)},
		{"id": "well_console", "eye": at.call(14.0, 72.5, 2.0), "to": at.call(23.0, 70.2, -4.0)},
		{"id": "well_pad", "eye": at.call(-17.0, 55.0, 9.0), "to": at.call(-22.3, 52.0, 4.7)},
		{"id": "well_lip", "eye": at.call(-12.0, 59.0, -2.0), "to": at.call(-17.5, 61.6, -6.0)},
	])
	for shot in shots:
		if only != "" and not (only in shot["id"]) and only != "place":
			continue
		cam.fov = float(shot.get("fov", 60.0))
		cam.look_at_from_position(shot["eye"], shot["to"], Vector3.UP)
		await _settle(3)
		await _save(shot["id"])
	cam.fov = 38.0
	_key.shadow_enabled = true


# ---- the runner's own pieces ---------------------------------------------------
func _runner_mode(only: String) -> void:
	_floor.visible = false
	if only == "" or "corridor" in only or only == "run":
		_clear()
		var c := Corridor.new()
		_content.add_child(c)
		await _settle(2)
		c.track(-20.0, 0.0)
		cam.fov = 60.0
		cam.look_at_from_position(Vector3(5.0, 2.4, -14.0), Vector3(-2.0, 4.0, -60.0), Vector3.UP)
		await _settle(3)
		await _save("run_corridor")
	if only == "" or "shaft" in only or only == "run":
		_clear()
		var s := Shaft.new()
		_content.add_child(s)
		await _settle(3)
		cam.fov = 70.0
		cam.look_at_from_position(Vector3(0, 0, 0), Vector3(0.3, -30.0, 1.0), Vector3.UP)
		await _settle(3)
		await _save("run_shaft")
	cam.fov = 38.0


# ---- framing ------------------------------------------------------------------
func _bounds(root: Node, skip_mat: Variant, cut: float) -> AABB:
	var box := AABB()
	var first := true
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		if skip_mat != null and gi.material_override == skip_mat:
			continue
		if gi is Label3D:
			continue
		var b := gi.global_transform * gi.get_aabb()
		if b.end.y > cut:
			b.size.y = maxf(cut - b.position.y, 0.01)
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


func _frame_and_save(id: String, box: AABB, yaw_deg: float, pitch_deg: float) -> void:
	var centre := box.get_center()
	var yaw := deg_to_rad(yaw_deg)
	var pitch := deg_to_rad(pitch_deg)
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var dist := box.size.length() * 0.5 / tan(deg_to_rad(cam.fov * 0.5))
	var vp := get_viewport().get_visible_rect().size
	for it in 6:
		cam.look_at_from_position(centre + dir * dist, centre, Vector3.UP)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for k in 8:
			var p := cam.unproject_position(box.get_endpoint(k))
			lo = lo.min(p)
			hi = hi.max(p)
		# re-centre on the projected box, then fit it to 84% of the frame
		var mid := (lo + hi) * 0.5
		var off := (mid - vp * 0.5) / vp.y * 2.0 * tan(deg_to_rad(cam.fov * 0.5)) * dist
		var right := cam.global_transform.basis.x
		var up := cam.global_transform.basis.y
		centre += right * off.x - up * off.y
		var fill := maxf((hi.x - lo.x) / vp.x, (hi.y - lo.y) / vp.y)
		dist *= lerpf(1.0, fill / 0.84, 0.8)
	cam.look_at_from_position(centre + dir * dist, centre, Vector3.UP)
	await _settle(3)
	await _save(id)


func _settle(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, id])
	_index.append(id)
	print("shot ", id)
