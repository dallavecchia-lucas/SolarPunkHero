class_name WellShaft
extends RefCounted
## THE WELL — the vertical half of the intersection (spec §6 and §7).
##
## The halls end at the runner's own intersection (Hub): the 60 m chamber with
## a 17 m well through its floor and its roof, four 28 m doorways, galleries
## round the walls. The well is the top of one pipe and the bottom of another,
## and both are this shaft: a 52 m pipe below the chamber's floor and another
## above its roof, each running to the next intersection.
##
## The intersection is where you choose (Infiltration, the hub flow): the run
## winds into slow motion, she throws the runner's somersault through the
## doorway and hangs weightless over the middle of the well in bullet time
## while you look around; look at a way and lift to take it. The halls go out
## through the doorways. The two ways through the well:
##
##   DOWN · WINGS     she drops into the well, the wings snap open, and she
##                    glides down the pipe: past a Sky-Watcher on her balcony
##                    (she looks UP across the pipe, and is blind behind and
##                    under her own deck) — or onto the catwalk over her back
##                    and through its hatch, to drop on her — through a
##                    rotating laser grid, onto the bridge where a sweeper
##                    guards the vent fan's breaker (the fan's blast throws
##                    anything over the open pipe back up to the bridge until
##                    it is cut), and down past the fan into the roof of the
##                    next intersection. Every deck on the way down has an open
##                    edge to walk off, and walking off it opens the wings.
##   UP · SNAP-HOOK   the hook flies from the hover up through the roof well to
##                    the first balcony, then a chain of hook pads, each with ONE
##                    anchor above it: stand on the pad, tap, and the line takes
##                    you up. Under an Overlook Sentry's balcony (she looks DOWN,
##                    and is blind to the underside of her own lip) — climb past
##                    her or pull her over the rail — onto the platform in the
##                    middle of the pipe, across a sweeper's bridge to the
##                    console that unlocks the last anchor, and up through the
##                    floor of the next intersection. The climb's decks are
##                    railed all round with rails too high to vault, and a hang
##                    can only go up: the climb never turns into a fall.
##
## Authored in the well's own frame: a across (+x), b along (+z, toward hall D),
## y up, with the chamber's floor at y 0 — the halls' deck. Every deck is a flat
## height zone with a slab under it that blocks sight from above and from below
## — a balcony's blind spot is nothing more than that slab — and the same box
## rules as the rest of the level. The pipe wall is a circle, which
## Level.collide() hands to push().

const CENTRE := Vector2(127.0, -284.0)  ## the intersection's middle: hall D runs into its south doorway
const R := 26.0                  ## the pipe wall, as in the runner's shaft
const BOTTOM := -50.0            ## the roof of the next intersection down
const HUB_TOP := Hub.CEILING     ## the chamber's roof: the pipe goes on above it
const ROOF := 100.0              ## the floor of the next intersection up
const FAN_Y := -42.0
const FAN_LIFT_H := 10.0         ## the blast reaches this far up: to just over the bridge
const FAN_HUB_R := 2.0
const GRID_Y := -26.0
const GRID_BEAMS := 8
const GRID_SPIN := 0.45          ## rad/s
const GRID_IN := 1.5
const GRID_OUT := 25.7
const SPINDLE_R := 1.1

const SKY := 4                   ## the intersection's section index (after the four halls)

var lvl: Level
var decks: Array = []            ## {name, rect, y, edges: Vector4(a0, a1, b0, b1), variant, launch}
var anchors: Array = []          ## {pos, kind, deck, out, edge, land, climb, locked, group, node, arrive}
var pads: Array = []             ## {rect, y, anchor}
var thermals: Array = []         ## {at, r, y0, y1}
var zones: Array = []            ## {rect, y, kind, used, at, lamp}
var fan := {"on": true, "spin": 1.0, "angle": 0.0, "node": null}
var grid := {"angle": 0.0, "nodes": [], "lasers": []}
var route := ""                  ## "" until a way is taken at the intersection: "up", "down", or a hall
var first_anchor: Dictionary = {}  ## where the hook flies from the hover
var _anchor_mats := {}
var _lamp_mats := {}


func _p(a: float, b: float) -> Vector2:
	return CENTRE + Vector2(a, b)


func _p3(a: float, y: float, b: float) -> Vector3:
	return Vector3(CENTRE.x + a, y, CENTRE.y + b)


func _rr(a0: float, a1: float, b0: float, b1: float) -> Rect2:
	return Rect2(CENTRE.x + minf(a0, a1), CENTRE.y + minf(b0, b1), absf(a1 - a0), absf(b1 - b0))


# ---- authoring ----------------------------------------------------------------------
func author(level: Level) -> void:
	lvl = level
	_chamber_floor()
	_descent()
	_ascent()
	_storage()
	lvl.sections.append({"name": "INTERSECTION", "spawn": _p(0.0, 0.0), "heading": Vector2(0, -1),
		"rect": _rr(-Hub.HALF, Hub.HALF, -Hub.HALF, Hub.HALF), "hover": true})


## The chamber's floor round the well, as data only (the Hub draws it): what a
## dive out to a doorway lands on. It is a floor nothing walks off — the well
## is taken from the hover, never on foot.
func _chamber_floor() -> void:
	var w := Hub.WELL_R
	var h := Hub.HALF
	for spec in [[-h, h, -h, -w], [-h, h, w, h], [-h, -w, -w, w], [w, h, -w, w]]:
		var rect := _rr(spec[0], spec[1], spec[2], spec[3])
		decks.append({"name": "HUB", "rect": rect, "y": 0.0, "edges": Vector4(spec[0], spec[1], spec[2], spec[3]),
			"variant": 3, "launch": ""})
		lvl.heights.append({"rect": rect, "y0": 0.0, "y1": 0.0, "axis": 0, "from": rect.position.x,
			"to": rect.end.x})


## Spec §7's descent: the Sky-Watcher's balcony with the unguarded catwalk over
## the back of it, the laser grid, the sweeper's bridge with the fan breaker,
## the fan, and the next intersection's roof. Every deck leads to an open edge,
## and every open edge is a take-off.
func _descent() -> void:
	# the catwalk over her back: railed all round but for a hatch over her
	# shoulders. Walk through it and you drop, wings folded, onto her.
	var c1 := _deck("C1", -6.0, 6.0, -25.3, -21.5, -11.0,
		[["n", -6.0, -1.4], ["n", 1.4, 6.0], ["e"], ["w"]], 1, "fall")
	var sw1 := _deck("SW1", -7.0, 7.0, -25.0, -16.0, -18.0,
		[["n", -7.0, -3.5], ["n", 3.5, 7.0], ["e"], ["w"]], 1)
	_flow(_rr(-6.0, 6.0, -25.3, -21.5), -11.0, {"type": "to", "target": _p(0.0, -19.5)})
	_flow(_rr(-7.0, 7.0, -25.0, -16.0), -18.0, {"type": "to", "target": _p(0.0, -13.5)})
	lvl.guards.append({"pos": _p(0.0, -17.2), "facing": Vector2(0, 1), "kind": "sweep",
		"sweep": 36.0, "pitch": 50.0, "half": 24.0, "range": 32.0, "floor": -18.0,
		"y_clip": Vector2(-INF, -0.3),     # the pipe below: never up into the chamber
		"bounds": [sw1["rect"]], "section": SKY, "role": "SKY-WATCHER"})
	_crate_on(sw1, -5.6, -23.5)
	_crate_on(sw1, 5.4, -24.0, 1.2, 1.2, 2.2)
	_crate_on(c1, 4.2, -24.4)
	lvl._cube("hazard", _rr(-1.4, 1.4, -21.9, -21.5), -11.0, -10.98)
	lvl.lights.append({"pos": _p3(0.0, -14.2, -23.5), "color": Color8(255, 176, 110), "range": 14.0,
		"energy": 1.4})

	# the laser grid: eight beams off a spindle in the middle of the pipe, turning
	for k in GRID_BEAMS:
		var l := {"a": Vector2.ZERO, "b": Vector2.ZERO, "floor": GRID_Y - 0.5, "y0": GRID_Y - 0.07,
			"y1": GRID_Y + 0.07, "kind": "grid", "node": null, "cooldown": 0.0, "spin": k}
		lvl.lasers.append(l)
		grid["lasers"].append(l)
	_place_grid()

	# the sweeper's bridge right across the pipe, west wall to the east
	# balcony, where the breaker is; once it is thrown, the way on is off the
	# balcony's north end
	var b3 := _deck("B3", -25.6, 17.0, -2.5, 2.5, -34.0, [["n"], ["s"]], 1)
	var e3 := _deck("E3", 17.0, 25.6, -7.0, 7.0, -34.0,
		[["n", 17.0, 22.0], ["s", 17.0, 22.0], ["w", -7.0, -2.5], ["w", 2.5, 7.0]], 1)
	var breaker := _zone("breaker", e3, 21.6, 23.4, 1.6, 4.4, _p3(24.6, -34.0, 3.0))
	_flow(_rr(-25.6, 17.0, -2.5, 2.5), -34.0, {"type": "dir", "dir": Vector2(1, 0)})
	_flow(_rr(17.0, 25.6, -7.0, 7.0), -34.0, {"type": "to", "target": _p(22.4, 3.0),
		"gate": breaker, "then": _p(23.2, 9.5)})
	lvl.guards.append({"pos": _p(7.0, 0.0), "kind": "patrol", "route": [_p(7.0, 0.0), _p(19.5, 0.0)],
		"wait": 1.6, "range": 9.0, "floor": -34.0, "bounds": [b3["rect"], e3["rect"]],
		"section": SKY, "role": "BRIDGE SWEEPER"})
	_zone("crate", e3, 19.0, 21.0, -6.4, -4.6, _p3(20.0, -34.0, -5.5))
	lvl.lights.append({"pos": _p3(21.0, -30.5, 0.0), "color": Color8(255, 150, 90), "range": 14.0,
		"energy": 1.5})
	lvl.lights.append({"pos": _p3(-12.0, -30.5, 0.0), "color": Color8(255, 150, 90), "range": 12.0,
		"energy": 1.1})

	# a thermal off a wall vent on the east side: the rim route's lift
	thermals.append({"at": _p(22.0, -8.5), "r": 3.2, "y0": -30.0, "y1": -3.0})
	lvl.lights.append({"pos": _p3(23.5, -28.0, -8.5), "color": Color8(255, 120, 50), "range": 10.0,
		"energy": 1.6})

	# the fire at the bottom, through the next intersection's roof
	lvl.lights.append({"pos": _p3(0.0, BOTTOM + 4.0, 0.0), "color": Color8(255, 130, 60),
		"range": 24.0, "energy": 1.6})


## Spec §7's ascent, as a chain. The hook from the hover reaches the first
## balcony up the west wall; every hook pad has one anchor over it, and every
## anchor puts you on a deck whose flow walks you to the next pad: that
## balcony's pad to the lip under the Overlook Sentry's balcony; hers to the
## platform in the middle of the pipe; across the sweeper's bridge to the
## console and back; the platform's pad up through the next intersection's floor.
func _ascent() -> void:
	var w1 := _deck("W1", -25.6, -14.0, 3.0, 13.0, 52.0, [["e"], ["n"], ["s"]], 2)
	first_anchor = _anchor(w1, "e", 6.0, "rail")
	_flow(_rr(-25.6, -14.0, 3.0, 13.0), 52.0, {"type": "to", "target": _p(-22.3, 4.7)})
	_crate_on(w1, -23.6, 11.2)
	lvl.lights.append({"pos": _p3(-21.0, 55.5, 8.0), "color": Color8(170, 220, 255), "range": 13.0,
		"energy": 1.4})

	var n2 := _deck("N2", -25.6, -17.5, -11.0, -1.0, 62.0, [["e"], ["n"], ["s"]], 2)
	var n2_lip := _anchor(n2, "e", -6.0, "lip")
	_flow(_rr(-25.6, -17.5, -11.0, -1.0), 62.0, {"type": "to", "target": _p(-22.6, -9.4)})
	lvl.guards.append({"pos": _p(-18.3, -6.0), "facing": Vector2(1, 0), "kind": "sweep",
		"sweep": 30.0, "pitch": -52.0, "half": 22.0, "range": 26.0, "floor": 62.0,
		"y_clip": Vector2(HUB_TOP + 0.3, INF),   # the pipe above: never down into the chamber
		"bounds": [n2["rect"]], "section": SKY, "role": "OVERLOOK SENTRY"})
	_crate_on(n2, -24.2, -3.0, 1.4, 1.2, 2.3)
	lvl.lights.append({"pos": _p3(-22.0, 65.5, -5.0), "color": Color8(170, 220, 255), "range": 12.0,
		"energy": 1.3})

	# the platform in the middle of the pipe, the sweeper's bridge east, and
	# the console balcony. Out to the console first; once it has unlocked the
	# last anchor, back across the bridge to the platform's pad.
	var k2 := _deck("K2", -7.0, 7.0, -7.0, 7.0, 70.0,
		[["n"], ["s"], ["w"], ["e", -7.0, -2.5], ["e", 2.5, 7.0]], 2)
	var k2_rail := _anchor(k2, "w", -2.0, "rail")
	var b4 := _deck("B4", 7.0, 17.0, -2.5, 2.5, 70.0, [["n"], ["s"]], 2)
	var e3u := _deck("E3U", 17.0, 25.6, -7.0, 7.0, 70.0,
		[["n"], ["s"], ["w", -7.0, -2.5], ["w", 2.5, 7.0]], 2)
	var console := _zone("console", e3u, 22.0, 23.6, -5.6, -2.4, _p3(24.4, 70.0, -4.0))
	_flow(_rr(-7.0, 7.0, -7.0, 7.0), 70.0, {"type": "to", "target": _p(9.5, 0.0),
		"gate": console, "then": _p(3.5, 0.0)})
	_flow(_rr(7.0, 17.0, -2.5, 2.5), 70.0, {"type": "to", "target": _p(19.0, 0.0),
		"gate": console, "then": _p(3.5, 0.0)})
	_flow(_rr(17.0, 25.6, -7.0, 7.0), 70.0, {"type": "to", "target": _p(22.8, -4.0),
		"gate": console, "then": _p(15.0, 0.0)})
	lvl.guards.append({"pos": _p(8.0, 0.0), "kind": "patrol", "route": [_p(8.0, 0.0), _p(17.8, 0.0)],
		"wait": 1.4, "range": 9.0, "floor": 70.0, "bounds": [b4["rect"], e3u["rect"], k2["rect"]],
		"section": SKY, "role": "BRIDGE SWEEPER"})
	_zone("crate", k2, -6.4, -4.6, 4.6, 6.4, _p3(-5.5, 70.0, 5.5))
	# the platform hangs off the wall on four struts
	for c: Vector2 in [Vector2(-7, -7), Vector2(7, -7), Vector2(-7, 7), Vector2(7, 7)]:
		var wall := c.normalized() * (R - 0.3)
		_beam("struct2", _p3(c.x, 69.4, c.y), _p3(wall.x, 61.0, wall.y), 0.45)
		_beam("struct2", _p3(c.x, 69.3, c.y), _p3(wall.x, 69.3, wall.y), 0.3)
	lvl.lights.append({"pos": _p3(0.0, 74.0, 0.0), "color": Color8(120, 255, 200), "range": 16.0,
		"energy": 1.6})
	lvl.lights.append({"pos": _p3(21.0, 73.5, 0.0), "color": Color8(170, 220, 255), "range": 13.0,
		"energy": 1.3})

	# the last anchor: a hoop on the rim of the next intersection's floor
	# well, locked until the console. The line runs up through the well and
	# into the chamber above: that is the arrival.
	var rim := {"name": "RIM", "rect": _rr(Hub.WELL_R, Hub.HALF, -14.0, 14.0), "y": ROOF,
		"edges": Vector4(Hub.WELL_R, Hub.HALF, -14.0, 14.0), "variant": 2, "launch": ""}
	var rim_hoop := _anchor(rim, "w", 0.0, "rail", "rim")
	rim_hoop["arrive"] = true

	# the pads, each with the one anchor it reaches
	_pad(w1, -25.4, -19.2, 3.2, 6.2, n2_lip)
	_pad(n2, -25.2, -20.0, -10.8, -8.0, k2_rail)
	_pad(k2, 2.0, 5.0, -2.0, 2.0, rim_hoop)


## Storage balconies round the wall: somewhere to set down on the way down,
## and the stacked look of the place from anywhere in it.
func _storage() -> void:
	var d1 := _deck("D1", -25.6, -19.0, -6.0, 4.0, -12.0, [["n"], ["s"]], 1)
	_flow(_rr(-25.6, -19.0, -6.0, 4.0), -12.0, {"type": "dir", "dir": Vector2(1, 0)})
	_crate_on(d1, -23.8, 2.4, 1.4, 1.2, 2.3)
	_crate_on(d1, -24.0, -4.2)
	var d2 := _deck("D2", -6.0, 6.0, 20.6, 25.4, -22.0, [["e"], ["w"]], 1)
	_flow(_rr(-6.0, 6.0, 20.6, 25.4), -22.0, {"type": "dir", "dir": Vector2(0, -1)})
	_zone("crate", d2, -1.0, 1.0, 22.6, 24.4, _p3(0.0, -22.0, 23.5))
	_crate_on(d2, -4.4, 24.0)
	var u1 := _deck("U1", 18.0, 25.6, 4.0, 14.0, 56.0, [["w"], ["s"], ["n"]], 2)
	_crate_on(u1, 22.5, 9.0, 1.4, 1.2, 2.3)
	_crate_on(u1, 20.2, 12.0)
	lvl.lights.append({"pos": _p3(-22.0, -9.0, -1.0), "color": Color8(255, 170, 110), "range": 11.0,
		"energy": 1.1})


# ---- authoring helpers ----------------------------------------------------------
## A deck: a flat height zone, the slab under it, its frame, and the railings
## named in `rails`, each [side] or [side, from, to] with side one of n s e w.
## `launch` is what stepping off its open edge does: "glide" (the wings open),
## "fall" (a drop, folded), or "" — no stepping off at all. By default the
## descent's decks (variant 1) launch a glide and nothing else launches; the
## railings of a deck that cannot launch are too high to vault.
func _deck(name: String, a0: float, a1: float, b0: float, b1: float, y: float, rails: Array,
		variant: int, launch: String = "auto") -> Dictionary:
	var rect := _rr(a0, a1, b0, b1)
	if launch == "auto":
		launch = "glide" if variant == 1 else ""
	var d := {"name": name, "rect": rect, "y": y, "edges": Vector4(a0, a1, b0, b1), "variant": variant,
		"launch": launch}
	decks.append(d)
	lvl.heights.append({"rect": rect, "y0": y, "y1": y, "axis": 0, "from": rect.position.x,
		"to": rect.end.x})
	var slab := lvl._box_r(rect, y - 0.3, y, "deck")
	slab["vault"] = false
	var walk := "walk%d" % variant
	var frame := "struct%d" % variant
	lvl._cube(walk, rect, y - 0.3, y)
	# the frame: edge beams and a spine, deep enough to read from underneath
	for e in [_rr(a0, a1, b0, b0 + 0.22), _rr(a0, a1, b1 - 0.22, b1), _rr(a0, a0 + 0.22, b0, b1),
			_rr(a1 - 0.22, a1, b0, b1)]:
		lvl._cube(frame, e, y - 0.85, y - 0.3)
	if a1 - a0 > b1 - b0:
		lvl._cube(frame, _rr(a0, a1, (b0 + b1) * 0.5 - 0.12, (b0 + b1) * 0.5 + 0.12), y - 0.85, y - 0.3)
	else:
		lvl._cube(frame, _rr((a0 + a1) * 0.5 - 0.12, (a0 + a1) * 0.5 + 0.12, b0, b1), y - 0.85, y - 0.3)
	# braces down to the wall from the open corners of a wall balcony
	for corner: Vector2 in [Vector2(a0, b0), Vector2(a1, b0), Vector2(a0, b1), Vector2(a1, b1)]:
		var r := corner.length()
		if r > R - 3.0 or r < 6.0:
			continue
		var wall := corner / r * (R - 0.2)
		var from := _p3(corner.x, y - 0.6, corner.y)
		var to := _p3(wall.x, y - 4.5, wall.y)
		if from.distance_to(to) < 12.0:
			_beam(frame, from, to, 0.22)
	for r in rails:
		_rail(d, r)
	return d


func _rail(d: Dictionary, spec: Array) -> void:
	var e: Vector4 = d["edges"]
	var y: float = d["y"]
	var side: String = spec[0]
	var along_a := side == "n" or side == "s"
	var lo: float = spec[1] if spec.size() > 1 else (e.x if along_a else e.z)
	var hi: float = spec[2] if spec.size() > 2 else (e.y if along_a else e.w)
	var at: float
	match side:
		"n":
			at = e.w - 0.1
		"s":
			at = e.z + 0.1
		"e":
			at = e.y - 0.1
		_:
			at = e.x + 0.1
	var r := _rr(lo, hi, at - 0.08, at + 0.08) if along_a else _rr(at - 0.08, at + 0.08, lo, hi)
	var box := lvl._box_r(r, y + 0.15, y + 1.15, "rail", false)
	box["vault"] = d["launch"] != ""
	var key := "struct%d" % int(d["variant"])
	lvl._cube(key, r, y + 1.02, y + 1.12)
	lvl._cube(key, r.grow(-0.03), y + 0.52, y + 0.58)
	var n := int(ceil((hi - lo) / 1.5))
	for k in n + 1:
		var t := lerpf(lo, hi, float(k) / maxf(n, 1))
		var pr := _rr(t - 0.05, t + 0.05, at - 0.05, at + 0.05) if along_a \
			else _rr(at - 0.05, at + 0.05, t - 0.05, t + 0.05)
		lvl._cube(key, pr, y, y + 1.1)


func _beam(key: String, from: Vector3, to: Vector3, w: float) -> void:
	var mid := (from + to) * 0.5
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	HallKit.box(lvl._st(key, Vector2(mid.x, mid.z)), mid, Vector3(w, w, from.distance_to(to)),
		Basis.looking_at(dir, up))


## A crate (or a stack, if tall) standing on a deck: solid and sight-blocking.
func _crate_on(d: Dictionary, a: float, b: float, w: float = 1.3, dd: float = 1.2,
		h: float = 1.15) -> void:
	var y: float = d["y"]
	var r := _rr(a - w * 0.5, a + w * 0.5, b - dd * 0.5, b + dd * 0.5)
	var box := lvl._box_r(r, y, y + h, "crate" if h < 1.3 else "stack")
	box["vault"] = h < 1.3
	lvl._cube("crate" if fposmod(a * 3.1 + b, 2.0) < 1.2 else "crate_b", r, y, y + minf(h, 1.15))
	lvl._cube("dark", r.grow(0.03), y + minf(h, 1.15) - 0.14, y + minf(h, 1.15) - 0.05)
	if h > 1.3:
		lvl._cube("crate_b", r.grow(-0.08), y + 1.15, y + h)


## A hook pad: stand on it and the hook locks onto its one anchor.
func _pad(d: Dictionary, a0: float, a1: float, b0: float, b1: float, anchor: Dictionary) -> void:
	var rect := _rr(a0, a1, b0, b1)
	pads.append({"rect": rect, "y": d["y"], "anchor": anchor})
	lvl._cube("hazard", rect, float(d["y"]), float(d["y"]) + 0.015)


func _named(name: String) -> Dictionary:
	for d in decks:
		if d["name"] == name:
			return d
	return {}


## A snap-hook anchor on a deck's edge. "rail": a hoop on the railing — zip to
## it and you mantle over onto the deck. "lip": a ring under the slab's edge —
## you hang there, under the deck, and climb up, pull down or drop from it.
func _anchor(d: Dictionary, side: String, along: float, kind: String, group: String = "") -> Dictionary:
	var e: Vector4 = d["edges"]
	var y: float = d["y"]
	var edge: Vector2
	var out: Vector2
	match side:
		"n":
			edge = Vector2(along, e.w)
			out = Vector2(0, 1)
		"s":
			edge = Vector2(along, e.z)
			out = Vector2(0, -1)
		"e":
			edge = Vector2(e.y, along)
			out = Vector2(1, 0)
		_:
			edge = Vector2(e.x, along)
			out = Vector2(-1, 0)
	var at := _p(edge.x, edge.y)
	var out3 := Vector3(out.x, 0, out.y)
	var hand: Vector3
	if kind == "rail":
		hand = Vector3(at.x, y + 1.1, at.y) - out3 * 0.1
	else:
		hand = Vector3(at.x, y - 0.38, at.y) + out3 * 0.05
	var land := at - out * 1.0
	var climb := at - out * 1.7
	var a := {"pos": hand, "kind": kind, "deck": d, "out": out, "edge": at,
		"land": Vector3(land.x, y, land.y), "climb": Vector3(climb.x, y, climb.y),
		"locked": group != "", "group": group, "node": null, "arrive": false}
	anchors.append(a)
	return a


func _zone(kind: String, d: Dictionary, a0: float, a1: float, b0: float, b1: float,
		prop: Vector3) -> Dictionary:
	var y: float = d["y"]
	var zone := {"rect": _rr(a0, a1, b0, b1), "y": y, "kind": kind, "used": false, "at": prop,
		"lamp": null}
	zones.append(zone)
	var p := Vector2(prop.x, prop.z)
	match kind:
		"breaker", "console":
			var r := Rect2(p - Vector2(0.55, 0.9), Vector2(1.1, 1.8))
			var box := lvl._box_r(r, y, y + 1.5, "machine")
			box["vault"] = false
			lvl._cube("machine", r, y, y + 1.4)
			lvl._cube("hazard", r.grow(0.03), y + 1.4, y + 1.55)
			lvl._cube("dark", r.grow(-0.15), y + 1.55, y + 1.75)
		"crate":
			var r := Rect2(p - Vector2(0.6, 0.6), Vector2(1.2, 1.2))
			var box := lvl._box_r(r, y, y + 0.9, "crate")
			box["vault"] = true
			lvl._cube("crate_b", r, y, y + 0.9)
			lvl._cube("glow_c", r.grow(0.03), y + 0.62, y + 0.72)
	return zone


## Flow on a deck: only for something standing at that height.
func _flow(rect: Rect2, y: float, entry: Dictionary) -> void:
	entry["rect"] = rect
	entry["y0"] = y - 1.0
	entry["y1"] = y + 1.5
	lvl.flow.append(entry)


func _place_grid() -> void:
	for l in grid["lasers"]:
		var ang: float = float(grid["angle"]) + int(l["spin"]) * TAU / GRID_BEAMS
		var d := Vector2(cos(ang), sin(ang))
		l["a"] = CENTRE + d * GRID_IN
		l["b"] = CENTRE + d * GRID_OUT


# ---- building -------------------------------------------------------------------------
func build(level: Level) -> void:
	var root := Node3D.new()
	root.name = "Well"
	level.add_child(root)
	_build_wall(root)
	_build_fan(root)
	_build_grid(root)
	_build_anchors(root)
	_build_zones(root)
	_build_thermals(root)
	_build_beacons(root)


## The pipe: below the chamber's floor, and again above its roof. The chamber
## itself is the Hub's own walls.
func _build_wall(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var h := ROOF - BOTTOM
	var c := Vector3(CENTRE.x, 0, CENTRE.y)
	for band in [[BOTTOM, -0.2], [HUB_TOP + 0.2, ROOF]]:
		var y0: float = band[0]
		var y1: float = band[1]
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0 := Vector3(cos(a0) * R, 0, sin(a0) * R)
			var p1 := Vector3(cos(a1) * R, 0, sin(a1) * R)
			var u0 := float(i) / n
			var u1 := float(i + 1) / n
			var v0 := (y0 - BOTTOM) / h
			var v1 := (y1 - BOTTOM) / h
			for q in [[p0, y0, u0, v0], [p1, y0, u1, v0], [p1, y1, u1, v1],
					[p0, y0, u0, v0], [p1, y1, u1, v1], [p0, y1, u0, v1]]:
				st.set_uv(Vector2(q[2], q[3]))
				st.add_vertex(c + (q[0] as Vector3) + Vector3(0, q[1], 0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/shaft.gdshader")
	mat.set_shader_parameter("v_scale", h)
	mat.set_shader_parameter("ring_gap", 9.0)
	mat.set_shader_parameter("wall_tex", load("res://assets/textures/corrugated_iron_02_diff.png"))
	mat.set_shader_parameter("circumference", TAU * R)
	mat.set_shader_parameter("bright", 0.6)
	var mi := HallKit.commit(root, st, mat)
	mi.extra_cull_margin = h


func _build_fan(root: Node3D) -> void:
	var node := Node3D.new()
	node.position = _p3(0.0, FAN_Y, 0.0)
	root.add_child(node)
	var blade_mat: Material = lvl._mat("dark")
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.y = k * PI * 0.5
		node.add_child(arm)
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(GRID_OUT - FAN_HUB_R - 0.6, 0.22, 3.2)
		blade.mesh = bm
		blade.material_override = blade_mat
		blade.position = Vector3(FAN_HUB_R + 0.3 + bm.size.x * 0.5, 0, 0)
		blade.rotation.x = deg_to_rad(16.0)
		arm.add_child(blade)
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.6, 0.26, 3.3)
		stripe.mesh = sm
		stripe.material_override = lvl._mat("hazard")
		stripe.position = Vector3(GRID_OUT - 1.4, 0, 0)
		stripe.rotation.x = deg_to_rad(16.0)
		arm.add_child(stripe)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = FAN_HUB_R
	hm.bottom_radius = FAN_HUB_R
	hm.height = 1.4
	hm.radial_segments = 16
	hub.mesh = hm
	hub.material_override = lvl._mat("machine")
	node.add_child(hub)
	fan["node"] = node
	# the shroud ring on the wall the blades turn inside, and the cross-struts
	# under it that carry the motor
	for k in 32:
		var ang := k * TAU / 32.0
		var a := Vector3(cos(ang), 0, sin(ang)) * (R - 0.4)
		var b := Vector3(cos(ang + TAU / 32.0), 0, sin(ang + TAU / 32.0)) * (R - 0.4)
		_beam("struct1", _p3(0.0, FAN_Y + 1.0, 0.0) + a, _p3(0.0, FAN_Y + 1.0, 0.0) + b, 0.5)
		_beam("struct1", _p3(0.0, FAN_Y - 1.0, 0.0) + a, _p3(0.0, FAN_Y - 1.0, 0.0) + b, 0.5)
	for k in 4:
		var ang := k * PI * 0.5 + PI * 0.25
		var d := Vector3(cos(ang), 0, sin(ang))
		_beam("struct1", _p3(0.0, FAN_Y - 1.6, 0.0) + d * (FAN_HUB_R - 0.2),
			_p3(0.0, FAN_Y - 1.6, 0.0) + d * (R - 0.3), 0.55)


func _build_grid(root: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/laser.gdshader")
	for l in grid["lasers"]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(GRID_OUT - GRID_IN, 0.07, 0.07)
		beam.mesh = bm
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(beam)
		l["node"] = beam
		l["mat"] = mat
		grid["nodes"].append(beam)
	_sync_grid()
	# the spindle the beams turn off, hung on four struts from the wall
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	HallKit.prism(st, _p3(0.0, GRID_Y, 0.0), SPINDLE_R, 0.9, 16)
	HallKit.commit(root, st, lvl._mat("signal"))
	var cage := SurfaceTool.new()
	cage.begin(Mesh.PRIMITIVE_TRIANGLES)
	HallKit.prism(cage, _p3(0.0, GRID_Y + 1.6, 0.0), SPINDLE_R * 0.7, 2.4, 12)
	HallKit.commit(root, cage, lvl._mat("machine"))
	for k in 4:
		var ang := k * PI * 0.5
		var d := Vector3(cos(ang), 0, sin(ang))
		_beam("struct1", _p3(0.0, GRID_Y + 2.6, 0.0) + d * 0.5, _p3(0.0, GRID_Y + 7.0, 0.0) + d * (R - 0.3),
			0.22)
	for k in 32:
		var ang := k * TAU / 32.0
		var a := Vector3(cos(ang), 0, sin(ang)) * (R - 0.25)
		var b := Vector3(cos(ang + TAU / 32.0), 0, sin(ang + TAU / 32.0)) * (R - 0.25)
		_beam("signal", _p3(0.0, GRID_Y, 0.0) + a, _p3(0.0, GRID_Y, 0.0) + b, 0.16)
	lvl.lights.append({"pos": _p3(0.0, GRID_Y + 1.0, -9.0), "color": Color8(255, 60, 40), "range": 12.0,
		"energy": 1.0})


func _sync_grid() -> void:
	for l in grid["lasers"]:
		var node: MeshInstance3D = l["node"]
		if node == null:
			continue
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		var mid := (a + b) * 0.5
		node.position = Vector3(mid.x, GRID_Y, mid.y)
		node.rotation.y = -atan2(b.y - a.y, b.x - a.x)


func _build_anchors(root: Node3D) -> void:
	for key in ["open", "locked"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color8(255, 214, 80) if key == "open" else Color8(255, 60, 48)
		_anchor_mats[key] = m
	for a in anchors:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.16
		tm.outer_radius = 0.26
		tm.rings = 10
		tm.ring_segments = 6
		mi.mesh = tm
		var out: Vector2 = a["out"]
		mi.position = a["pos"]
		# the hoop stands across the edge, facing out over the shaft
		mi.rotation = Vector3(PI * 0.5, atan2(out.x, out.y), 0)
		root.add_child(mi)
		a["node"] = mi
		_paint_anchor(a)


func _paint_anchor(a: Dictionary) -> void:
	var mi: MeshInstance3D = a["node"]
	if mi != null:
		mi.material_override = _anchor_mats["locked" if a["locked"] else "open"]


func _build_zones(root: Node3D) -> void:
	for key in ["red", "green"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color8(255, 60, 40) if key == "red" else Color8(90, 255, 160)
		_lamp_mats[key] = m
	for z in zones:
		if z["kind"] == "crate":
			continue
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.5, 0.35, 0.5)
		lamp.mesh = lm
		lamp.position = (z["at"] as Vector3) + Vector3.UP * 1.95
		root.add_child(lamp)
		z["lamp"] = lamp
		var label := Label3D.new()
		label.text = "FAN BREAKER" if z["kind"] == "breaker" else "ANCHOR LOCKS"
		label.font_size = 40
		label.pixel_size = 0.0075
		label.modulate = Color8(255, 210, 90)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.shaded = false
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		label.position = (z["at"] as Vector3) + Vector3.UP * 2.6
		root.add_child(label)
	_paint_zones()


func _paint_zones() -> void:
	for z in zones:
		var lamp: MeshInstance3D = z.get("lamp")
		if lamp != null:
			lamp.material_override = _lamp_mats["green" if z["used"] else "red"]


func _build_thermals(root: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/light_shaft.gdshader")
	mat.set_shader_parameter("tint", Color8(255, 150, 80))
	mat.set_shader_parameter("strength", 0.32)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in thermals:
		var at: Vector2 = t["at"]
		var r: float = t["r"]
		var y0: float = t["y0"]
		var y1: float = t["y1"]
		# the vent it rises from, on the wall below
		var d := (at - CENTRE).normalized()
		var vent := CENTRE + d * (R - 0.8)
		HallKit.box(lvl._st("hot", vent), Vector3(vent.x, y0 - 0.4, vent.y), Vector3(2.4, 0.3, 2.4))
		HallKit.box(lvl._st("struct1", vent), Vector3(vent.x, y0 - 1.0, vent.y), Vector3(2.8, 1.0, 2.8))
		for k in 3:
			var ang := k * PI / 3.0
			var s := Vector3(cos(ang), 0, sin(ang)) * r
			var b0 := Vector3(at.x, y0, at.y)
			var b1 := Vector3(at.x, y1, at.y)
			# brightest at the vent, gone by the top
			var quad := [b0 - s * 0.6, b0 + s * 0.6, b1 + s, b1 - s]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[i])
				st.add_vertex(quad[i])
	HallKit.commit(root, st, mat)


## Light standing over the way on: a tall gold column through the anchor the
## hook flies to from the hover, readable from the middle of the chamber
## through the roof well, and a short one off every hook pad.
func _build_beacons(root: Node3D) -> void:
	var specs := []
	var first: Vector3 = first_anchor["pos"]
	specs.append([Vector2(first.x, first.z), first.y - 4.0, first.y + 12.0, 1.0, Color8(255, 200, 80)])
	for i in pads.size():
		var pad: Dictionary = pads[i]
		var c: Vector2 = (pad["rect"] as Rect2).get_center()
		var y: float = pad["y"]
		specs.append([c, y + 0.05, y + 3.2, 0.7, Color8(255, 200, 80)])
	for spec in specs:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/light_shaft.gdshader")
		mat.set_shader_parameter("tint", spec[4])
		mat.set_shader_parameter("strength", 0.42)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var at: Vector2 = spec[0]
		var r: float = spec[3]
		var b0 := Vector3(at.x, spec[1], at.y)
		var b1 := Vector3(at.x, spec[2], at.y)
		for k in 3:
			var ang := k * PI / 3.0
			var sv := Vector3(cos(ang), 0, sin(ang)) * r
			var quad := [b0 - sv, b0 + sv, b1 + sv * 0.6, b1 - sv * 0.6]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[i])
				st.add_vertex(quad[i])
		HallKit.commit(root, st, mat)


# ---- live state ---------------------------------------------------------------------------
func step(delta: float) -> void:
	grid["angle"] = fposmod(float(grid["angle"]) + GRID_SPIN * delta, TAU)
	_place_grid()
	_sync_grid()
	if not fan["on"]:
		fan["spin"] = move_toward(float(fan["spin"]), 0.0, delta / 3.0)
	fan["angle"] = fposmod(float(fan["angle"]) + float(fan["spin"]) * 3.4 * delta, TAU)
	var node: Node3D = fan["node"]
	if node != null:
		node.rotation.y = fan["angle"]


func reset() -> void:
	route = ""
	fan["on"] = true
	fan["spin"] = 1.0
	for a in anchors:
		a["locked"] = a["group"] != ""
		_paint_anchor(a)
	for z in zones:
		z["used"] = false
	_paint_zones()


func cut_fan() -> void:
	fan["on"] = false


func unlock(group: String) -> void:
	for a in anchors:
		if a["group"] == group:
			a["locked"] = false
			_paint_anchor(a)


## The way taken at the intersection: "up", "down", or "" for a hall. Only the
## way down ever lets you off an edge.
func choose(way: String) -> void:
	route = way


## The anchor the hook flies to from the hover: the first balcony up the west
## wall, inside the roof well's reach.
func hook_anchor() -> Dictionary:
	return first_anchor


func zone_of(kind: String) -> Dictionary:
	for z in zones:
		if z["kind"] == kind:
			return z
	return {}


## Where to go next from here, for the HUD's marker: {at, label, way}, or
## empty. Up: the hook pad on the deck you are on, the console while the last
## anchor is locked, then the platform's pad. Down: the fan breaker while the
## fan turns, then the next intersection.
func objective(p: Vector2, y: float) -> Dictionary:
	var d := deck_at(p, y)
	var name: String = d.get("name", "")
	if route == "up":
		var console := zone_of("console")
		match name:
			"W1":
				return _mark_pad(0, "HOOK PAD")
			"N2":
				return _mark_pad(1, "HOOK PAD")
			"K2", "B4", "E3U":
				if not console["used"]:
					return {"at": (console["at"] as Vector3) + Vector3.UP * 1.0, "label": "ANCHOR CONSOLE",
						"way": "up"}
				return _mark_pad(2, "HOOK PAD")
		return {}
	if route == "down":
		var breaker := zone_of("breaker")
		if not breaker["used"]:
			return {"at": (breaker["at"] as Vector3) + Vector3.UP * 1.0, "label": "FAN BREAKER", "way": "down"}
		return {"at": _p3(0.0, BOTTOM + 0.5, 0.0), "label": "NEXT INTERSECTION", "way": "down"}
	return {}


func _mark_pad(i: int, label: String) -> Dictionary:
	var pad: Dictionary = pads[i]
	var c: Vector2 = (pad["rect"] as Rect2).get_center()
	return {"at": Vector3(c.x, float(pad["y"]) + 0.3, c.y), "label": label, "way": "up"}


func use_zone(z: Dictionary) -> void:
	z["used"] = true
	_paint_zones()


# ---- queries ----------------------------------------------------------------------------
## Inside the pipe's circle, at any height: the well, the chamber's floor round
## it and both pipes.
func in_shaft(p: Vector2) -> bool:
	return (p - CENTRE).length() < R + 0.3


## In one of the two pipes proper: under the chamber's floor or over its roof.
func in_pipe(p: Vector2, y: float) -> bool:
	return in_shaft(p) and (y < -0.5 or y > HUB_TOP + 0.5)


## The floor where nothing has been built: the bottom of the pipe.
func base_at(p: Vector2) -> Variant:
	return BOTTOM if in_shaft(p) else null


## The pipe wall, for something at `feet_y` that is `height` tall. Inside the
## chamber's height the wall is the chamber's own, which is boxes.
func push(p: Vector2, radius: float, feet_y: float, height: float) -> Vector2:
	var d := p - CENTRE
	var r := d.length()
	if r > R + 1.5 or r < 0.001:
		return p
	if feet_y > -0.3 and feet_y + height < HUB_TOP + 0.3:
		return p
	var wall := R - radius - 0.3
	if r > wall:
		p = CENTRE + d / r * wall
	return p


## A glider is eased along the wall rather than into it: the closer it gets
## heading in, the harder it is turned onto the tangent.
func steer(p: Vector2, _y: float, heading: Vector2, delta: float) -> Vector2:
	var d := p - CENTRE
	var r := d.length()
	if r < 0.01:
		return heading
	var radial := d / r
	var tangent := Vector2(-radial.y, radial.x)
	if heading.dot(tangent) < 0.0:
		tangent = -tangent
	var outward := heading.dot(radial)
	var push_k := 0.0
	if r > R - 8.0 and outward > 0.0:
		push_k = clampf((r - (R - 8.0)) / 5.0, 0.0, 1.0) * (0.4 + outward)
	if push_k <= 0.0:
		return heading
	var ang := heading.angle_to(tangent)
	var rate := 2.4 * push_k * delta
	return heading.rotated(clampf(ang, -rate, rate)).normalized()


## Lift under the wings here: the fan's blast while it turns, a thermal.
func updraft(p: Vector2, y: float) -> float:
	var lift := 0.0
	if fan_blocks(p, y):
		lift = StealthTuning.FAN_LIFT * float(fan["spin"]) + 1.6
	if thermal_at(p, y):
		lift += StealthTuning.THERMAL_LIFT
	return lift


func thermal_at(p: Vector2, y: float) -> bool:
	for t in thermals:
		if p.distance_to(t["at"]) < float(t["r"]) + 0.8 and y > float(t["y0"]) - 1.0 and y < float(t["y1"]):
			return true
	return false


## The fan's blast, over the open pipe: a deck between it and you takes it,
## so over the bridge and its balcony you can set down.
func fan_blocks(p: Vector2, y: float) -> bool:
	if float(fan["spin"]) <= 0.15 or y <= FAN_Y - 0.5 or y >= FAN_Y + FAN_LIFT_H \
			or p.distance_to(CENTRE) >= R:
		return false
	for d in decks:
		var dy: float = d["y"]
		if dy > FAN_Y and dy < y + 0.1 and (d["rect"] as Rect2).grow(0.6).has_point(p):
			return false
	return true


## What stepping off the deck at `p` does: "glide", "fall" or "" (it can't).
## Only on the way down: the climb and the chamber's floor never let you off.
func launch_from(p: Vector2, y: float) -> String:
	var d := deck_at(p, y)
	if route != "down" or d.is_empty():
		return ""
	return d["launch"]


func pad_at(p: Vector2, y: float) -> Dictionary:
	for pad in pads:
		if absf(float(pad["y"]) - y) < 0.3 and (pad["rect"] as Rect2).has_point(p):
			return pad
	return {}


func zone_at(p: Vector2, y: float) -> Dictionary:
	for z in zones:
		if not z["used"] and absf(float(z["y"]) - y) < 0.3 and (z["rect"] as Rect2).has_point(p):
			return z
	return {}


func deck_at(p: Vector2, y: float) -> Dictionary:
	for d in decks:
		if absf(float(d["y"]) - y) < 0.35 and (d["rect"] as Rect2).has_point(p):
			return d
	return {}


## The anchor the hook locks onto from feet at `p`, `feet_y`: the one over the
## pad you are standing on, unless it is still locked. As a one-entry list
## {anchor, ang, dist}, the angle seen along `ref`.
func aim_candidates(p: Vector2, feet_y: float, ref: Vector2) -> Array:
	var pad := pad_at(p, feet_y)
	if pad.is_empty():
		return []
	var a: Dictionary = pad["anchor"]
	if a["locked"]:
		return []
	var at: Vector3 = a["pos"]
	var flat := Vector2(at.x - p.x, at.z - p.y)
	return [{"anchor": a, "ang": ref.angle_to(flat), "dist": Vector3(p.x, feet_y + 1.3, p.y).distance_to(at)}]


## Keep a camera inside the pipe — or, at the chamber's height, inside the
## chamber's square.
func cam_clamp(at: Vector3) -> Vector3:
	var d := Vector2(at.x, at.z) - CENTRE
	if at.y > -0.5 and at.y < HUB_TOP - 0.5:
		var lim := Hub.HALF - 1.0
		d = Vector2(clampf(d.x, -lim, lim), clampf(d.y, -lim, lim))
	else:
		var r := d.length()
		if r > R - 1.0:
			d = d / r * (R - 1.0)
	return Vector3(CENTRE.x + d.x, clampf(at.y, BOTTOM + 0.6, ROOF - 1.5), CENTRE.y + d.y)
