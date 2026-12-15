class_name Level
extends Node3D
## Phase 1: Infiltration to Factory Core — the facility, as data and geometry.
##
## The facility is the runner's hall, four times over: 28 m wall to wall, 19 m
## to the roof trusses, galleries stacked up both sides, columns on a 9 m bay
## (HallKit builds all of that, in the runner's own shader and palettes). The
## halls are joined by blast doors, and what is on their floors is what the
## stealth is played against:
##
##   INTAKE         a tripwire, rail wagons with a sneak lane behind them, a
##                  sweeper and a pacer, a grated trench a camera watches
##   MACHINE FLOOR  a sentry to take from behind, then a fork round a 60 m
##                  machine: up onto the gallery (a laser and a camera, no
##                  guards) or along the conveyor bay (a pacer, loud floors)
##   FOUNDRY        glowing grates over the pits, steam vents to hide behind,
##                  a tripwire, a pacer and a camera on the quiet lane
##   ATRIUM         planters and trees round a feed column, a guard on a loop
##                  and one watching the way out — which is the whole end of
##                  the hall, open onto
##   INTERSECTION   the runner's own (Hub): a 60 m chamber, a well through its
##                  floor and roof, four doorways. Through the well (WellShaft):
##                  wings down, or the snap-hook up. Through the doorways, three
##                  more halls:
##   FURNACE HALL   west: furnaces and steam, a pacer, a camera
##   SERVICE HALL   north: tripwires and a camera among the containers, a sentry
##   CRYO HALL      east: a gallery ramp over a floor two pacers walk
##                  ...and every way ends at the next intersection.
##
## Everything solid is an axis-aligned box with a bottom and a top — walls,
## columns, crates, wagons, machinery, doors. That one shape answers all four
## questions the game asks of the world, with the same numbers each time:
##
##   collision   a circle pushed out of every box that stands at its height
##   sight       a 2.5D segment test: does the eye-to-head line pass through
##               a box's footprint below its top? This is exactly the test the
##               cone shader runs per pixel, so the cone on the floor IS the
##               detection volume — no invisible hitbox
##   cover       tall boxes cut a wedge out of a cone; waist-high ones only
##               hide you while you creep
##   vaulting    a low box ahead is something a release can clear
##
## Raised walkways are LAYERS: a height zone is only stood on by something
## that was already within a step of it, so the deck under a gallery stays the
## deck, and a ramp is climbed from its foot rather than stepped onto halfway.
##
## Forward is not a track. FLOW zones give the heading the run wants at any
## point — a direction down a hall, or a point to make for at a door or a fork
## — and the runner turns onto it at a limited rate. Across a hall you are
## free: 28 m of it.
##
## Authoring is in each hall's own frame — u across (positive to the right of
## the way in), v along — and every box becomes a world AABB, which works
## because halls only ever face along an axis.

const DOOR_H := 6.0
const GAL_Y := 4.8                ## the first gallery, where the high path runs
const CELL := 24.0                ## prop meshes are batched per cell, so each
                                  ## stays within reach of only a few lamps
const VAULTABLE := ["crate", "pipe", "drum", "conveyor", "planter"]

## Solid boxes: {min: Vector2(x, z), max, y0, y1, kind, vault, open, see}
var boxes: Array = []
var halls: Array = []
var doors: Array = []           ## {box, node, section, closed, t, h}
var lasers: Array = []          ## {a, b, floor, y0, y1, node, kind}
var heights: Array = []         ## {rect, y0, y1, axis, from, to}
var surfaces: Array = []        ## {rect, kind}
var flow: Array = []            ## {rect, type, ...}
var peeks: Array = []           ## {rect, point}
var routes: Array = []          ## Array of PackedVector2Array
var route_len: Array = []       ## cumulative lengths per route
var sections: Array = []
var guards: Array = []          ## spawn specs
var cameras: Array = []
var lights: Array = []
var goals: Array = []            ## {rect, y, name}: stand in one to finish
var core_pos := Vector3.ZERO
var shaft: WellShaft
var hub: Hub                     ## the intersection at the end of the atrium
var hub2: Hub                    ## the next one: wherever the way you took leads
var next_face := -1              ## the face of `hub` that `hub2` stands beyond, or -1

## Each face of the intersection, as a way out of it: what it is called, the
## palette it wears, and the section a hall behind it is.
const BRANCH_LEN := 54.0
const EXITS := {
	0: {"label": "NORTH", "name": "SERVICE HALL", "variant": 0, "section": 6},
	1: {"label": "SOUTH", "name": "ATRIUM", "variant": 3, "section": 3},
	2: {"label": "WEST", "name": "FURNACE HALL", "variant": 1, "section": 5},
	3: {"label": "EAST", "name": "CRYO HALL", "variant": 2, "section": 7},
	4: {"label": "UP", "name": "SNAP-HOOK CLIMB", "variant": 2, "section": 4},
	5: {"label": "DOWN", "name": "WINGS DESCENT", "variant": 1, "section": 4},
}

var _h: Dictionary = {}          ## the hall being authored
var _kit: HallKit
var _mats := {}
var _parts := {}                 ## "material|cell" -> [SurfaceTool, material key]
var _signs: Array = []
var _extras: Array = []          ## nodes made while authoring, added in _build


func _ready() -> void:
	_kit = HallKit.new()
	_author()
	_build()


# ---- the hall frame ------------------------------------------------------------
static func _r(x0: float, x1: float, z0: float, z1: float) -> Rect2:
	return Rect2(minf(x0, x1), minf(z0, z1), absf(x1 - x0), absf(z1 - z0))


func _w(u: float, v: float) -> Vector2:
	var d: Vector2 = _h["dir"]
	return (_h["origin"] as Vector2) + d * v + Vector2(-d.y, d.x) * u


func _w3(u: float, y: float, v: float) -> Vector3:
	var p := _w(u, v)
	return Vector3(p.x, y, p.y)


func _wr(u0: float, u1: float, v0: float, v1: float) -> Rect2:
	var a := _w(u0, v0)
	var b := _w(u1, v1)
	return _r(a.x, b.x, a.y, b.y)


## A direction in the hall's frame, in the world.
func _wd(du: float, dv: float) -> Vector2:
	var d: Vector2 = _h["dir"]
	return (d * dv + Vector2(-d.y, d.x) * du).normalized()


func _begin_hall(name: String, variant: int, origin: Vector2, dir: Vector2, length: float,
		gaps: Array, skip: Array = []) -> void:
	_h = {"name": name, "variant": variant, "origin": origin, "dir": dir, "length": length,
		"gaps": gaps, "skip": skip}
	_h["rect"] = _wr(-HallKit.HW, HallKit.HW, 0.0, length)
	halls.append(_h)
	# the shell's collision: walls (with their doorways cut) and the columns
	var hw := HallKit.HW
	for side in ["left", "right", "start", "end"]:
		for p in HallKit.wall_pieces(_h, side):
			var r: Rect2
			match side:
				"left":
					r = _wr(-hw - 1.0, -hw, p[0], p[1])
				"right":
					r = _wr(hw, hw + 1.0, p[0], p[1])
				"start":
					r = _wr(p[0], p[1], -1.0, 0.0)
				_:
					r = _wr(p[0], p[1], length, length + 1.0)
			_box_r(r, p[2], p[3], "wall")
	for i in int(floor(length / HallKit.BAY)):
		var vc := HallKit.BAY * 0.5 + i * HallKit.BAY
		for s in [-1.0, 1.0]:
			var cut := false
			for g in gaps:
				if g["side"] == ("left" if s < 0 else "right") and g["b"] > vc - 1.2 and g["a"] < vc + 1.2:
					cut = true
			if not cut:
				_box_r(_wr(s * (hw - 1.2), s * hw, vc - 0.6, vc + 0.6), 0.0, HallKit.CEIL, "column")


# ---- solids and their looks ----------------------------------------------------
func _box_r(r: Rect2, y0: float, y1: float, kind: String, see: bool = true) -> Dictionary:
	var b := {
		"min": r.position, "max": r.end, "y0": y0, "y1": y1, "kind": kind,
		"vault": y1 - y0 <= StealthTuning.VAULT_MAX_H and y0 < 0.05 and kind in VAULTABLE,
		"open": false, "see": see,
	}
	boxes.append(b)
	return b


func _hb(u0: float, u1: float, v0: float, v1: float, y1: float, kind: String,
		y0: float = 0.0, see: bool = true) -> Dictionary:
	return _box_r(_wr(u0, u1, v0, v1), y0, y1, kind, see)


## The SurfaceTool for one material in the cell around `at`.
func _st(key: String, at: Vector2) -> SurfaceTool:
	var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	var id := "%s|%d,%d" % [key, cell.x, cell.y]
	if not _parts.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_parts[id] = [st, key]
	return _parts[id][0]


func _cube(key: String, r: Rect2, y0: float, y1: float) -> void:
	var c := r.get_center()
	HallKit.box(_st(key, c), Vector3(c.x, (y0 + y1) * 0.5, c.y), Vector3(r.size.x, y1 - y0, r.size.y))


## A visual-only box, in the hall's frame.
func _vb(key: String, u0: float, u1: float, v0: float, v1: float, y0: float, y1: float) -> void:
	_cube(key, _wr(u0, u1, v0, v1), y0, y1)


func _cyl(key: String, u: float, v: float, radius: float, y0: float, y1: float, n: int = 10) -> void:
	var p := _w(u, v)
	HallKit.prism(_st(key, p), Vector3(p.x, (y0 + y1) * 0.5, p.y), radius, y1 - y0, n)


## A box tilted in the hall's frame (ramps, braces): centre, size in (u, y, v)
## and a pitch about u.
func _tilted(key: String, u: float, y: float, v: float, size: Vector3, pitch: float) -> void:
	var p := _w(u, v)
	var yaw := Basis(Vector3.UP, atan2(-(_h["dir"] as Vector2).x, -(_h["dir"] as Vector2).y))
	HallKit.box(_st(key, p), Vector3(p.x, y, p.y), size, yaw * Basis(Vector3.RIGHT, pitch))


func _struct() -> String:
	return "struct%d" % int(_h["variant"])


func _hash(u: float, v: float) -> float:
	return fposmod(sin(u * 12.9898 + v * 78.233) * 43758.5453, 1.0)


func _crate(u: float, v: float, w: float = 1.4, d: float = 1.2, h: float = 1.15) -> void:
	var r := _wr(u - w * 0.5, u + w * 0.5, v - d * 0.5, v + d * 0.5)
	_box_r(r, 0.0, h, "crate")
	_cube("crate" if _hash(u, v) < 0.6 else "crate_b", r, 0.0, h)
	_cube("dark", r.grow(0.03), h - 0.14, h - 0.05)


## Two crates, the top one set askew: tall enough to stand behind.
func _stack(u: float, v: float) -> void:
	var r := _wr(u - 0.8, u + 0.8, v - 0.75, v + 0.75)
	_box_r(r, 0.0, 2.3, "stack")
	_cube("crate", r, 0.0, 1.15)
	_cube("dark", r.grow(0.03), 1.0, 1.1)
	_tilted("crate_b", u + 0.1, 1.72, v - 0.05, Vector3(1.4, 1.15, 1.3), 0.0)


## A shipping container, or a stack of them. Long along whichever side is
## longer; corner posts and door bars read the scale at a glance.
func _container(u0: float, u1: float, v0: float, v1: float, tiers: int = 1) -> void:
	var tier := 2.6
	_hb(u0, u1, v0, v1, tier * tiers, "container")
	for t in tiers:
		var looks := ["cont_r", "cont_b", "cont_g", "cont_y"]
		var look: String = looks[int(_hash(u0 + t * 3.1, v0) * 4.0) % 4]
		var y0 := t * tier
		_vb(look, u0, u1, v0, v1, y0 + 0.02, y0 + tier - 0.02)
		for cu in [u0, u1 - 0.18]:
			for cv in [v0, v1 - 0.18]:
				_vb("dark", cu - 0.01, cu + 0.19, cv - 0.01, cv + 0.19, y0, y0 + tier)
		_vb("dark", u0 - 0.02, u1 + 0.02, v0 - 0.02, v1 + 0.02, y0 + tier - 0.12, y0 + tier)


## A rail wagon on the painted rails: a hopper on two bogies.
func _wagon(u0: float, u1: float, v0: float, v1: float, hot: bool = false) -> void:
	_hb(u0, u1, v0, v1, 3.2, "wagon")
	_vb("wagon", u0, u1, v0, v1, 0.75, 3.05)
	_vb("dark", u0 - 0.05, u1 + 0.05, v0 - 0.05, v1 + 0.05, 3.05, 3.2)
	for k in 4:
		var rv := lerpf(v0 + 0.4, v1 - 0.4, float(k) / 3.0)
		_vb("dark", u0 - 0.06, u1 + 0.06, rv - 0.1, rv + 0.1, 0.8, 3.05)
	for bv in [v0 + 2.2, v1 - 2.2]:
		_vb("dark", u0 + 0.3, u1 - 0.3, bv - 1.2, bv + 1.2, 0.05, 0.75)
	if hot:
		_vb("hot", u0 + 0.15, u1 - 0.15, v0 + 0.15, v1 - 0.15, 3.2, 3.26)       # on the lid, or the lid hides it


func _drum(u: float, v: float) -> void:
	_hb(u - 0.43, u + 0.43, v - 0.43, v + 0.43, 1.0, "drum")
	var look := "drum" if _hash(u, v) < 0.55 else "drum_r"
	_cyl(look, u, v, 0.42, 0.0, 1.0)
	_cyl("dark", u, v, 0.44, 0.3, 0.36)
	_cyl("dark", u, v, 0.44, 0.68, 0.74)


## A low pipe bundle laid across the floor: vault it, or walk round.
func _pipe(u0: float, u1: float, v0: float, v1: float, h: float = 0.6) -> void:
	_hb(u0, u1, v0, v1, h, "pipe")
	var along_u := absf(u1 - u0) > absf(v1 - v0)
	var span := absf(u1 - u0) if along_u else absf(v1 - v0)
	var mid_u := (u0 + u1) * 0.5
	var mid_v := (v0 + v1) * 0.5
	var t := (absf(v1 - v0) if along_u else absf(u1 - u0)) * 0.5
	for k in 2:
		var off := lerpf(-t * 0.5, t * 0.5, float(k))
		if along_u:
			_vb("pipe", u0, u1, mid_v + off - t * 0.45, mid_v + off + t * 0.45, 0.0, h * (0.85 + 0.15 * k))
		else:
			_vb("pipe", mid_u + off - t * 0.45, mid_u + off + t * 0.45, v0, v1, 0.0, h * (0.85 + 0.15 * k))
	for k in int(span / 2.2) + 1:
		var at := -span * 0.5 + 0.4 + k * 2.2
		if along_u:
			_vb("dark", mid_u + at - 0.08, mid_u + at + 0.08, v0 - 0.08, v1 + 0.08, 0.0, h + 0.06)
		else:
			_vb("dark", u0 - 0.08, u1 + 0.08, mid_v + at - 0.08, mid_v + at + 0.08, 0.0, h + 0.06)


## A steam vent: a riser to hide behind, glowing at the grille, venting.
func _vent(u: float, v: float, hot: bool) -> void:
	_hb(u - 0.7, u + 0.7, v - 0.7, v + 0.7, 5.5, "vent")
	_vb("vent", u - 0.7, u + 0.7, v - 0.7, v + 0.7, 0.0, 5.2)
	_vb("dark", u - 0.8, u + 0.8, v - 0.8, v + 0.8, 5.2, 5.5)
	_vb("hot" if hot else "glow_c", u - 0.72, u + 0.72, v - 0.72, v + 0.72, 0.7, 1.1)
	_steam(u, v, 5.5, 13.0)
	if hot:
		lights.append({"pos": _w3(u, 1.0, v), "color": Color8(255, 130, 60), "range": 6.0,
			"energy": 1.4})


func _steam(u: float, v: float, y0: float, y1: float) -> void:
	var st := _st("steam", _w(u, v))
	var p := _w(u, v)
	for a in [0.0, PI * 0.5]:
		var dx := cos(a) * 0.9
		var dz := sin(a) * 0.9
		var quad := [Vector3(p.x - dx, y0, p.y - dz), Vector3(p.x + dx, y0, p.y + dz),
			Vector3(p.x + dx * 2.6, y1, p.y + dz * 2.6), Vector3(p.x - dx * 2.6, y1, p.y - dz * 2.6)]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(quad[i])


## A press: heavy base, two columns, the ram hung between them.
func _press(u0: float, u1: float, v0: float, v1: float) -> void:
	_hb(u0, u1, v0, v1, 4.2, "press")
	_vb("machine", u0, u1, v0, v1, 0.0, 1.0)
	_vb("hazard", u0 - 0.02, u1 + 0.02, v0 - 0.02, v1 + 0.02, 0.9, 1.05)
	_vb("dark", u0, u0 + 0.35, v0, v1, 1.0, 4.2)
	_vb("dark", u1 - 0.35, u1, v0, v1, 1.0, 4.2)
	_vb("machine", u0, u1, v0, v1, 3.5, 4.2)
	_vb("pipe", u0 + 0.5, u1 - 0.5, v0 + 0.2, v1 - 0.2, 2.2, 3.5)


## A conveyor: waist-high, so it hides a creep and nothing else.
func _conveyor(u0: float, u1: float, v0: float, v1: float) -> void:
	_hb(u0, u1, v0, v1, 1.05, "conveyor")
	_vb("belt", u0 + 0.1, u1 - 0.1, v0, v1, 0.85, 1.0)
	_vb("dark", u0, u0 + 0.12, v0, v1, 0.75, 1.05)
	_vb("dark", u1 - 0.12, u1, v0, v1, 0.75, 1.05)
	var n := int(absf(v1 - v0) / 3.0)
	for k in n + 1:
		var lv := lerpf(minf(v0, v1) + 0.2, maxf(v0, v1) - 0.2, float(k) / maxf(n, 1))
		_vb("dark", u0 + 0.05, u1 - 0.05, lv - 0.1, lv + 0.1, 0.0, 0.8)
		if k < n and _hash(lv, u0) < 0.6:
			var pu := (u0 + u1) * 0.5
			_vb("crate_b" if k % 2 == 0 else "crate", pu - 0.4, pu + 0.4, lv + 1.0, lv + 1.8, 1.0, 1.35)


func _planter(u: float, v: float, w: float, d: float) -> void:
	_hb(u - w * 0.5, u + w * 0.5, v - d * 0.5, v + d * 0.5, 1.0, "planter")
	_vb("planter", u - w * 0.5, u + w * 0.5, v - d * 0.5, v + d * 0.5, 0.0, 0.95)
	_vb("soil", u - w * 0.5 + 0.1, u + w * 0.5 - 0.1, v - d * 0.5 + 0.1, v + d * 0.5 - 0.1, 0.95, 1.0)
	for k in 4:
		var bu := u + (_hash(u + k, v) - 0.5) * (w - 0.5)
		var bv := v + (_hash(v + k, u) - 0.5) * (d - 0.5)
		var s := 0.35 + _hash(bu, bv) * 0.3
		_vb("leaf" if k % 2 == 0 else "leaf2", bu - s, bu + s, bv - s, bv + s, 0.9, 1.3 + s)


## A tree in a raised bed: the trunk stops a cone, the canopy is only leaves.
func _tree(u: float, v: float) -> void:
	_hb(u - 1.1, u + 1.1, v - 1.1, v + 1.1, 0.7, "planter")
	_hb(u - 0.35, u + 0.35, v - 0.35, v + 0.35, 7.0, "trunk")
	_vb("planter", u - 1.1, u + 1.1, v - 1.1, v + 1.1, 0.0, 0.7)
	_vb("soil", u - 1.0, u + 1.0, v - 1.0, v + 1.0, 0.7, 0.74)
	_vb("trunk", u - 0.3, u + 0.3, v - 0.3, v + 0.3, 0.7, 7.0)
	# the crown stays above the chase camera and under the second gallery
	for k in 8:
		var cu := u + (_hash(u + k * 1.7, v) - 0.5) * 3.2
		var cv := v + (_hash(v + k * 2.3, u) - 0.5) * 3.6
		var cy := 6.3 + _hash(cu, cv) * 1.5
		var s := 0.8 + _hash(cv, cu) * 0.6
		_vb("leaf" if k % 3 else "leaf2", cu - s, cu + s, cv - s, cv + s, cy - s * 0.8, cy + s * 0.8)


## Vines down a column, for the overgrown hall.
func _vines(u: float, v: float) -> void:
	var s := signf(u)
	for k in 6:
		var y0 := 0.4 + _hash(v, k) * 12.0
		var len := 1.5 + _hash(k, v) * 4.0
		var off := (_hash(k * 3.0, v) - 0.5) * 1.0
		_vb("leaf", u - s * 0.7 - 0.12, u - s * 0.7 + 0.12, v + off - 0.25, v + off + 0.25,
			y0, minf(y0 + len, 18.0))


func _furnace(u0: float, u1: float, v0: float, v1: float) -> void:
	_hb(u0, u1, v0, v1, 5.5, "furnace")
	_vb("furnace", u0, u1, v0, v1, 0.0, 5.5)
	_vb("dark", u0 - 0.1, u1 + 0.1, v0 - 0.1, v1 + 0.1, 5.2, 5.6)
	# the mouth, on the side that faces the middle of the hall
	var face := u0 if absf(u0) < absf(u1) else u1
	var out := -0.06 if face == u0 else 0.06
	var mv := (v0 + v1) * 0.5
	_vb("hot", face + out - 0.04, face + out + 0.04, mv - 1.6, mv + 1.6, 0.8, 2.8)
	_vb("hazard", face + out * 2.0 - 0.05, face + out * 2.0 + 0.05, mv - 2.0, mv + 2.0, 2.8, 3.1)
	var cu := (u0 + u1) * 0.5
	_vb(_struct(), cu - 0.8, cu + 0.8, mv - 0.8, mv + 0.8, 5.6, HallKit.CEIL)
	lights.append({"pos": _w3(face + out * 30.0, 1.8, mv), "color": Color8(255, 120, 50),
		"range": 11.0, "energy": 2.4})


## The gantry crane: runway, bridge, trolley, and whatever it is carrying.
func _crane(v: float, hook_u: float, load: String) -> void:
	var y := 13.2
	var s := _struct()
	_vb(s, -13.6, 13.6, v - 0.45, v + 0.45, y - 0.45, y + 0.45)
	_vb("hazard", -13.6, 13.6, v - 0.47, v - 0.43, y - 0.4, y + 0.4)
	for side in [-1.0, 1.0]:
		_vb(s, side * 13.6 - 0.6, side * 13.6 + 0.6, v - 1.8, v + 1.8, y - 0.8, y + 0.2)
	_vb("dark", hook_u - 1.0, hook_u + 1.0, v - 1.0, v + 1.0, y - 1.3, y - 0.45)
	var bottom := 8.4
	for du in [-0.35, 0.35]:
		_vb("dark", hook_u + du - 0.04, hook_u + du + 0.04, v - 0.04, v + 0.04, bottom, y - 1.3)
	_vb("hazard", hook_u - 0.45, hook_u + 0.45, v - 0.3, v + 0.3, bottom - 0.6, bottom)
	match load:
		"container":
			_vb("cont_y", hook_u - 3.0, hook_u + 3.0, v - 1.22, v + 1.22, bottom - 3.4, bottom - 0.8)
			_vb("dark", hook_u - 3.02, hook_u + 3.02, v - 1.24, v + 1.24, bottom - 0.92, bottom - 0.8)
		"crucible":
			_cyl("furnace", hook_u, v, 1.6, bottom - 3.2, bottom - 0.6, 12)
			_cyl("hot", hook_u, v, 1.35, bottom - 0.66, bottom - 0.58, 12)
			lights.append({"pos": _w3(hook_u, bottom - 1.0, v), "color": Color8(255, 140, 60),
				"range": 10.0, "energy": 1.6})


## A raised walkway's ramp along v, from y0 to y1. Three things: the floor
## zone that carries you up, the body under it that a deck-level walker bumps
## into instead of stepping onto it halfway, and the railing on the open side
## that keeps you on it. The railing and the body under it are not sight
## blockers: they would only add slivers of shadow, and the cone shader takes
## a limited number of boxes.
func _ramp(u0: float, u1: float, v0: float, v1: float, y0: float, y1: float, rail_u: float) -> void:
	var r := _wr(u0, u1, v0, v1)
	var axis := 0 if absf((_h["dir"] as Vector2).x) > 0.5 else 1
	heights.append({"rect": r, "y0": y0, "y1": y1, "axis": axis,
		"from": _w(0, v0)[axis], "to": _w(0, v1)[axis]})
	var seg := 3.0
	var n := int(ceil(absf(v1 - v0) / seg))
	for k in n:
		var va := v0 + (v1 - v0) * float(k) / n
		var vb := v0 + (v1 - v0) * float(k + 1) / n
		var ha := lerpf(y0, y1, float(k) / n)
		var hb := lerpf(y0, y1, float(k + 1) / n)
		var lo := minf(ha, hb)
		var hi := maxf(ha, hb)
		if lo > 0.4:
			_hb(u0, u1, va, vb, lo, "under", 0.0, false)
		# no railing over the bottom few metres: a ramp can be joined from the
		# side where it is still only a step up
		if hi > StealthTuning.STEP_UP * 2.0:
			_hb(rail_u - 0.08, rail_u + 0.08, va, vb, lo + 1.4, "rail", lo + 0.15, false)
	# the slab itself, and its railing and legs
	var length := absf(v1 - v0)
	var rise := y1 - y0
	var mid_v := (v0 + v1) * 0.5
	var pitch := atan2(rise, length) * signf(v1 - v0)
	var slab := Vector3(absf(u1 - u0), 0.3, sqrt(length * length + rise * rise))
	_tilted("walk%d" % int(_h["variant"]), (u0 + u1) * 0.5, (y0 + y1) * 0.5 - 0.15, mid_v, slab, pitch)
	_tilted(_struct(), rail_u, (y0 + y1) * 0.5 + 1.05, mid_v, Vector3(0.1, 0.1, slab.z), pitch)
	_tilted(_struct(), rail_u, (y0 + y1) * 0.5 + 0.55, mid_v, Vector3(0.08, 0.08, slab.z), pitch)
	for k in 4:
		var t := (k + 0.5) / 4.0
		var lv := lerpf(v0, v1, t)
		var ly := lerpf(y0, y1, t)
		_vb(_struct(), rail_u - 0.06, rail_u + 0.06, lv - 0.06, lv + 0.06, ly, ly + 1.1)
		if ly > 0.6:
			_vb(_struct(), rail_u - 0.15, rail_u + 0.15, lv - 0.15, lv + 0.15, 0.0, ly - 0.3)


## A flat raised walkway at y along v, with its railing.
func _walkway(u0: float, u1: float, v0: float, v1: float, y: float, rail_u: float) -> void:
	var axis := 0 if absf((_h["dir"] as Vector2).x) > 0.5 else 1
	heights.append({"rect": _wr(u0, u1, v0, v1), "y0": y, "y1": y, "axis": axis,
		"from": _w(0, v0)[axis], "to": _w(0, v1)[axis]})
	_hb(rail_u - 0.08, rail_u + 0.08, v0, v1, y + 1.4, "rail", y + 0.15, false)


func _surface(rect: Rect2, kind: String) -> void:
	surfaces.append({"rect": rect, "kind": kind, "heat": 1.0 if _h.get("name") == "FOUNDRY" else 0.15})


func _sign(text: String, u: float, y: float, v: float, face: Vector2, color: Color,
		size: int = 96) -> void:
	_signs.append({"text": text, "pos": _w3(u, y, v), "face": face, "color": color, "size": size})


## Wall lamps on the columns, alternating sides, every other bay: the light
## the props and the bodies are seen by (the shell carries its own).
func _hall_lamps(color: Color) -> void:
	var n := int(floor(float(_h["length"]) / HallKit.BAY))
	for i in range(0, n, 2):
		var vc := HallKit.BAY * 0.5 + i * HallKit.BAY
		var s := -1.0 if (i / 2) % 2 == 0 else 1.0
		var lamp := _w3(s * (HallKit.HW - 1.4), 3.8, vc)
		lights.append({"pos": lamp, "color": color, "range": 15.0, "energy": 1.7})
		_vb("glow%d" % int(_h["variant"]), s * (HallKit.HW - 1.28) - 0.12, s * (HallKit.HW - 1.28) + 0.12,
			vc - 0.3, vc + 0.3, 3.65, 3.95)


func _flow_dir(rect: Rect2, dir: Vector2) -> void:
	flow.append({"rect": rect, "type": "dir", "dir": dir.normalized()})


func _flow_to(rect: Rect2, target: Vector2) -> void:
	flow.append({"rect": rect, "type": "to", "target": target})


## A fork across the hall: left of the centre line makes for `left`, right of
## it for `right`. Stored as an axis, the line's value on it, and which way
## along it is "right" — so it works in a hall facing any way.
func _flow_fork(rect: Rect2, left: Vector2, right: Vector2) -> void:
	var across := _wd(1, 0)
	var axis := 0 if absf(across.x) > 0.5 else 1
	flow.append({"rect": rect, "type": "fork", "axis": axis, "split": _w(0, 0)[axis],
		"sign": signf(across[axis]), "a": left, "b": right})


func _laser(a: Vector2, b: Vector2, floor_y: float, y0: float, y1: float, kind: String) -> void:
	lasers.append({"a": a, "b": b, "floor": floor_y, "y0": floor_y + y0, "y1": floor_y + y1,
		"kind": kind, "node": null, "cooldown": 0.0})


## A blast door in a doorway, `r` its world footprint (the wall's thickness by
## the opening's width).
func _door(r: Rect2, section: int) -> void:
	var b := _box_r(r, 0.0, DOOR_H, "door")
	b["open"] = true
	doors.append({"box": b, "node": null, "section": section, "closed": false, "t": 0.0,
		"h": DOOR_H})
	# hazard jambs and a lintel either side, the deck through the wall, and
	# the red lamp over the top
	var along := 0 if r.size.x > r.size.y else 1
	var lo := r.position[along]
	var hi := r.end[along]
	var t0 := r.position[1 - along] - 0.3
	var t1 := r.end[1 - along] + 0.3
	for at in [[lo - 0.6, lo], [hi, hi + 0.6]]:
		_cube("hazard", _rect_on(along, at[0], at[1], t0, t1), 0.0, DOOR_H + 0.6)
	for face in [[t0, r.position[1 - along]], [r.end[1 - along], t1]]:
		_cube("hazard", _rect_on(along, lo - 0.6, hi + 0.6, face[0], face[1]), DOOR_H, DOOR_H + 0.6)
		var mid := (lo + hi) * 0.5
		_cube("signal", _rect_on(along, mid - 0.5, mid + 0.5, face[0] - 0.05, face[1] + 0.05),
			DOOR_H + 0.7, DOOR_H + 1.0)
	_cube("dark", r, -0.2, 0.004)


static func _rect_on(along: int, a0: float, a1: float, t0: float, t1: float) -> Rect2:
	if along == 0:
		return _r(a0, a1, t0, t1)
	return _r(t0, t1, a0, a1)


# ---- the facility --------------------------------------------------------------
func _author() -> void:
	_hall_intake()
	_hall_machine_floor()
	_hall_foundry()
	_hall_atrium()
	_wire()
	shaft = WellShaft.new()
	shaft.author(self)
	_hub_walls()
	_hall_furnace()
	_hall_service()
	_hall_cryo()


## 1. INTAKE — the loading end. Learn the hop on the tripwire, then cross a
## floor with a sweeper and a pacer on it: wide open, but for the wagons on the
## rails and the crates in the aisle.
func _hall_intake() -> void:
	_begin_hall("INTAKE", 0, Vector2(0, 0), Vector2(0, -1), 135.0,
		[{"side": "right", "a": 116.0, "b": 126.0, "h": DOOR_H}])
	_hall_lamps(Color8(255, 200, 140))
	# the dock: rubber matting, freight waiting at the back wall
	_surface(_wr(-6, 6, 0, 12), "rubber")
	_container(7.4, 13.4, 0.4, 2.9)
	_container(-13.4, -7.4, 0.4, 2.9, 2)
	_crate(-10.4, 8.4)
	_crate(-8.8, 9.6, 1.2, 1.2)
	_stack(10.8, 7.6)
	# a tripwire wall to wall: release to hop it
	_laser(_w(-13.9, 15), _w(13.9, 15), 0.0, 0.1, 0.28, "ankle")
	# wagons on the rails, under the left gallery: the lane behind them is
	# narrow, dark, and out of everyone's sight
	_wagon(-11.6, -8.7, 20.0, 33.4)
	_wagon(-11.6, -8.7, 35.4, 48.8)
	# crates in the aisle, and the first sentry, looking back down the hall
	_crate(2.0, 25.5, 1.6, 1.2)
	_crate(5.6, 28.6, 1.4, 1.4)
	_crate(-2.0, 32.5, 1.5, 1.2)
	_stack(9.0, 23.0)
	_crate(-5.5, 39.0)
	_drum(11.8, 33.0)
	_drum(12.4, 34.0)
	_drum(11.5, 34.9)
	guards.append({"pos": _w(4.0, 45.0), "facing": _wd(0, -1), "kind": "sweep",
		"sweep": 40.0, "section": 0})
	_container(9.6, 12.4, 50.0, 56.1)
	_drum(8.6, 52.0)
	# under the crane, a pacer walking the width of the hall
	_crane(57.0, -3.0, "container")
	_crate(-2.0, 58.5)
	_crate(10.6, 66.6, 1.2, 1.2)
	_stack(-8.6, 66.5)
	guards.append({"pos": _w(-7.0, 62.5), "kind": "patrol", "section": 0,
		"route": [_w(-7.0, 62.5), _w(10.0, 62.5)], "wait": 1.6})
	# a pipe bundle to hop, then the grated trench: loud, unless you take the
	# rubber plank, or the lane under the gallery the camera is watching
	_pipe(-9.8, 5.0, 70.0, 71.0, 0.6)
	_surface(_wr(-9.8, 13.4, 73, 81), "grate")
	_surface(_wr(1.0, 3.0, 73, 81), "rubber")
	cameras.append({"pos": _w3(-12.65, 4.2, 85.5), "facing": _wd(0.35, -1), "sweep": 22.0,
		"floor": 0.0, "section": 0})
	# the container yard, a leak, the last wagon, the door
	_container(6.6, 9.1, 86.5, 92.6)
	_container(9.6, 12.1, 87.5, 93.6, 2)
	_drum(3.6, 90.5)
	_drum(4.4, 91.6)
	_drum(3.3, 92.5)
	_surface(_wr(1.5, 12.5, 97, 105), "water")
	_vb("pipe", 13.2, 13.7, 100.5, 101.1, 0.0, 6.0)
	_wagon(-11.6, -8.7, 94.0, 107.4)
	_crate(7.0, 110.0)
	_stack(10.5, 130.0)
	_crate(-4.0, 126.0)
	_crate(-6.0, 127.4, 1.2, 1.2)
	_door(_wr(14.0, 15.0, 116.0, 126.0), 0)
	_sign("INTAKE  A", 0.0, 9.0, 0.06, _wd(0, 1), Color8(255, 214, 120), 128)
	_sign("MACHINE FLOOR >>", 13.94, 8.4, 121.0, _wd(-1, 0), Color8(150, 225, 255))
	_flow_dir(_wr(-14, 14, 0, 102), _wd(0, 1))
	_flow_to(_wr(-14, 14, 102, 135), _w(14.6, 121))
	peeks.append({"rect": _wr(4, 14, 106, 132), "point": _w(30, 121)})


## 2. MACHINE FLOOR — a sentry just inside with his back to you, then the
## machine down the middle splits the hall. LEFT goes up onto the gallery: no
## guards, a waist-high laser to creep under and a camera looking back down
## the walkway — EMP it and run the two seconds it is blind. RIGHT stays on
## the floor: a pacer up the conveyor bay, a press to duck behind, gravel and a
## leak to keep off, a pipe to hop. One more sentry watches where they meet.
func _hall_machine_floor() -> void:
	_begin_hall("MACHINE FLOOR", 2, Vector2(15, -121), Vector2(1, 0), 126.0,
		[{"side": "start", "a": -5.0, "b": 5.0, "h": DOOR_H},
		{"side": "left", "a": 107.0, "b": 117.0, "h": DOOR_H}],
		[{"side": -1.0, "level": 0, "v0": 18.0, "v1": 36.0},
		{"side": -1.0, "level": 0, "v0": 72.0, "v1": 90.0}])
	_hall_lamps(Color8(170, 215, 255))
	_crate(-4.5, 6.0)
	_crate(5.5, 8.0, 1.2, 1.4)
	guards.append({"pos": _w(0.0, 13.0), "facing": _wd(0, 1), "kind": "sweep",
		"sweep": 22.0, "section": 1})

	# the high path
	_ramp(-14.0, -9.8, 18.0, 36.0, 0.0, GAL_Y, -9.8)
	_walkway(-14.0, -9.8, 36.0, 72.0, GAL_Y, -9.8)
	_ramp(-14.0, -9.8, 72.0, 90.0, GAL_Y, 0.0, -9.8)
	_surface(_wr(-14.0, -9.8, 18.0, 90.0), "grate")
	_laser(_w(-12.8, 40.0), _w(-9.8, 40.0), GAL_Y, 1.02, 1.18, "waist")
	cameras.append({"pos": _w3(-12.62, GAL_Y + 2.9, 67.5), "facing": _wd(0, -1), "sweep": 10.0,
		"floor": GAL_Y, "section": 1, "range": 10.0, "near": 2.4,
		"clip": _wr(-14.0, -9.8, 18.0, 90.0)})
	# under and beside it, the floor is full: containers stacked to the
	# gallery's edge, so the high path is a choice and not a shortcut
	for k in 6:
		var v0 := 36.0 + k * 6.0
		_container(-12.7, -9.9, v0 + 0.05, v0 + 5.95)
	for k in 9:
		var v0 := 30.0 + k * 6.0
		_container(-9.7, -7.2, v0 + 0.05, v0 + 5.95, 2)
		_container(-7.1, -4.6, v0 + 0.05, v0 + 5.95, 1 + int(_hash(v0, 3.0) < 0.5))

	_machine_island(-4.5, 4.5, 30.0, 84.0)

	# the low path: the conveyor bay
	_conveyor(6.0, 7.4, 32.0, 66.0)
	guards.append({"pos": _w(10.2, 30.0), "kind": "patrol", "section": 1,
		"route": [_w(10.2, 30.0), _w(10.2, 72.0)], "wait": 1.8})
	_press(11.4, 13.4, 35.6, 38.4)
	_press(11.4, 13.4, 53.6, 56.4)
	_surface(_wr(7.4, 12.8, 43.0, 49.0), "gravel")
	_drum(12.3, 45.5)
	_drum(12.6, 46.6)
	_pipe(7.4, 12.8, 61.5, 62.5, 0.55)
	_surface(_wr(8.0, 12.8, 66.0, 72.0), "water")
	_drum(8.2, 76.5)
	_crate(10.0, 78.0)

	# where they meet: a sentry looking back at both exits
	guards.append({"pos": _w(2.0, 96.0), "facing": _wd(0, -1), "kind": "sweep",
		"sweep": 50.0, "section": 1})
	_crate(-3.0, 90.5)
	_crate(7.5, 91.0)
	_stack(11.0, 99.5)
	_crate(-8.5, 104.0)
	_crate(10.0, 112.0)
	_container(2.0, 8.1, 122.8, 125.3, 2)
	_drum(9.4, 123.6)
	_door(_wr(-15.0, -14.0, 107.0, 117.0), 1)
	_sign("MACHINE FLOOR  B", 0.0, 9.0, 0.06, _wd(0, 1), Color8(150, 225, 255), 128)
	_sign("FOUNDRY >>", -13.94, 8.4, 112.0, _wd(1, 0), Color8(255, 160, 90))

	_flow_dir(_wr(-14, 14, -1.2, 4), _wd(0, 1))
	_flow_fork(_wr(-14, 14, 4, 18), _w(-11.4, 21.0), _w(9.5, 30.0))
	_flow_dir(_wr(-14, 14, 18, 97), _wd(0, 1))
	_flow_to(_wr(-14, 14, 97, 126), _w(-15.5, 112.0))
	peeks.append({"rect": _wr(-14, -2, 100, 124), "point": _w(-30, 112)})


## The machine: one solid block to the eye and the cone, dressed with panels,
## tanks and the pipework up to the roof.
func _machine_island(u0: float, u1: float, v0: float, v1: float) -> void:
	_hb(u0, u1, v0, v1, 6.0, "machine")
	_vb("machine", u0, u1, v0, v1, 0.0, 5.0)
	_vb("dark", u0 - 0.1, u1 + 0.1, v0 - 0.1, v1 + 0.1, 0.0, 0.5)
	_vb("machine", u0 + 0.6, u1 - 0.6, v0 + 0.6, v1 - 0.6, 5.0, 6.0)
	var k := 0
	var v := v0 + 3.0
	while v < v1 - 3.0:
		for side in [u0, u1]:
			var out := -0.05 if side == u0 else 0.05
			_vb("glow_g", side + out - 0.03, side + out + 0.03, v - 0.9, v + 0.9, 1.5, 2.3)
			_vb("dark", side + out * 2.0 - 0.05, side + out * 2.0 + 0.05, v - 1.4, v + 1.4, 2.6, 4.4)
		if k % 2 == 0:
			_cyl("tank", 0.0, v + 3.0, 1.6, 6.0, 9.0, 12)
			_cyl("dark", 0.0, v + 3.0, 1.7, 8.7, 9.1, 12)
			_vb(_struct(), -0.3, 0.3, v + 2.7, v + 3.3, 9.0, HallKit.CEIL)
		k += 1
		v += 6.0
	lights.append({"pos": _w3(u1 + 1.2, 2.0, (v0 + v1) * 0.5), "color": Color8(90, 255, 170),
		"range": 9.0, "energy": 1.0})


## 3. FOUNDRY — the deck is grating over the pits, glowing and loud. Steam
## risers stand in it like pillars. A tripwire across the middle, a pacer
## walking the width, a camera on the quiet rubber lane, a quench tank on the
## other side that is anything but quiet.
func _hall_foundry() -> void:
	_begin_hall("FOUNDRY", 1, Vector2(127, -136), Vector2(0, -1), 81.0,
		[{"side": "start", "a": -5.0, "b": 5.0, "h": DOOR_H},
		{"side": "end", "a": -5.0, "b": 5.0, "h": DOOR_H}])
	_hall_lamps(Color8(255, 160, 100))
	_surface(_wr(-9.8, 9.8, 6, 74), "grate")
	_surface(_wr(-14.0, -9.8, 4, 76), "rubber")
	_surface(_wr(9.8, 13.4, 20, 30), "water")
	_vb("glow1", 9.9, 13.3, 20.1, 29.9, -0.3, -0.25)
	for at in [Vector2(-3.0, 13.0), Vector2(4.5, 27.0), Vector2(-5.0, 44.0), Vector2(2.5, 58.0),
			Vector2(-1.5, 69.0)]:
		_vent(at.x, at.y, true)
	_laser(_w(-9.8, 20.0), _w(9.8, 20.0), 0.0, 0.1, 0.28, "ankle")
	_crane(33.0, 3.0, "crucible")
	guards.append({"pos": _w(-8.5, 37.0), "kind": "patrol", "section": 2,
		"route": [_w(-8.5, 37.0), _w(8.5, 37.0)], "wait": 1.4})
	_furnace(8.6, 13.4, 46.0, 55.0)
	_wagon(-11.6, -8.7, 56.0, 66.0, true)
	cameras.append({"pos": _w3(12.62, 4.2, 67.5), "facing": _wd(-0.55, -1), "sweep": 22.0,
		"floor": 0.0, "section": 2})
	_crate(-7.0, 74.5)
	_crate(6.5, 76.0)
	_stack(10.5, 72.0)
	_door(_wr(-5.0, 5.0, 81.0, 82.0), 2)
	_sign("FOUNDRY  C", 0.0, 9.0, 0.06, _wd(0, 1), Color8(255, 160, 90), 128)
	_sign("ATRIUM >>", 0.0, 8.4, 80.94, _wd(0, -1), Color8(120, 255, 190))
	_flow_dir(_wr(-14, 14, -1.2, 81), _wd(0, 1))
	peeks.append({"rect": _wr(-9, 9, 70, 81), "point": _w(0, 96)})


## 4. ATRIUM — the plant has grown back over it. Planters and trees for
## cover, one guard walking a loop round the feed column and one watching the
## way out. There is no door at the end: the whole end of the hall is the
## intersection's south doorway, 28 m by 19, and the run goes straight in.
func _hall_atrium() -> void:
	# the two trees have grown up through the low gallery, which is gone there
	_begin_hall("ATRIUM", 3, Vector2(127, -218), Vector2(0, -1), 36.0,
		[{"side": "start", "a": -5.0, "b": 5.0, "h": DOOR_H},
		{"side": "end", "a": -HallKit.HW, "b": HallKit.HW, "h": HallKit.CEIL}],
		[{"side": -1.0, "level": 0, "v0": 9.0, "v1": 18.0},
		{"side": 1.0, "level": 0, "v0": 18.0, "v1": 27.0}])
	_hall_lamps(Color8(200, 255, 170))
	core_pos = _w3(0.0, 0.0, 19.0)
	_hb(-3.4, 3.4, 15.6, 22.4, 12.0, "column")
	_planter(-8.5, 7.5, 2.6, 1.6)
	_planter(8.5, 9.0, 2.0, 2.0)
	_planter(-9.5, 27.0, 2.0, 2.6)
	_planter(9.0, 28.5, 2.4, 1.6)
	_planter(-3.5, 31.0, 1.8, 1.4)
	_planter(4.0, 5.0, 1.6, 1.6)
	_tree(-11.2, 13.5)
	_tree(11.2, 22.5)
	for i in 4:
		var vc := HallKit.BAY * 0.5 + i * HallKit.BAY
		_vines(-13.4, vc)
		_vines(13.4, vc)
	guards.append({"pos": _w(-7.5, 11.5), "kind": "patrol", "section": 3,
		"route": [_w(-7.5, 11.5), _w(-7.5, 27.0), _w(7.5, 27.0), _w(7.5, 11.5)], "wait": 0.6,
		"loop": true})
	guards.append({"pos": _w(0.0, 33.2), "facing": _wd(0, -1), "kind": "sweep",
		"sweep": 50.0, "section": 3})
	_sign("ATRIUM", 0.0, 9.0, 0.06, _wd(0, 1), Color8(120, 255, 190), 128)
	_flow_dir(_wr(-14, 14, -1.2, 9), _wd(0, 1))
	_flow_fork(_wr(-14, 14, 9, 16), _w(-8.0, 19.0), _w(8.0, 19.0))
	_flow_dir(_wr(-14, 14, 16, 24), _wd(0, 1))
	_flow_to(_wr(-14, 14, 24, 37), _w(0.0, 52.0))


## The intersection's walls, for collision: four sides, each cut by its
## doorway. The chamber is the Hub's own geometry; this is only what stops a
## body walking through it.
func _hub_walls() -> void:
	var c := WellShaft.CENTRE
	var h := Hub.HALF
	var d := Hub.DOOR_W
	for s in [-1.0, 1.0]:
		for span in [[-h - 1.0, -d], [d, h + 1.0]]:
			_box_r(_r(c.x + s * h, c.x + s * (h + 1.0), c.y + span[0], c.y + span[1]), 0.0, Hub.CEILING, "wall")
			_box_r(_r(c.x + span[0], c.x + span[1], c.y + s * h, c.y + s * (h + 1.0)), 0.0, Hub.CEILING, "wall")


## A hall out of the intersection, through `face`'s doorway, BRANCH_LEN long
## and open full width at both ends: the intersection behind, the next one
## ahead. Returns nothing; the caller dresses it.
func _begin_branch(name: String, face: int) -> void:
	var dir3: Vector3 = Hub.FACES[face]["dir"]
	var dir := Vector2(dir3.x, dir3.z)
	var info: Dictionary = EXITS[face]
	var open := [{"side": "start", "a": -HallKit.HW, "b": HallKit.HW, "h": HallKit.CEIL},
		{"side": "end", "a": -HallKit.HW, "b": HallKit.HW, "h": HallKit.CEIL}]
	_begin_hall(name, int(info["variant"]), WellShaft.CENTRE + dir * Hub.HALF, dir, BRANCH_LEN, open)
	_flow_dir(_wr(-14, 14, -1.2, BRANCH_LEN + 1.2), _wd(0, 1))
	sections.append({"name": name, "spawn": _w(0, 3.0), "heading": _wd(0, 1), "rect": _h["rect"],
		"face": face})


## 5. FURNACE HALL, west — the hot one. Furnaces along the walls and vents
## to hide in the steam of, a pacer across the middle, and a camera watching
## the far end.
func _hall_furnace() -> void:
	_begin_branch("FURNACE HALL", 2)
	_hall_lamps(Color8(255, 160, 100))
	_surface(_wr(-9.8, 9.8, 4, 50), "grate")
	_furnace(-13.4, -8.6, 14.0, 23.0)
	_furnace(8.6, 13.4, 30.0, 39.0)
	for at in [Vector2(-3.0, 12.0), Vector2(4.0, 25.0), Vector2(-4.5, 39.0)]:
		_vent(at.x, at.y, true)
	_wagon(5.0, 7.9, 7.0, 17.0, true)
	guards.append({"pos": _w(-8.0, 28.0), "kind": "patrol", "section": 5,
		"route": [_w(-8.0, 28.0), _w(7.0, 28.0)], "wait": 1.2})
	cameras.append({"pos": _w3(-12.62, 4.2, 47.0), "facing": _wd(0.6, -1), "sweep": 26.0,
		"floor": 0.0, "section": 5})
	_crate(-5.5, 33.5)
	_crate(3.0, 43.5)
	_stack(-9.5, 46.5)
	_crate(10.0, 48.0)
	_sign("FURNACE HALL", -13.9, 7.6, 6.0, _wd(1, 0), Color8(255, 160, 90), 96)


## 6. SERVICE HALL, north — the tidy one, which is the trouble: tripwires
## between the container stacks, a camera sweeping the aisle, and a sentry
## looking back down it from the far end.
func _hall_service() -> void:
	_begin_branch("SERVICE HALL", 0)
	_hall_lamps(Color8(255, 200, 140))
	_container(-13.4, -7.4, 6.0, 8.5, 2)
	_container(7.4, 13.4, 6.0, 8.5)
	_laser(_w(-14.0, 15.0), _w(14.0, 15.0), 0.0, 0.1, 0.28, "ankle")
	_container(-6.0, -3.5, 20.0, 32.0, 2)
	_container(3.5, 6.0, 24.0, 36.0)
	cameras.append({"pos": _w3(12.62, 4.2, 29.0), "facing": _wd(-1, 0.35), "sweep": 30.0,
		"floor": 0.0, "section": 6})
	_laser(_w(-14.0, 40.0), _w(-3.5, 40.0), 0.0, 0.1, 0.28, "ankle")
	guards.append({"pos": _w(4.0, 46.0), "facing": _wd(0, -1), "kind": "sweep", "sweep": 40.0,
		"section": 6})
	_crate(-8.0, 44.0)
	_crate(9.5, 41.0)
	_stack(-11.5, 49.0)
	_drum(11.0, 47.5)
	_sign("SERVICE HALL", -13.9, 7.6, 6.0, _wd(1, 0), Color8(255, 210, 150), 96)


## 7. CRYO HALL, east — two ways: up the ramp and along the gallery (a waist
## laser to creep under), or across the floor, where meltwater is loud
## underfoot and two pacers walk.
func _hall_cryo() -> void:
	_begin_branch("CRYO HALL", 3)
	_hall_lamps(Color8(170, 215, 255))
	_ramp(-14.0, -9.8, 6.0, 20.0, 0.0, GAL_Y, -9.8)
	_walkway(-14.0, -9.8, 20.0, 38.0, GAL_Y, -9.8)
	_ramp(-14.0, -9.8, 38.0, 50.0, GAL_Y, 0.0, -9.8)
	_surface(_wr(-14.0, -9.8, 6.0, 50.0), "grate")
	_laser(_w(-12.8, 29.0), _w(-9.8, 29.0), GAL_Y, 1.02, 1.18, "waist")
	for k in 3:
		var v0 := 20.0 + k * 6.0
		_container(-9.7, -7.2, v0 + 0.05, v0 + 5.95, 1 + k % 2)
	_surface(_wr(-6.0, 12.0, 16.0, 30.0), "water")
	guards.append({"pos": _w(-3.5, 14.0), "kind": "patrol", "section": 7,
		"route": [_w(-3.5, 14.0), _w(-3.5, 42.0)], "wait": 1.4})
	guards.append({"pos": _w(8.5, 42.0), "kind": "patrol", "section": 7,
		"route": [_w(8.5, 42.0), _w(8.5, 14.0)], "wait": 1.4})
	_crate(2.5, 10.0)
	_crate(11.0, 24.5)
	_stack(4.0, 35.0)
	_crate(-5.0, 47.0)
	_sign("CRYO HALL", 13.9, 7.6, 6.0, _wd(-1, 0), Color8(170, 220, 255), 96)


## Routes for progress and for the pursuers, and the checkpoints.
func _wire() -> void:
	_h = halls[0]
	var head := [_w(0, 1), _w(0, 102), _w(14.5, 121)]
	_h = halls[1]
	head.append(_w(0, 6))
	var fork_a := [[_w(-11.4, 20), _w(-11.4, 92)], [_w(9.5, 28), _w(9.5, 86)]]
	var mid := [_w(-6, 104), _w(-14.5, 112)]
	_h = halls[2]
	mid += [_w(0, 2), _w(0, 80)]
	_h = halls[3]
	mid.append(_w(0, 7))
	var fork_b := [[_w(-8, 13), _w(-8, 25)], [_w(8, 13), _w(8, 25)]]
	var tail := [_w(0, 37.0)]
	for a in fork_a:
		for b in fork_b:
			var line := PackedVector2Array(head + a + mid + b + tail)
			routes.append(line)
			var cum := PackedFloat32Array([0.0])
			for i in range(1, line.size()):
				cum.append(cum[i - 1] + line[i].distance_to(line[i - 1]))
			route_len.append(cum)

	for i in halls.size():
		_h = halls[i]
		sections.append({"name": _h["name"], "spawn": _w(0, 6.0 if i == 0 else 3.0),
			"heading": _wd(0, 1), "rect": _h["rect"]})


# ---- queries ----------------------------------------------------------------
## The floor under `p` for something whose feet are at `from_y`: the highest
## surface within a step of it (deck or walkway), else the highest one below
## — walking off an edge drops you, walking under a gallery does not lift you.
func floor_y(p: Vector2, from_y: float = 0.0) -> float:
	var best := -INF
	var below := -INF
	var found := _floors_at(p)
	for y in found:
		if absf(y - from_y) <= StealthTuning.STEP_UP:
			best = maxf(best, y)
		elif y < from_y:
			below = maxf(below, y)
	if best > -INF:
		return best
	return below if below > -INF else found[0]


## Every floor under `p`: the base (the deck, or the bottom of the shaft) and
## every raised zone over it.
func _floors_at(p: Vector2) -> Array:
	var base: Variant = shaft.base_at(p) if shaft != null else null
	var found := [0.0 if base == null else float(base)]
	for h in heights:
		if (h["rect"] as Rect2).has_point(p):
			var k := inverse_lerp(float(h["from"]), float(h["to"]), p[int(h["axis"])])
			found.append(lerpf(h["y0"], h["y1"], clampf(k, 0.0, 1.0)))
	return found


## The highest floor at or below `y`: what something falling from there lands on.
func floor_below(p: Vector2, y: float) -> float:
	var best := -INF
	for f in _floors_at(p):
		if f <= y + 0.02:
			best = maxf(best, f)
	return best if best > -INF else -1000.0


func in_shaft(p: Vector2) -> bool:
	return shaft != null and shaft.in_shaft(p)


## The goal under someone standing at `p`, `feet_y`, or "".
func at_goal(p: Vector2, feet_y: float) -> String:
	for g in goals:
		if absf(float(g["y"]) - feet_y) < 0.4 and (g["rect"] as Rect2).has_point(p):
			return g["name"]
	return ""


func surface_at(p: Vector2) -> String:
	var kind := "concrete"
	for s in surfaces:
		if (s["rect"] as Rect2).has_point(p):
			kind = s["kind"]
	return kind


func hall_at(p: Vector2) -> int:
	for i in halls.size():
		if (halls[i]["rect"] as Rect2).has_point(p):
			return i
	return -1


func section_at(p: Vector2) -> int:
	for i in sections.size():
		if (sections[i]["rect"] as Rect2).has_point(p):
			return i
	return -1


## Keep the chase camera inside the halls and out from under the galleries:
## it hangs at about the height of the first one, and a slab across the lens
## is the one thing that must never happen. `around` is the player, whose
## hall it falls back to when it has been carried through a wall.
func cam_clamp(at: Vector3, around: Vector2) -> Vector3:
	var p := Vector2(at.x, at.z)
	var i := hall_at(p)
	if i < 0 and in_shaft(around) and (in_shaft(p) or p.distance_to(WellShaft.CENTRE) < Hub.HALF + 4.0):
		return shaft.cam_clamp(at)
	if i < 0:
		i = hall_at(around)
	if i < 0:
		return at
	var h: Dictionary = halls[i]
	var d: Vector2 = h["dir"]
	var right := Vector2(-d.y, d.x)
	var rel := p - (h["origin"] as Vector2)
	var u := clampf(rel.dot(right), -9.3, 9.3)
	var v := clampf(rel.dot(d), 0.6, float(h["length"]) - 0.6)
	var q := (h["origin"] as Vector2) + d * v + right * u
	return Vector3(q.x, at.y, q.y)


## Does this box stand in the way of something whose feet are at `feet_y` and
## that is `height` tall? Open doors never do.
static func box_blocks(b: Dictionary, feet_y: float, height: float) -> bool:
	if b["open"] or b.get("ghost", false):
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
	if shaft != null:
		p = shaft.push(p, radius, feet_y, height)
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


## How far along a -> b (0..1) the segment first enters something big — a
## container, the machine, the column. The chase camera is pulled in to there.
## Columns and railings are left out: the camera swinging past a column is a
## flicker, being shoved in front of every one of them would be a stutter.
func camera_block(a: Vector3, b: Vector3) -> float:
	var best := 1.0
	var d := b - a
	for bx in boxes:
		if bx["open"] or not bx["see"] or bx["kind"] == "wall":
			continue
		var mn: Vector2 = bx["min"]
		var mx: Vector2 = bx["max"]
		if minf(mx.x - mn.x, mx.y - mn.y) < 1.6:
			continue
		var t0 := 0.0
		var t1 := best
		var lo := [mn.x - 0.25, float(bx["y0"]) - 0.25, mn.y - 0.25]
		var hi := [mx.x + 0.25, float(bx["y1"]) + 0.25, mx.y + 0.25]
		var o := [a.x, a.y, a.z]
		var dd := [d.x, d.y, d.z]
		var miss := false
		for k in 3:
			if absf(dd[k]) < 0.000001:
				if o[k] < lo[k] or o[k] > hi[k]:
					miss = true
					break
			else:
				var ta: float = (lo[k] - o[k]) / dd[k]
				var tb: float = (hi[k] - o[k]) / dd[k]
				t0 = maxf(t0, minf(ta, tb))
				t1 = minf(t1, maxf(ta, tb))
		if miss or t0 >= t1 or t0 <= 0.0001:
			continue
		best = t0
	return best


## The boxes that could cut a cone with its eye at `p`, nearest first, capped
## at what the shader can take.
func occluders_near(p: Vector2, reach: float, band := Vector2(-INF, INF)) -> Array:
	var found: Array = []
	for b in boxes:
		if b["open"] or not b["see"]:
			continue
		if float(b["y1"]) < band.x or float(b["y0"]) > band.y:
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
func heading_at(p: Vector2, y: float = 0.0) -> Vector2:
	for z in flow:
		if not (z["rect"] as Rect2).has_point(p):
			continue
		if y < float(z.get("y0", -INF)) or y > float(z.get("y1", INF)):
			continue
		match z["type"]:
			"dir":
				return z["dir"]
			"to":
				# a gated flow makes for its target until the zone it names
				# has been used, then for `then`
				var gate: Dictionary = z.get("gate", {})
				var t: Vector2 = z["then"] if not gate.is_empty() and gate["used"] else z["target"]
				return (t - p).normalized()
			_:
				var across := (p[int(z["axis"])] - float(z["split"])) * float(z["sign"])
				var t: Vector2 = z["a"] if across < 0.0 else z["b"]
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
	_build_mats()
	if shaft != null:
		shaft.build(self)
	for h in halls:
		var root := Node3D.new()
		root.transform = HallKit.frame(h)
		add_child(root)
		_kit.build_shell(root, h)
		_kit.build_bays(root, h)
	for id in _parts:
		var entry: Array = _parts[id]
		HallKit.commit(self, entry[0], _mat(entry[1]))
	_build_floors()
	_build_column()
	_build_hubs()
	for d in doors:
		_build_door(d)
	for l in lasers:
		_build_laser(l)
	for s in _signs:
		_build_sign(s)
	for spec in lights:
		var omni := OmniLight3D.new()
		omni.position = spec["pos"]
		omni.light_color = spec["color"]
		omni.omni_range = spec["range"]
		omni.light_energy = spec["energy"]
		omni.omni_attenuation = 1.1
		omni.shadow_enabled = false
		add_child(omni)


func _build_mats() -> void:
	var t := func(asset: String, scale: float, tint: Color, normal: bool = true) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.albedo_texture = load("res://assets/textures/%s_diff.png" % asset)
		if normal and ResourceLoader.exists("res://assets/textures/%s_nor.png" % asset):
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/%s_nor.png" % asset)
		mat.roughness = 0.85
		mat.metallic = 0.1
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(scale, scale, scale)
		return mat
	var flat := func(col: Color, unshaded: bool = false) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 1.0
		if unshaded:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		return mat
	_mats["crate"] = t.call("rusty_metal", 0.8, Color8(255, 225, 175))
	_mats["crate_b"] = t.call("blue_metal_plate", 0.9, Color8(175, 195, 220))
	_mats["cont_r"] = t.call("container_side", 0.35, Color8(225, 120, 95))
	_mats["cont_b"] = t.call("container_side", 0.35, Color8(110, 160, 215))
	_mats["cont_g"] = t.call("container_side", 0.35, Color8(130, 185, 125))
	_mats["cont_y"] = t.call("container_side", 0.35, Color8(235, 195, 100))
	_mats["wagon"] = t.call("rusty_metal", 0.5, Color8(170, 130, 105))
	_mats["dark"] = t.call("metal_plate", 0.6, Color8(80, 82, 90))
	_mats["machine"] = t.call("metal_plate", 0.4, Color8(215, 235, 245))
	_mats["tank"] = t.call("blue_metal_plate", 0.5, Color8(190, 215, 235))
	_mats["pipe"] = t.call("rusty_metal", 1.0, Color8(210, 160, 100))
	_mats["drum"] = t.call("blue_metal_plate", 0.9, Color8(150, 185, 235))
	_mats["drum_r"] = t.call("blue_metal_plate", 0.9, Color8(235, 110, 80))
	_mats["vent"] = t.call("corrugated_iron_02", 0.5, Color8(175, 175, 180), false)
	_mats["furnace"] = t.call("rusty_metal", 0.45, Color8(130, 105, 92))
	_mats["planter"] = t.call("corrugated_iron_02", 0.6, Color8(150, 175, 130), false)
	_mats["belt"] = flat.call(Color8(34, 34, 38))
	_mats["soil"] = flat.call(Color8(62, 46, 34))
	_mats["leaf"] = flat.call(Color8(62, 140, 64))
	_mats["leaf2"] = flat.call(Color8(98, 168, 78))
	_mats["trunk"] = flat.call(Color8(92, 72, 56))
	_mats["glow_g"] = flat.call(Color8(90, 255, 170), true)
	_mats["glow_c"] = flat.call(Color8(160, 220, 255), true)
	_mats["hot"] = flat.call(Color8(255, 140, 60), true)
	_mats["signal"] = flat.call(Color8(255, 60, 40), true)
	var hazard := ShaderMaterial.new()
	hazard.shader = load("res://shaders/blast_door.gdshader")
	_mats["hazard"] = hazard
	var steam := ShaderMaterial.new()
	steam.shader = load("res://shaders/light_shaft.gdshader")
	steam.set_shader_parameter("tint", Color8(230, 225, 220))
	steam.set_shader_parameter("strength", 0.22)
	_mats["steam"] = steam


func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	for prefix in ["struct", "walk", "glow"]:
		if key.begins_with(prefix):
			return _kit.mats(int(key.substr(prefix.length())))[prefix]
	push_warning("level: no material " + key)
	return _mats["dark"]


## Each surface patch laid over the deck in its own material, so the floor
## itself tells you how loud it is — on the walkways too, at their height.
func _build_floors() -> void:
	var shader: Shader = load("res://shaders/floor_patch.gdshader")
	var kinds := {"rubber": 1, "grate": 2, "gravel": 3, "water": 4}
	for s in surfaces:
		var kind: String = s["kind"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rect: Rect2 = s["rect"]
		var raised := false
		for h in heights:
			if (h["rect"] as Rect2).intersects(rect):
				raised = true
				var hh: Dictionary = h.duplicate()
				hh["rect"] = (h["rect"] as Rect2).intersection(rect)
				_sloped(st, hh, 0.012)
		if not raised:
			_flat(st, rect, 0.012)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("kind", kinds[kind])
		mat.set_shader_parameter("heat", s.get("heat", 0.15))
		mat.set_shader_parameter("grate_tex", load("res://assets/textures/metal_grate_rusty_diff.png"))
		mat.set_shader_parameter("plate_tex", load("res://assets/textures/metal_plate_diff.png"))
		HallKit.commit(self, st, mat)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_uv(Vector2(v.x, v.z))
		st.add_vertex(v)


func _flat(st: SurfaceTool, r: Rect2, y: float) -> void:
	_quad(st, Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y),
		Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))


func _sloped(st: SurfaceTool, h: Dictionary, lift: float) -> void:
	var r: Rect2 = h["rect"]
	var axis := int(h["axis"])
	var y_at := func(x: float, z: float) -> float:
		var k := clampf(inverse_lerp(float(h["from"]), float(h["to"]), x if axis == 0 else z), 0.0, 1.0)
		return lerpf(h["y0"], h["y1"], k) + lift
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	_quad(st, Vector3(x0, y_at.call(x0, z1), z1), Vector3(x1, y_at.call(x1, z1), z1),
		Vector3(x1, y_at.call(x1, z0), z0), Vector3(x0, y_at.call(x0, z0), z0))


## The atrium's feed column: light up to the roof, collared, with the mains
## running off it overhead.
func _build_column() -> void:
	var core := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.0
	mesh.bottom_radius = 3.3
	mesh.height = 12.0
	mesh.radial_segments = 18
	core.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/core.gdshader")
	core.material_override = mat
	core.position = core_pos + Vector3(0, 6.0, 0)
	add_child(core)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [0.4, 4.2, 8.4, 12.0]:
		HallKit.prism(st, core_pos + Vector3(0, y, 0), 3.6, 0.5, 18)
	for a in 4:
		var dir := Vector3(cos(a * PI * 0.5 + 0.4), 0, sin(a * PI * 0.5 + 0.4))
		var from := core_pos + dir * 2.2 + Vector3.UP * 12.2
		var to := core_pos + dir * 11.0 + Vector3.UP * (HallKit.CEIL - 0.4)
		var mid := (from + to) * 0.5
		var length := from.distance_to(to)
		var basis := Basis.looking_at((to - from).normalized(), Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
		HallKit.box(st, mid, Vector3(0.9, 0.9, length), basis)
	HallKit.commit(self, st, _mat("struct3"))
	lights.append({"pos": core_pos + Vector3(0, 6.0, 0), "color": Color8(120, 255, 200),
		"range": 18.0, "energy": 2.6})


func _build_door(d: Dictionary) -> void:
	var b: Dictionary = d["box"]
	var mn: Vector2 = b["min"]
	var mx: Vector2 = b["max"]
	var h: float = d["h"]
	var size := mx - mn
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	# a little thinner than the wall it hides in, so it never shows through it
	if size.x < size.y:
		mesh.size = Vector3(size.x * 0.6, h, size.y)
	else:
		mesh.size = Vector3(size.x, h, size.y * 0.6)
	node.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/blast_door.gdshader")
	node.material_override = mat
	node.position = Vector3((mn.x + mx.x) * 0.5, h * 1.5, (mn.y + mx.y) * 0.5)
	add_child(node)
	d["node"] = node
	_set_door_y(d, 1.0)


func _set_door_y(d: Dictionary, open_k: float) -> void:
	var node: MeshInstance3D = d["node"]
	var h: float = d["h"]
	node.position.y = h * 0.5 + open_k * (h - 0.25)
	node.visible = open_k < 0.995


func _build_laser(l: Dictionary) -> void:
	if l["kind"] == "grid":
		return                       # the shaft builds and turns its own
	var a: Vector2 = l["a"]
	var b: Vector2 = l["b"]
	var root := Node3D.new()
	add_child(root)
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := a.distance_to(b)
	mesh.size = Vector3(length, 0.04, 0.04)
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
	for end in [a, b]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.2, y - float(l["floor"]) + 0.25, 0.2)
		post.mesh = pm
		post.material_override = _mats["hazard"]
		post.position = Vector3(end.x, (y + float(l["floor"])) * 0.5 + 0.12, end.y)
		root.add_child(post)
	l["node"] = beam
	l["mat"] = mat


## Stencilled hall names and arrows: big, flat, unlit, on the walls.
func _build_sign(s: Dictionary) -> void:
	var label := Label3D.new()
	label.text = s["text"]
	label.font_size = s["size"]
	label.pixel_size = 0.0075
	label.modulate = s["color"]
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.no_depth_test = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var face: Vector2 = s["face"]
	label.position = s["pos"]
	label.rotation.y = atan2(face.x, face.y)
	add_child(label)


## The runner's intersection at the end of the atrium, exactly as the runner
## builds it, and a second one for wherever the way you take leads.
func _build_hubs() -> void:
	hub = Hub.new()
	hub.name = "Intersection"
	add_child(hub)
	hub.position = Vector3(WellShaft.CENTRE.x, 0.0, WellShaft.CENTRE.y)
	hub.roll(1, 3)
	set_exits()
	hub2 = Hub.new()
	hub2.name = "NextIntersection"
	add_child(hub2)
	hub2.visible = false


## The intersection's ways out are the halls and pipes actually behind its
## faces, not a roll of the dice.
func set_exits() -> void:
	for f in EXITS:
		hub.exit_variants[f] = EXITS[f]["variant"]


## {label, name, color} for a face of the intersection.
func exit_info(face: int) -> Dictionary:
	var info: Dictionary = EXITS[face].duplicate()
	match face:
		4:
			info["color"] = Color8(255, 210, 90)
		5:
			info["color"] = Color8(120, 255, 200)
		_:
			info["color"] = (Tuning.VARIANTS[int(info["variant"])]["lamp"] as Color).lerp(Color.WHITE, 0.35)
	return info


## A point to pin a face's tag to: high in its doorway, or in the well.
func exit_point(face: int) -> Vector3:
	var c := hub.global_position
	var dir: Vector3 = Hub.FACES[face]["dir"]
	match face:
		4:
			return c + Vector3.UP * (Hub.CEILING + 4.0)
		5:
			return c + Vector3.DOWN * 6.0
	return c + dir * (Hub.HALF + 2.0) + Vector3.UP * 9.0


## Stand the next intersection beyond `face`: at the far end of the hall
## through that doorway, on top of the pipe above, under the pipe below — and
## open only the way in. -1 (or the atrium) puts it away.
func place_next(face: int) -> void:
	next_face = face
	var c := hub.global_position
	var far := Hub.HALF * 2.0 + BRANCH_LEN
	var entry := -1
	match face:
		0:
			hub2.position = c + Vector3(0, 0, -far)
			entry = 1
		2:
			hub2.position = c + Vector3(-far, 0, 0)
			entry = 3
		3:
			hub2.position = c + Vector3(far, 0, 0)
			entry = 2
		4:
			hub2.position = c + Vector3(0, WellShaft.ROOF, 0)
			entry = 5
		5:
			hub2.position = c + Vector3(0, WellShaft.BOTTOM - Hub.CEILING, 0)
			entry = 4
	if entry < 0:
		next_face = -1
		hub2.visible = false
		return
	hub2.visible = true
	hub2.roll(entry, int(EXITS[face]["variant"]))
	for f in 4:
		hub2.set_sealed(f, f != entry)


## The intersections a run can reach right now.
func live_hubs() -> Array:
	return [hub, hub2] if hub2 != null and hub2.visible else [hub]


## The face a section's hall leaves the intersection by, or -1.
func face_of_section(index: int) -> int:
	return int(sections[index].get("face", -1)) if index >= 0 and index < sections.size() else -1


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
	if shaft != null:
		shaft.reset()


## Animate doors. A door counts as solid from the moment it starts to fall —
## it is the slam, not the landing, that seals you in.
func step(delta: float) -> bool:
	var changed := false
	if shaft != null:
		shaft.step(delta)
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
