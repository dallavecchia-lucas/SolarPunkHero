class_name Level
extends Node3D
## Phase 1: Infiltration to Factory Core. The facility, as data and geometry.
##
## Everything solid is an axis-aligned box with a bottom and a top — walls,
## crates, pillars, machinery, vents, doors. That one shape answers all four
## questions the game asks of the world, with the same numbers each time:
##
##   collision   a circle pushed out of every box that stands at its height
##   sight       a 2.5D segment test: does the eye-to-head line pass through
##               a box's footprint below its top? This is exactly the test the
##               cone shader runs per pixel, so the cone on the floor IS the
##               detection volume — no invisible hitbox
##   cover       tall boxes cut a wedge out of a cone; waist-high ones only
##               hide you while you creep, because a crouched head is below
##               the line the guard's eye draws over them
##   vaulting    a low box ahead is something a release can clear
##
## Forward is not a track. FLOW zones give the heading the run wants at any
## point — a fixed direction down a corridor, or a point to make for round a
## corner or at a fork — and the runner turns onto it at a limited rate, so a
## corner taken at a jog swings wide and a fork is chosen by where you are
## standing when it opens.
##
## Forward is -Z, as everywhere else in the project.

const WALL_H := 4.5

## Solid boxes: {min: Vector2(x, z), max: Vector2, y0, y1, kind, vault}
var boxes: Array = []
var doors: Array = []           ## {box, node, section, closed, t}
var lasers: Array = []          ## {a, b, floor, y0, y1, node, kind}
var heights: Array = []         ## {rect, y0, y1, axis_from, axis_to}
var surfaces: Array = []        ## {rect, kind}
var flow: Array = []            ## {rect, type, ...}
var peeks: Array = []           ## {rect, point}
var routes: Array = []          ## Array of PackedVector2Array
var route_len: Array = []       ## cumulative lengths per route
var sections: Array = []
var guards: Array = []          ## spawn specs
var cameras: Array = []
var lights: Array = []
var goal := Rect2()
var core_pos := Vector3.ZERO

var _mats := {}


func _ready() -> void:
	_author()
	_build()


# ---- authoring --------------------------------------------------------------
static func _r(x0: float, x1: float, z0: float, z1: float) -> Rect2:
	return Rect2(minf(x0, x1), minf(z0, z1), absf(x1 - x0), absf(z1 - z0))


func _box(x0: float, x1: float, z0: float, z1: float, h: float, kind: String,
		y0: float = 0.0) -> Dictionary:
	var b := {
		"min": Vector2(minf(x0, x1), minf(z0, z1)),
		"max": Vector2(maxf(x0, x1), maxf(z0, z1)),
		"y0": y0, "y1": y0 + h, "kind": kind,
		"vault": h <= StealthTuning.VAULT_MAX_H and kind in ["crate", "pipe"],
		"open": false,
	}
	boxes.append(b)
	return b


func _crate(x: float, z: float, w: float, d: float, h: float = 1.15) -> void:
	_box(x - w * 0.5, x + w * 0.5, z - d * 0.5, z + d * 0.5, h, "crate")


func _pillar(x: float, z: float, w: float, kind: String = "pillar", h: float = WALL_H) -> void:
	_box(x - w * 0.5, x + w * 0.5, z - w * 0.5, z + w * 0.5, h, kind)


func _wall(x0: float, x1: float, z0: float, z1: float) -> void:
	_box(x0, x1, z0, z1, WALL_H, "wall")


func _surface(rect: Rect2, kind: String) -> void:
	surfaces.append({"rect": rect, "kind": kind})


func _author() -> void:
	# --- shell ---------------------------------------------------------------
	_wall(-4.5, 4.5, 1, 2)              # behind the start line
	_wall(-4.5, -3.5, -56, 2)           # intake, left
	_wall(3.5, 4.5, -48, 2)             # intake, right
	_wall(-4.5, 30, -56, -55)           # cross corridor, far side
	_wall(3.5, 38, -48, -47)            # cross corridor, near side
	_wall(37, 38, -70, -47)             # cross corridor end + link, east
	_wall(29, 30, -69, -55)             # link, west
	_wall(24, 30, -70, -69)             # machine floor, front
	_wall(37, 43, -70, -69)
	_wall(24, 25, -119, -69)            # machine floor, sides
	_wall(42, 43, -119, -69)
	_wall(24, 29, -119, -118)           # machine floor, back
	_wall(38, 43, -119, -118)
	_wall(28, 29, -165, -118)           # grate hall
	_wall(38, 39, -165, -118)
	_wall(23, 29, -165, -164)           # core room
	_wall(38, 45, -165, -164)
	_wall(23, 24, -196, -164)
	_wall(44, 45, -196, -164)
	_wall(23, 45, -196, -195)

	# --- 1. INTAKE: a corridor, a tripwire, one sentry ----------------------
	_surface(_r(-3.5, 3.5, -10, 1), "rubber")
	_laser(Vector2(-3.5, -14), Vector2(3.5, -14), 0.0, 0.1, 0.28, "ankle")
	_crate(-1.9, -21.0, 1.5, 1.2)
	_crate(1.5, -26.0, 1.6, 1.2)
	_pillar(-2.6, -30.5, 0.9)
	_crate(2.7, -40.5, 1.2, 1.4)
	_surface(_r(-3.5, 3.5, -46, -40), "grate")
	guards.append({"pos": Vector2(1.6, -35.0), "facing": Vector2(0, 1), "kind": "sweep",
		"sweep": 32.0, "section": 0})
	# round the blind corner: a pacer walking the cross corridor
	_pillar(13.0, -49.3, 1.3, "vent")
	_surface(_r(10.5, 15.5, -55, -48), "water")
	_crate(18.0, -53.6, 1.4, 1.4)
	_crate(24.5, -49.6, 1.6, 1.2)
	guards.append({"pos": Vector2(7.0, -51.2), "kind": "patrol", "section": 0,
		"route": [Vector2(7.0, -51.2), Vector2(22.0, -52.4)], "wait": 1.4})
	_door(30, 37, -69.4, -68.6, 0)

	# --- 2. MACHINE FLOOR: the fork ----------------------------------------
	# The island: machinery down the middle, too tall to see over.
	_box(31, 36, -112, -76, 5.0, "machine")
	core_pos = Vector3(34, 0, -181)
	# left: the catwalk — up a ramp, along a bare grated deck, down again.
	# No guards, no cover: a waist-high laser at the top of the ramp (creep
	# under it), then a camera looking down the length of the deck. EMP it and
	# dash the 2 s it is blind, or ride its sweep down the right-hand rail.
	heights.append({"rect": _r(25, 31, -84, -76), "y0": 0.0, "y1": 3.0,
		"from": -76.0, "to": -84.0})
	heights.append({"rect": _r(25, 31, -104, -84), "y0": 3.0, "y1": 3.0,
		"from": -84.0, "to": -104.0})
	heights.append({"rect": _r(25, 31, -112, -104), "y0": 3.0, "y1": 0.0,
		"from": -104.0, "to": -112.0})
	_box(25, 31, -104, -84, 3.0, "catwalk")
	_surface(_r(25, 31, -112, -76), "grate")
	_laser(Vector2(25, -86.5), Vector2(31, -86.5), 3.0, 1.02, 1.18, "waist")
	cameras.append({"pos": Vector3(30.55, 6.0, -103.4), "facing": Vector2(0, 1),
		"sweep": 22.0, "floor": 3.0, "section": 1})
	# right: the maintenance bay — two guards, crates, gravel and water
	_crate(37.0, -85.0, 1.2, 1.6)
	_crate(41.0, -90.6, 1.2, 1.4)
	_pillar(37.3, -96.0, 1.0)
	_crate(40.9, -101.0, 1.2, 1.4)
	_box(36.2, 38.4, -80.4, -79.6, 0.55, "pipe")
	_surface(_r(36, 42, -92, -88), "gravel")
	_surface(_r(36, 38.6, -106, -102), "water")
	guards.append({"pos": Vector2(39.2, -81.0), "kind": "patrol", "section": 1,
		"route": [Vector2(39.2, -81.0), Vector2(39.2, -99.5)], "wait": 1.8})
	guards.append({"pos": Vector2(39.6, -108.6), "facing": Vector2(0, 1), "kind": "sweep",
		"sweep": 36.0, "section": 1})
	_door(29, 38, -121.0, -120.2, 1)

	# --- 3. GRATE HALL: loud floor, steam vents, a pacer and a camera --------
	_surface(_r(31, 38, -165, -118), "grate")
	_surface(_r(29, 31, -165, -118), "rubber")
	_pillar(33.0, -128.0, 1.4, "vent")
	_pillar(35.8, -141.0, 1.4, "vent")
	_pillar(31.8, -152.0, 1.4, "vent")
	_laser(Vector2(29, -134), Vector2(38, -134), 0.0, 0.1, 0.28, "ankle")
	_crate(36.6, -156.5, 1.3, 1.3)
	_crate(30.6, -158.5, 1.3, 1.3)
	guards.append({"pos": Vector2(30.6, -147.5), "kind": "patrol", "section": 2,
		"route": [Vector2(30.6, -147.5), Vector2(36.6, -147.5)], "wait": 1.2})
	cameras.append({"pos": Vector3(37.55, 3.4, -161.5), "facing": Vector2(-0.25, 1).normalized(),
		"sweep": 26.0, "floor": 0.0, "section": 2})
	_door(29, 38, -164.6, -163.8, 2)

	# --- 4. FACTORY CORE ------------------------------------------------------
	_box(30.6, 37.4, -184.4, -177.6, 9.0, "core")
	_crate(27.6, -175.5, 1.4, 1.4)
	_crate(40.4, -186.5, 1.4, 1.4)
	_pillar(25.9, -187.0, 1.0)
	_pillar(42.1, -174.0, 1.0)
	_surface(_r(24, 44, -195, -189), "grate")
	guards.append({"pos": Vector2(27.0, -170.5), "kind": "patrol", "section": 3,
		"route": [Vector2(27.0, -170.5), Vector2(27.0, -190.5), Vector2(41.0, -190.5),
			Vector2(41.0, -170.5)], "wait": 0.6, "loop": true})
	guards.append({"pos": Vector2(34.0, -192.4), "facing": Vector2(0, 1), "kind": "sweep",
		"sweep": 50.0, "section": 3})
	goal = _r(31, 37, -195, -193.4)

	# --- flow: the heading the run wants, by where you are --------------------
	_flow_dir(_r(-3.5, 3.5, -48, 2), Vector2(0, -1))
	_flow_to(_r(-3.5, 3.5, -55, -48), Vector2(12, -51.5))
	_flow_dir(_r(3.5, 30, -55, -48), Vector2(1, 0))
	_flow_to(_r(30, 37, -55, -48), Vector2(33.5, -64))
	_flow_dir(_r(30, 37, -70, -55), Vector2(0, -1))
	_flow_fork(_r(25, 42, -76, -70), 33.5, Vector2(28, -84), Vector2(39, -82))
	_flow_dir(_r(25, 31, -112, -76), Vector2(0, -1))
	_flow_dir(_r(36, 42, -112, -76), Vector2(0, -1))
	_flow_to(_r(25, 42, -119, -112), Vector2(33.5, -126))
	_flow_dir(_r(29, 38, -165, -119), Vector2(0, -1))
	_flow_fork(_r(24, 44, -177.6, -165), 34.0, Vector2(27.3, -181), Vector2(40.7, -181))
	_flow_dir(_r(24, 30.6, -184.4, -177.6), Vector2(0, -1))
	_flow_dir(_r(37.4, 44, -184.4, -177.6), Vector2(0, -1))
	_flow_to(_r(24, 44, -195, -184.4), Vector2(34, -195))

	# blind corners: creeping up to one swings the camera round it
	peeks.append({"rect": _r(-3.5, 3.5, -50, -36), "point": Vector2(11, -51.5)})
	peeks.append({"rect": _r(18, 37, -55, -48), "point": Vector2(33.5, -66)})

	# --- routes, for progress and for the pursuers --------------------------
	var head := [Vector2(0, 1), Vector2(0, -51.5), Vector2(33.5, -51.5), Vector2(33.5, -73)]
	var fork_a := [[Vector2(28, -80), Vector2(28, -108)], [Vector2(39, -80), Vector2(39, -108)]]
	var mid := [Vector2(33.5, -115), Vector2(33.5, -167)]
	var fork_b := [[Vector2(27.3, -172), Vector2(27.3, -189)],
		[Vector2(40.7, -172), Vector2(40.7, -189)]]
	for a in fork_a:
		for b in fork_b:
			var line := PackedVector2Array(head + a + mid + b + [Vector2(34, -194.5)])
			routes.append(line)
			var cum := PackedFloat32Array([0.0])
			for i in range(1, line.size()):
				cum.append(cum[i - 1] + line[i].distance_to(line[i - 1]))
			route_len.append(cum)

	sections = [
		{"name": "INTAKE", "spawn": Vector2(0, -2), "heading": Vector2(0, -1), "until_z": -69.0},
		{"name": "MACHINE FLOOR", "spawn": Vector2(33.5, -72.5), "heading": Vector2(0, -1),
			"until_z": -120.6},
		{"name": "GRATE HALL", "spawn": Vector2(33.5, -123.0), "heading": Vector2(0, -1),
			"until_z": -164.2},
		{"name": "FACTORY CORE", "spawn": Vector2(34.0, -167.5), "heading": Vector2(0, -1),
			"until_z": -999.0},
	]

	# --- lamps -------------------------------------------------------------
	# On the walls, never over the floor: the camera sits high behind you and
	# anything hung mid-air comes between it and the deck.
	var sodium := Color8(255, 196, 130)
	var cold := Color8(160, 205, 255)
	var i := 0
	for z in [-6.0, -18.0, -30.0, -42.0]:
		_lamp(Vector3(-3.4 if i % 2 == 0 else 3.4, 3.3, z), sodium)
		i += 1
	for x in [-1.0, 9.0, 19.0, 29.0]:
		_lamp(Vector3(x, 3.3, -54.9 if i % 2 == 0 else -48.1), sodium)
		i += 1
	_lamp(Vector3(30.1, 3.3, -63), sodium)
	for z in [-78.0, -92.0, -106.0]:
		_lamp(Vector3(25.1, 5.8, z), cold, 9.0)
		_lamp(Vector3(41.9, 3.3, z), sodium)
	_lamp(Vector3(36.1, 3.3, -85.0), sodium, 8.0)
	_lamp(Vector3(36.1, 3.3, -100.0), sodium, 8.0)
	_lamp(Vector3(33.5, 3.3, -117.9), sodium)
	for z in [-124.0, -136.0, -148.0, -160.0]:
		_lamp(Vector3(29.1 if i % 2 == 0 else 37.9, 3.3, z), Color8(255, 160, 100))
		i += 1
	lights.append({"pos": Vector3(34, 6.0, -181), "color": Color8(120, 255, 200),
		"range": 16.0, "energy": 3.0, "bare": true})
	_lamp(Vector3(24.1, 3.3, -172), sodium)
	_lamp(Vector3(43.9, 3.3, -172), sodium)
	_lamp(Vector3(24.1, 3.3, -190), sodium)
	_lamp(Vector3(43.9, 3.3, -190), sodium)


func _lamp(at: Vector3, color: Color, reach: float = 12.0) -> void:
	lights.append({"pos": at, "color": color, "range": reach, "energy": 2.2})


func _flow_dir(rect: Rect2, dir: Vector2) -> void:
	flow.append({"rect": rect, "type": "dir", "dir": dir.normalized()})


func _flow_to(rect: Rect2, target: Vector2) -> void:
	flow.append({"rect": rect, "type": "to", "target": target})


func _flow_fork(rect: Rect2, split_x: float, left: Vector2, right: Vector2) -> void:
	flow.append({"rect": rect, "type": "fork", "split": split_x, "a": left, "b": right})


func _laser(a: Vector2, b: Vector2, floor_y: float, y0: float, y1: float, kind: String) -> void:
	lasers.append({"a": a, "b": b, "floor": floor_y, "y0": floor_y + y0, "y1": floor_y + y1,
		"kind": kind, "node": null, "cooldown": 0.0})


func _door(x0: float, x1: float, z0: float, z1: float, section: int) -> void:
	var b := _box(x0, x1, z0, z1, WALL_H, "door")
	b["open"] = true
	doors.append({"box": b, "node": null, "section": section, "closed": false, "t": 0.0})


# ---- queries ----------------------------------------------------------------
func floor_y(p: Vector2) -> float:
	for h in heights:
		if (h["rect"] as Rect2).has_point(p):
			var k := inverse_lerp(float(h["from"]), float(h["to"]), p.y)
			return lerpf(h["y0"], h["y1"], clampf(k, 0.0, 1.0))
	return 0.0


func surface_at(p: Vector2) -> String:
	var kind := "concrete"
	for s in surfaces:
		if (s["rect"] as Rect2).has_point(p):
			kind = s["kind"]
	return kind


## Does this box stand in the way of something whose feet are at `feet_y` and
## that is `height` tall? Open doors never do.
static func box_blocks(b: Dictionary, feet_y: float, height: float) -> bool:
	if b["open"]:
		return false
	return float(b["y1"]) > feet_y + StealthTuning.STEP_UP and float(b["y0"]) < feet_y + height


## Push a circle out of everything solid at its height. `ignore` lets a vault
## pass through the box it is clearing.
func collide(p: Vector2, radius: float, feet_y: float, height: float,
		ignore: Variant = null) -> Vector2:
	for pass_i in 2:
		for b in boxes:
			if b == ignore or not box_blocks(b, feet_y, height):
				continue
			var mn: Vector2 = b["min"]
			var mx: Vector2 = b["max"]
			if p.x < mn.x - radius or p.x > mx.x + radius \
					or p.y < mn.y - radius or p.y > mx.y + radius:
				continue
			var q := Vector2(clampf(p.x, mn.x, mx.x), clampf(p.y, mn.y, mx.y))
			var d := p - q
			var dist := d.length()
			if dist >= radius:
				continue
			if dist > 0.0001:
				p = q + d / dist * radius
			else:
				# centre inside: leave by the shortest way out
				var outs := [p.x - mn.x, mx.x - p.x, p.y - mn.y, mx.y - p.y]
				var best := 0
				for i in 4:
					if outs[i] < outs[best]:
						best = i
				match best:
					0: p.x = mn.x - radius
					1: p.x = mx.x + radius
					2: p.y = mn.y - radius
					_: p.y = mx.y + radius
	return p


## The 2.5D sight test. True if the segment from `a` to `b` passes through any
## box: the footprint is crossed in 2D, and somewhere over that stretch the
## line is below the box's top and above its bottom. Mirrors stealth_cone's
## `blocked()` line for line.
static func segment_blocked(a: Vector3, b: Vector3, list: Array) -> bool:
	var ox := a.x
	var oz := a.z
	var dx := b.x - a.x
	var dz := b.z - a.z
	for bx in list:
		if bx["open"]:
			continue
		var mn: Vector2 = bx["min"]
		var mx: Vector2 = bx["max"]
		var t0 := 0.0
		var t1 := 1.0
		if absf(dx) < 0.000001:
			if ox < mn.x or ox > mx.x:
				continue
		else:
			var ta := (mn.x - ox) / dx
			var tb := (mx.x - ox) / dx
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if absf(dz) < 0.000001:
			if oz < mn.y or oz > mx.y:
				continue
		else:
			var ta := (mn.y - oz) / dz
			var tb := (mx.y - oz) / dz
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if t0 >= t1:
			continue
		var ya := lerpf(a.y, b.y, t0)
		var yb := lerpf(a.y, b.y, t1)
		if float(bx["y1"]) > minf(ya, yb) and float(bx["y0"]) < maxf(ya, yb):
			return true
	return false


## The boxes that could cut a cone with its eye at `p`, nearest first, capped
## at what the shader can take.
func occluders_near(p: Vector2, reach: float) -> Array:
	var found: Array = []
	for b in boxes:
		if b["open"]:
			continue
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		var q := Vector2(clampf(p.x, mn.x, mx.x), clampf(p.y, mn.y, mx.y))
		var d := q.distance_to(p)
		if d <= reach:
			found.append([d, b])
	found.sort_custom(func(l, r): return l[0] < r[0])
	var out: Array = []
	for i in mini(found.size(), StealthTuning.MAX_OCCLUDERS):
		out.append(found[i][1])
	return out


## The heading the run wants here, or Vector2.ZERO if no zone says.
func heading_at(p: Vector2) -> Vector2:
	for z in flow:
		if not (z["rect"] as Rect2).has_point(p):
			continue
		match z["type"]:
			"dir":
				return z["dir"]
			"to":
				return ((z["target"] as Vector2) - p).normalized()
			_:
				var t: Vector2 = z["a"] if p.x < float(z["split"]) else z["b"]
				return (t - p).normalized()
	return Vector2.ZERO


func peek_at(p: Vector2) -> Variant:
	for z in peeks:
		if (z["rect"] as Rect2).has_point(p):
			return z["point"]
	return null


## Distance along whichever route runs closest, and that route's index.
func progress(p: Vector2) -> Vector2:
	var best_d := INF
	var best_s := 0.0
	var best_r := 0
	for r in routes.size():
		var line: PackedVector2Array = routes[r]
		var cum: PackedFloat32Array = route_len[r]
		for i in range(1, line.size()):
			var a := line[i - 1]
			var b := line[i]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			if d < best_d - 0.001:
				best_d = d
				best_s = cum[i - 1] + ab.length() * t
				best_r = r
	return Vector2(best_s, best_r)


func route_point(route: int, s: float) -> Vector2:
	var line: PackedVector2Array = routes[route]
	var cum: PackedFloat32Array = route_len[route]
	s = clampf(s, 0.0, cum[cum.size() - 1])
	for i in range(1, line.size()):
		if s <= cum[i]:
			var seg := cum[i] - cum[i - 1]
			return line[i - 1].lerp(line[i], (s - cum[i - 1]) / maxf(seg, 0.001))
	return line[line.size() - 1]


func total_length() -> float:
	var cum: PackedFloat32Array = route_len[0]
	return cum[cum.size() - 1]


func section_at(p: Vector2) -> int:
	for i in sections.size():
		if p.y > float(sections[i]["until_z"]):
			return i
	return sections.size() - 1


## Something a release can clear: a low box or an ankle wire, straight ahead
## within reach. Returns {box or laser, far: distance to its far side}.
func vault_target(p: Vector2, heading: Vector2, feet_y: float) -> Dictionary:
	var best := {}
	var best_d := INF
	var reach := StealthTuning.VAULT_REACH
	var r := StealthTuning.RADIUS
	for b in boxes:
		if not b["vault"]:
			continue
		var h := float(b["y1"]) - feet_y
		if h <= 0.1 or h > StealthTuning.VAULT_MAX_H or float(b["y0"]) > feet_y + 0.3:
			continue
		var hit := _ray_box(p, heading, reach, (b["min"] as Vector2) - Vector2(r, r),
			(b["max"] as Vector2) + Vector2(r, r))
		if hit.x >= 0.0 and hit.x < best_d:
			best_d = hit.x
			best = {"box": b, "near": hit.x, "far": hit.y, "top": b["y1"]}
	for l in lasers:
		if l["kind"] != "ankle" or absf(float(l["floor"]) - feet_y) > 0.5:
			continue
		var a: Vector2 = l["a"]
		var bb: Vector2 = l["b"]
		var mn := Vector2(minf(a.x, bb.x), minf(a.y, bb.y)) - Vector2(0.15, 0.15)
		var mx := Vector2(maxf(a.x, bb.x), maxf(a.y, bb.y)) + Vector2(0.15, 0.15)
		var hit := _ray_box(p, heading, reach, mn, mx)
		if hit.x >= 0.0 and hit.x < best_d:
			best_d = hit.x
			best = {"laser": l, "near": hit.x, "far": hit.y + 0.3, "top": l["y1"]}
	return best


## Ray against a 2D box: Vector2(entry, exit) distances, or (-1, -1).
static func _ray_box(o: Vector2, d: Vector2, reach: float, mn: Vector2, mx: Vector2) -> Vector2:
	var t0 := 0.0
	var t1 := reach
	for axis in 2:
		var oo := o[axis]
		var dd := d[axis]
		if absf(dd) < 0.00001:
			if oo < mn[axis] or oo > mx[axis]:
				return Vector2(-1, -1)
		else:
			var ta := (mn[axis] - oo) / dd
			var tb := (mx[axis] - oo) / dd
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
	if t0 > t1:
		return Vector2(-1, -1)
	return Vector2(t0, t1)


## A body of `height` standing at `p` on `feet_y`: which laser does it break?
func laser_hit(p: Vector2, feet_y: float, top: float) -> Variant:
	for l in lasers:
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(a + ab * t) > StealthTuning.RADIUS:
			continue
		if feet_y < float(l["y1"]) and feet_y + top > float(l["y0"]):
			return l
	return null


# ---- geometry ---------------------------------------------------------------
func _build() -> void:
	_mats["wall"] = _textured("corrugated_iron_02", 0.3, Color8(235, 235, 240), false)
	_mats["crate"] = _textured("rusty_metal", 0.8, Color8(255, 225, 175))
	_mats["pillar"] = _textured("rusty_metal", 0.5, Color8(170, 160, 150))
	_mats["machine"] = _textured("container_side", 0.35, Color8(205, 220, 210))
	_mats["vent"] = _textured("corrugated_iron_02", 0.5, Color8(165, 165, 170), false)
	_mats["catwalk"] = _textured("rusty_metal", 0.4, Color8(130, 120, 115))
	_mats["pipe"] = _textured("rusty_metal", 1.0, Color8(200, 150, 90))
	_mats["core"] = _textured("metal_plate", 0.3, Color8(120, 140, 135))
	var deck := ShaderMaterial.new()
	deck.shader = load("res://shaders/floor_patch.gdshader")
	deck.set_shader_parameter("kind", 0)
	deck.set_shader_parameter("deck_tex", load("res://assets/textures/concrete_floor_painted_diff.png"))
	_mats["floor"] = deck

	var parts := {}
	for b in boxes:
		var kind: String = b["kind"]
		if kind in ["door", "core"]:
			continue
		if not parts.has(kind):
			parts[kind] = SurfaceTool.new()
			parts[kind].begin(Mesh.PRIMITIVE_TRIANGLES)
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		_cube(parts[kind], Vector3(mn.x, b["y0"], mn.y), Vector3(mx.x, b["y1"], mx.y))
	for kind in parts:
		_commit(parts[kind], _mats[kind])

	_build_floors()
	_build_details()
	_build_core()
	for d in doors:
		_build_door(d)
	for l in lasers:
		_build_laser(l)
	for spec in lights:
		var omni := OmniLight3D.new()
		omni.position = spec["pos"]
		omni.light_color = spec["color"]
		omni.omni_range = spec["range"]
		omni.light_energy = spec["energy"]
		omni.omni_attenuation = 0.9
		add_child(omni)


func _textured(asset: String, scale: float, tint: Color, with_normal: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
	if with_normal:
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/%s_nor.png" % asset)
	mat.roughness = 0.85
	mat.metallic = 0.1
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	return mat


func _commit(st: SurfaceTool, mat: Material, parent: Node = self) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _cube(st: SurfaceTool, lo: Vector3, hi: Vector3) -> void:
	var c := [
		Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z),
		Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z),
	]
	# no bottom face: nothing is ever seen from below
	for f in [[1, 0, 3, 2], [4, 5, 6, 7], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2]]:
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2.ZERO)
			st.add_vertex(c[f[i]])


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_uv(Vector2(v.x, v.z))
		st.add_vertex(v)


## The deck: concrete everywhere at height 0, ramps and the catwalk where the
## height zones say, then each surface patch laid over it in its own material
## so the floor itself tells you how loud it is.
func _build_floors() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in [_r(-3.5, 3.5, -55, 1), _r(3.5, 37, -55, -48), _r(30, 37, -70, -55),
			_r(31, 42, -118, -70), _r(25, 31, -76, -70), _r(25, 31, -118, -112),
			_r(29, 38, -165, -118), _r(24, 44, -195, -165)]:
		_flat(st, r, 0.0)
	for h in heights:
		_sloped(st, h, 0.0)
	_commit(st, _mats["floor"])

	var shader: Shader = load("res://shaders/floor_patch.gdshader")
	var kinds := {"rubber": 1, "grate": 2, "gravel": 3, "water": 4}
	for s in surfaces:
		var kind: String = s["kind"]
		var pst := SurfaceTool.new()
		pst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rect: Rect2 = s["rect"]
		var sloped := false
		for h in heights:
			if (h["rect"] as Rect2).intersects(rect):
				sloped = true
				var clip := (h["rect"] as Rect2).intersection(rect)
				var hh: Dictionary = h.duplicate()
				hh["rect"] = clip
				_sloped(pst, hh, 0.012)
		if not sloped:
			_flat(pst, rect, 0.012)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("kind", kinds[kind])
		mat.set_shader_parameter("grate_tex", load("res://assets/textures/metal_grate_rusty_diff.png"))
		mat.set_shader_parameter("plate_tex", load("res://assets/textures/metal_plate_diff.png"))
		_commit(pst, mat)


func _flat(st: SurfaceTool, r: Rect2, y: float) -> void:
	var a := Vector3(r.position.x, y, r.end.y)
	var b := Vector3(r.end.x, y, r.end.y)
	var c := Vector3(r.end.x, y, r.position.y)
	var d := Vector3(r.position.x, y, r.position.y)
	_quad(st, a, b, c, d)


func _sloped(st: SurfaceTool, h: Dictionary, lift: float) -> void:
	var r: Rect2 = h["rect"]
	var y_at := func(z: float) -> float:
		var k := clampf(inverse_lerp(float(h["from"]), float(h["to"]), z), 0.0, 1.0)
		return lerpf(h["y0"], h["y1"], k) + lift
	var near_z := r.end.y
	var far_z := r.position.y
	_quad(st, Vector3(r.position.x, y_at.call(near_z), near_z),
		Vector3(r.end.x, y_at.call(near_z), near_z),
		Vector3(r.end.x, y_at.call(far_z), far_z),
		Vector3(r.position.x, y_at.call(far_z), far_z))


## Lamps on the walls, hazard paint round the doors, pipe runs along the wall
## tops — the cheap dressing that turns grey boxes into a factory.
func _build_details() -> void:
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in lights:
		if spec.get("bare", false):
			continue
		var p: Vector3 = spec["pos"]
		_cube(glow, p + Vector3(-0.22, -0.1, -0.22), p + Vector3(0.22, 0.1, 0.22))
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color8(255, 226, 170)
	_commit(glow, glow_mat)

	# pipe runs along the tops of the long walls
	var pipes := SurfaceTool.new()
	pipes.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		if b["kind"] != "wall":
			continue
		var mn: Vector2 = b["min"]
		var mx: Vector2 = b["max"]
		var size := mx - mn
		if maxf(size.x, size.y) < 8.0:
			continue
		var top: float = b["y1"]
		if size.x > size.y:
			_cube(pipes, Vector3(mn.x, top, mn.y + 0.15), Vector3(mx.x, top + 0.35, mn.y + 0.5))
		else:
			_cube(pipes, Vector3(mn.x + 0.15, top, mn.y), Vector3(mn.x + 0.5, top + 0.35, mx.y))
	_commit(pipes, _mats["pipe"])

	# machinery dressing on the island: indicator panels that read from above
	var panel := SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-80.0, -88.0, -96.0, -104.0]:
		_cube(panel, Vector3(30.95, 1.4, z - 1.0), Vector3(31.02, 2.2, z + 1.0))
		_cube(panel, Vector3(35.98, 1.4, z - 1.0), Vector3(36.05, 2.2, z + 1.0))
	var panel_mat := StandardMaterial3D.new()
	panel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	panel_mat.albedo_color = Color8(90, 255, 170)
	_commit(panel, panel_mat)


func _build_core() -> void:
	var core := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.2
	mesh.bottom_radius = 3.4
	mesh.height = 9.0
	mesh.radial_segments = 18
	core.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/core.gdshader")
	core.material_override = mat
	core.position = core_pos + Vector3(0, 4.5, 0)
	add_child(core)

	# the access door in the back wall: the end of the line
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(5.6, 3.6, 0.2)
	door.mesh = dm
	var door_mat := StandardMaterial3D.new()
	door_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	door_mat.albedo_color = Color8(80, 255, 190)
	door.material_override = door_mat
	door.position = Vector3(34, 1.8, -194.95)
	add_child(door)


func _build_door(d: Dictionary) -> void:
	var b: Dictionary = d["box"]
	var mn: Vector2 = b["min"]
	var mx: Vector2 = b["max"]
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(mx.x - mn.x, WALL_H, mx.y - mn.y)
	node.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/blast_door.gdshader")
	node.material_override = mat
	node.position = Vector3((mn.x + mx.x) * 0.5, WALL_H * 1.5, (mn.y + mx.y) * 0.5)
	add_child(node)
	d["node"] = node
	_set_door_y(d, 1.0)


func _set_door_y(d: Dictionary, open_k: float) -> void:
	var node: MeshInstance3D = d["node"]
	node.position.y = WALL_H * 0.5 + open_k * (WALL_H - 0.25)
	node.visible = open_k < 0.995


func _build_laser(l: Dictionary) -> void:
	var a: Vector2 = l["a"]
	var b: Vector2 = l["b"]
	var root := Node3D.new()
	add_child(root)
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := a.distance_to(b)
	mesh.size = Vector3(length, 0.035, 0.035)
	beam.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/laser.gdshader")
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (a + b) * 0.5
	var y := (float(l["y0"]) + float(l["y1"])) * 0.5
	beam.position = Vector3(mid.x, y, mid.y)
	beam.rotation.y = -atan2(b.y - a.y, b.x - a.x)
	root.add_child(beam)
	# emitters at either end
	for end in [a, b]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, y - float(l["floor"]) + 0.2, 0.18)
		post.mesh = pm
		post.material_override = _mats["pipe"]
		post.position = Vector3(end.x, (y + float(l["floor"])) * 0.5 + 0.1, end.y)
		root.add_child(post)
	l["node"] = beam
	l["mat"] = mat


# ---- live state -------------------------------------------------------------
func close_door(section: int) -> void:
	for d in doors:
		if d["section"] == section and not d["closed"]:
			d["closed"] = true
			d["t"] = 0.0


func open_doors() -> void:
	for d in doors:
		if d["closed"]:
			d["closed"] = false
			d["t"] = 0.0


func reset_live() -> void:
	for d in doors:
		d["closed"] = false
		d["t"] = 1.0
		(d["box"] as Dictionary)["open"] = true
		_set_door_y(d, 1.0)
	for l in lasers:
		l["cooldown"] = 0.0


## Animate doors. A door counts as solid from the moment it starts to fall —
## it is the slam, not the landing, that seals you in.
func step(delta: float) -> bool:
	var changed := false
	for d in doors:
		d["t"] = minf(1.0, float(d["t"]) + delta / StealthTuning.DOOR_TIME)
		var k: float = d["t"]
		var box: Dictionary = d["box"]
		if d["closed"]:
			k = k * k
			_set_door_y(d, 1.0 - k)
			if box["open"]:
				box["open"] = false
				changed = true
		else:
			_set_door_y(d, k)
			if not box["open"] and k > 0.6:
				box["open"] = true
				changed = true
	for l in lasers:
		l["cooldown"] = maxf(0.0, float(l["cooldown"]) - delta)
		var mat: ShaderMaterial = l.get("mat")
		if mat != null:
			mat.set_shader_parameter("tripped", 1.0 if l["cooldown"] > 0.0 else 0.0)
	return changed
