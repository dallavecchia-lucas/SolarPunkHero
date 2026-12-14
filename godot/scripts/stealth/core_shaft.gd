class_name CoreShaft
extends RefCounted
## THE CORE SHAFT — the set-piece the halls lead to (spec §6 and §7).
##
## The runner's shaft with a floor and a roof: a 52 m pipe, 108 m tall, the
## core running up its axis, crossed by bridges and ringed with storage
## balconies. Hall D's end door opens onto a junction ledge 50 m above the
## floor and 58 m under the roof glazing.
##
## THE INTERCHANGE. The ledge is the runner's crossing: the run winds down
## into slow motion as it nears the brink, and at the railing she throws the
## runner's somersault out over the well and hangs there in bullet time,
## weightless, while you look about with the thumb — drag up and the view
## swings up the west wall onto the first hook anchor, drag down and it tips
## into the drop — then lift to go: the hook flies from the air, or the wings
## snap open. (Walking round onto the spur or the board takes that way on
## foot.) The two ways are two different places from then on:
##
##   DOWN · WINGS     glide off with the wings open. Round the
##                    rim past a Sky-Watcher on her balcony (she looks UP
##                    across the pipe, and is blind behind and under her own
##                    deck) — or onto the catwalk over her back and through
##                    its hatch, to drop on her — through a rotating laser
##                    grid, onto the bridge where a sweeper guards the vent
##                    fan's breaker (the fan's blast throws anything over the
##                    open pipe back up to the bridge until it is cut), and
##                    down to the CORE INTAKE on the floor. Every deck on the
##                    way down has an open edge to walk off, and walking off
##                    it opens the wings.
##   UP · SNAP-HOOK   a chain of hook pads, each with ONE anchor above it:
##                    stand on the pad, tap, and the line takes you up. Up the
##                    west wall, under an Overlook Sentry's balcony (she looks
##                    DOWN, and is blind to the underside of her own lip) —
##                    climb past her or pull her over the rail — across the
##                    core collar and a sweeper's bridge to the console that
##                    unlocks the crown anchor, and up to the CORE CROWN. The
##                    climb's decks are railed all round with rails too high
##                    to vault, and a hang can only go up: there is no way to
##                    fall off the climb into the descent.
##
## Authored in the shaft's own frame: a across (+x), b along (+z, back toward
## the hall), y up, with the junction at y 0 — the halls' deck. Every deck is a
## flat height zone with a slab under it that blocks sight from above and from
## below — a balcony's blind spot is nothing more than that slab — and the
## same box rules as the rest of the level. The wall and the core are circles,
## which Level.collide() hands to push().

const CENTRE := Vector2(127.0, -281.0)
const R := 26.0                  ## the wall, as in the runner's shaft
const CORE_R := 4.0
const CORE_TOP := 41.0
const BOTTOM := -50.0
const ROOF := 58.0
const DOOR_TOP := 7.0
const DOOR_HALF_ANG := 0.2       ## the doorway's half-width round the wall, radians
const THROAT_HW := 5.0
const FAN_Y := -42.0
const FAN_LIFT_H := 10.0         ## the blast reaches this far up: to just over the bridge
const GRID_Y := -26.0
const GRID_BEAMS := 8
const GRID_SPIN := 0.45          ## rad/s
const GRID_IN := 4.4
const GRID_OUT := 25.7

const SKY := 4                   ## the shaft's section index (after the four halls)
const BRINK_B := 18.0            ## the ledge's railing over the well
const CHOICE := Vector2(127.0, -263.0)  ## the interchange: the ledge's flow runs you at the brink (a 0, b 18)

var lvl: Level
var decks: Array = []            ## {name, rect, y, edges: Vector4(a0, a1, b0, b1), variant, launch}
var anchors: Array = []          ## {pos, kind, deck, out, edge, land, climb, locked, group, node}
var pads: Array = []             ## {rect, y, anchor}
var thermals: Array = []         ## {at, r, y0, y1}
var zones: Array = []            ## {rect, y, kind, used, at, lamp}
var fan := {"on": true, "spin": 1.0, "angle": 0.0, "node": null}
var grid := {"angle": 0.0, "nodes": [], "lasers": []}
var route := ""                  ## "" at the interchange until you choose, then "up" or "down"
var j0_flow := {}                ## the ledge's flow: to the choice spot, then the way you chose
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
	_junction()
	_descent()
	_ascent()
	_storage()
	_throat()
	# the core: a circle for collision (push), a box for sight — inscribed, so
	# it never hides what the round column would not
	var core := lvl._box_r(_rr(-CORE_R * 0.78, CORE_R * 0.78, -CORE_R * 0.78, CORE_R * 0.78),
		BOTTOM, CORE_TOP, "core")
	core["ghost"] = true
	lvl.sections.append({"name": "CORE SHAFT", "spawn": _p(0.0, 24.5), "heading": Vector2(0, -1),
		"rect": _rr(-R, R, -R, 26.0)})


## The interchange: the ledge through the door, where you stop and choose,
## with the hook spur to the left and the wing board to the right. Nothing
## carries you off it until you have chosen (see Infiltration._choose).
func _junction() -> void:
	_deck("J0", -5.0, 5.0, 18.0, 27.0, 0.0, [["s"], ["e", 22.0, 26.0], ["w", 22.0, 26.0]], 3)
	_deck("SPUR", -12.0, -5.0, 18.0, 22.0, 0.0, [["n"], ["s"], ["w"]], 3)
	_deck("BOARD", 5.0, 9.0, 8.0, 22.0, 0.0, [["n"], ["e"], ["w", 8.0, 18.0]], 3, "glide")
	j0_flow = {"type": "to", "target": CHOICE}
	_flow(_rr(-5.0, 5.0, 18.0, 27.0), 0.0, j0_flow)
	_flow(_rr(-12.0, -5.0, 18.0, 22.0), 0.0, {"type": "to", "target": _p(-10.75, 20.0)})
	_flow(_rr(5.0, 9.0, 8.0, 22.0), 0.0, {"type": "to", "target": _p(7.0, 4.0)})
	# the two ways, on plates along the brink's railing, read from the door:
	# up is the spur's way, on the left; down the board's, on the right
	_board_sign("UP: HOOK", -1.95, 1.62, 18.0, Vector2(0, 1), Color8(255, 210, 90), 3.4)
	_board_sign("DOWN: WINGS", 1.95, 1.62, 18.0, Vector2(0, 1), Color8(120, 255, 200), 3.4)
	lvl._signs.append({"text": "CORE SHAFT", "pos": _p3(0.0, 9.5, 25.2), "face": Vector2(0, -1),
		"color": Color8(120, 255, 190), "size": 128})
	lvl.lights.append({"pos": _p3(0.0, 4.5, 22.0), "color": Color8(255, 214, 160), "range": 16.0,
		"energy": 1.6})


## Spec §7's descent: the Sky-Watcher's balcony with the unguarded catwalk over
## the back of it, the laser grid, the sweeper's bridge with the fan breaker,
## the fan, and the floor. Every deck leads to an open edge, and every open
## edge is a take-off.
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
		"bounds": [sw1["rect"]], "section": SKY, "role": "SKY-WATCHER"})
	_crate_on(sw1, -5.6, -23.5)
	_crate_on(sw1, 5.4, -24.0, 1.2, 1.2, 2.2)
	_crate_on(c1, 4.2, -24.4)
	lvl._cube("hazard", _rr(-1.4, 1.4, -21.9, -21.5), -11.0, -10.98)
	lvl.lights.append({"pos": _p3(0.0, -14.2, -23.5), "color": Color8(255, 176, 110), "range": 14.0,
		"energy": 1.4})

	# the laser grid: eight beams from the core to the wall, turning
	for k in GRID_BEAMS:
		var l := {"a": Vector2.ZERO, "b": Vector2.ZERO, "floor": GRID_Y - 0.5, "y0": GRID_Y - 0.07,
			"y1": GRID_Y + 0.07, "kind": "grid", "node": null, "cooldown": 0.0, "spin": k}
		lvl.lasers.append(l)
		grid["lasers"].append(l)
	_place_grid()

	# the sweeper's bridge out from the core to the east balcony, where the
	# breaker is; once it is thrown, the way on is off the balcony's north end
	var b3 := _deck("B3", 4.3, 17.0, -2.5, 2.5, -34.0, [["n"], ["s"]], 1)
	var e3 := _deck("E3", 17.0, 25.6, -7.0, 7.0, -34.0,
		[["n", 17.0, 22.0], ["s", 17.0, 22.0], ["w", -7.0, -2.5], ["w", 2.5, 7.0]], 1)
	var breaker := _zone("breaker", e3, 21.6, 23.4, 1.6, 4.4, _p3(24.6, -34.0, 3.0))
	_flow(_rr(4.3, 17.0, -2.5, 2.5), -34.0, {"type": "dir", "dir": Vector2(1, 0)})
	_flow(_rr(17.0, 25.6, -7.0, 7.0), -34.0, {"type": "to", "target": _p(22.4, 3.0),
		"gate": breaker, "then": _p(23.2, 9.5)})
	lvl.guards.append({"pos": _p(7.0, 0.0), "kind": "patrol", "route": [_p(7.0, 0.0), _p(19.5, 0.0)],
		"wait": 1.6, "range": 9.0, "floor": -34.0, "bounds": [b3["rect"], e3["rect"]],
		"section": SKY, "role": "BRIDGE SWEEPER"})
	_zone("crate", e3, 19.0, 21.0, -6.4, -4.6, _p3(20.0, -34.0, -5.5))
	lvl.lights.append({"pos": _p3(21.0, -30.5, 0.0), "color": Color8(255, 150, 90), "range": 14.0,
		"energy": 1.5})

	# a thermal off a wall vent on the east side: the rim route's lift
	thermals.append({"at": _p(22.0, -8.5), "r": 3.2, "y0": -30.0, "y1": -3.0})
	lvl.lights.append({"pos": _p3(23.5, -28.0, -8.5), "color": Color8(255, 120, 50), "range": 10.0,
		"energy": 1.6})

	# the floor, and the intake hatch at the foot of the core
	lvl.goals.append({"rect": _rr(-2.6, 2.6, 4.3, 7.4), "y": BOTTOM, "name": "CORE INTAKE"})
	var floor_flow := {"type": "to", "target": _p(0.0, 5.8), "rect": _rr(-R, R, -R, R),
		"y0": BOTTOM - 1.0, "y1": BOTTOM + 1.0}
	lvl.flow.append(floor_flow)
	lvl.lights.append({"pos": _p3(0.0, BOTTOM + 3.0, 7.0), "color": Color8(110, 255, 200),
		"range": 12.0, "energy": 1.8})
	lvl.lights.append({"pos": _p3(-12.0, BOTTOM + 4.0, -8.0), "color": Color8(255, 130, 60),
		"range": 22.0, "energy": 1.6})


## Spec §7's ascent, as a chain: every hook pad has one anchor over it, and
## every anchor puts you on a deck whose flow walks you to the next pad. The
## spur pad to a quiet balcony up the west wall; its pad to the lip under the
## Overlook Sentry's balcony; hers to the core collar; across the sweeper's
## bridge to the console; the console balcony's pad to the crown gantry.
func _ascent() -> void:
	var w1 := _deck("W1", -25.6, -18.0, 3.0, 13.0, 9.0, [["e"], ["n"], ["s"]], 2)
	var w1_rail := _anchor(w1, "e", 10.2, "rail")
	_flow(_rr(-25.6, -18.0, 3.0, 13.0), 9.0, {"type": "to", "target": _p(-22.3, 4.7)})
	_crate_on(w1, -23.6, 11.2)
	lvl.lights.append({"pos": _p3(-22.0, 12.5, 8.0), "color": Color8(170, 220, 255), "range": 12.0,
		"energy": 1.3})

	var n2 := _deck("N2", -25.6, -17.5, -11.0, -1.0, 19.0, [["e"], ["n"], ["s"]], 2)
	var n2_lip := _anchor(n2, "e", -6.0, "lip")
	_flow(_rr(-25.6, -17.5, -11.0, -1.0), 19.0, {"type": "to", "target": _p(-22.6, -9.4)})
	lvl.guards.append({"pos": _p(-18.3, -6.0), "facing": Vector2(1, 0), "kind": "sweep",
		"sweep": 30.0, "pitch": -52.0, "half": 22.0, "range": 26.0, "floor": 19.0,
		"bounds": [n2["rect"]], "section": SKY, "role": "OVERLOOK SENTRY"})
	_crate_on(n2, -24.2, -3.0, 1.4, 1.2, 2.3)
	lvl.lights.append({"pos": _p3(-22.0, 22.5, -5.0), "color": Color8(170, 220, 255), "range": 12.0,
		"energy": 1.3})

	# the core collar, the sweeper's bridge east, and the console balcony
	var k2 := _deck("K2", -7.0, 7.0, -7.0, 7.0, 27.0,
		[["n"], ["s"], ["w"], ["e", -7.0, -2.5], ["e", 2.5, 7.0]], 2)
	var k2_rail := _anchor(k2, "w", -2.0, "rail")
	_flow(_rr(-7.0, -4.0, -7.0, 7.0), 27.0, {"type": "fork", "axis": 1, "split": CENTRE.y,
		"sign": 1.0, "a": _p(1.0, -5.6), "b": _p(1.0, 5.6)})
	_flow(_rr(-4.0, 4.0, 4.0, 7.0), 27.0, {"type": "to", "target": _p(5.6, 1.0)})
	_flow(_rr(-4.0, 4.0, -7.0, -4.0), 27.0, {"type": "to", "target": _p(5.6, -1.0)})
	_flow(_rr(4.0, 7.0, -7.0, 7.0), 27.0, {"type": "to", "target": _p(9.0, 0.0)})
	var b4 := _deck("B4", 7.0, 17.0, -2.5, 2.5, 27.0, [["n"], ["s"]], 2)
	_flow(_rr(7.0, 17.0, -2.5, 2.5), 27.0, {"type": "dir", "dir": Vector2(1, 0)})
	var e3u := _deck("E3U", 17.0, 25.6, -7.0, 7.0, 27.0,
		[["n"], ["s"], ["w", -7.0, -2.5], ["w", 2.5, 7.0]], 2)
	var console := _zone("console", e3u, 22.0, 23.6, -5.6, -2.4, _p3(24.4, 27.0, -4.0))
	_flow(_rr(17.0, 25.6, -7.0, 7.0), 27.0, {"type": "to", "target": _p(22.8, -4.0),
		"gate": console, "then": _p(21.4, -3.0)})
	lvl.guards.append({"pos": _p(8.0, 0.0), "kind": "patrol", "route": [_p(8.0, 0.0), _p(17.8, 0.0)],
		"wait": 1.4, "range": 9.0, "floor": 27.0, "bounds": [b4["rect"], e3u["rect"], k2["rect"]],
		"section": SKY, "role": "BRIDGE SWEEPER"})
	_zone("crate", k2, -6.4, -4.6, 4.6, 6.4, _p3(-5.5, 27.0, 5.5))
	lvl.lights.append({"pos": _p3(0.0, 31.0, 0.0), "color": Color8(120, 255, 200), "range": 16.0,
		"energy": 1.6})
	lvl.lights.append({"pos": _p3(21.0, 30.5, 0.0), "color": Color8(170, 220, 255), "range": 13.0,
		"energy": 1.3})

	# the crown: a gantry over the top of the core, its anchor locked until
	# the console
	var crown := _deck("CROWN", -10.0, 10.0, -10.0, 10.0, 43.0, [["n"], ["s"], ["w"], ["e"]], 2)
	var crown_rail := _anchor(crown, "e", 3.0, "rail", "crown")
	_flow(_rr(-10.0, 10.0, -10.0, 10.0), 43.0, {"type": "to", "target": _p(0.0, 0.0)})
	lvl.goals.append({"rect": _rr(-2.6, 2.6, -2.6, 2.6), "y": 43.0, "name": "CORE CROWN"})
	lvl.lights.append({"pos": _p3(0.0, 46.5, 0.0), "color": Color8(200, 240, 255), "range": 18.0,
		"energy": 1.8})

	# the pads, each with the one anchor it reaches
	_pad(_named("SPUR"), -12.0, -9.5, 18.2, 21.8, w1_rail)
	_pad(w1, -25.4, -19.2, 3.2, 6.2, n2_lip)
	_pad(n2, -25.2, -20.0, -10.8, -8.0, k2_rail)
	_pad(e3u, 19.4, 24.0, -6.2, 0.2, crown_rail)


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
	var u1 := _deck("U1", 18.0, 25.6, 4.0, 14.0, 13.0, [["w"], ["s"], ["n"]], 2)
	_crate_on(u1, 22.5, 9.0, 1.4, 1.2, 2.3)
	_crate_on(u1, 20.2, 12.0)
	lvl.lights.append({"pos": _p3(-22.0, -9.0, -1.0), "color": Color8(255, 170, 110), "range": 11.0,
		"energy": 1.1})


## The doorway through the shaft wall: cheeks and a lintel, so the gap
## between the hall's end wall and the curve of the pipe is closed.
func _throat() -> void:
	for s in [-1.0, 1.0]:
		var r := _rr(s * 5.0, s * 5.8, 24.6, 26.2)
		lvl._box_r(r, 0.0, DOOR_TOP, "wall")
		lvl._cube("struct3", r, 0.0, DOOR_TOP)
	lvl._cube("struct3", _rr(-5.8, 5.8, 24.6, 26.2), DOOR_TOP - 1.0, DOOR_TOP)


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
		if r > R - 3.0 or r < CORE_R + 2.0:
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


## A plate on a railing, facing `face` (toward whoever is meant to read it),
## with a hazard stripe along its foot.
func _board_sign(text: String, a: float, y: float, b: float, face: Vector2, color: Color,
		width: float) -> void:
	var f := face.normalized()
	var f3 := Vector3(f.x, 0, f.y)
	var at := _p3(a, y, b)
	var basis := Basis.looking_at(-f3, Vector3.UP)
	HallKit.box(lvl._st("dark", Vector2(at.x, at.z)), at - f3 * 0.06, Vector3(width, 0.62, 0.08), basis)
	HallKit.box(lvl._st("hazard", Vector2(at.x, at.z)), at - f3 * 0.07 + Vector3.DOWN * 0.36,
		Vector3(width, 0.1, 0.1), basis)
	lvl._signs.append({"text": text, "pos": at + f3 * 0.02, "face": f, "color": color, "size": 56})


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
		"locked": group != "", "group": group, "node": null}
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
	root.name = "CoreShaft"
	level.add_child(root)
	_build_wall(root)
	_build_core(root)
	_build_ends(root)
	_build_fan(root)
	_build_grid(root)
	_build_anchors(root)
	_build_zones(root)
	_build_thermals(root)
	_build_beacons(root)


func _build_wall(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var h := ROOF - BOTTOM
	var bands := [BOTTOM, -0.4, DOOR_TOP, ROOF]
	var c := Vector3(CENTRE.x, 0, CENTRE.y)
	for k in 3:
		var y0: float = bands[k]
		var y1: float = bands[k + 1]
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			if k == 1 and absf(angle_difference((a0 + a1) * 0.5, PI * 0.5)) < DOOR_HALF_ANG:
				continue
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


func _build_core(root: Node3D) -> void:
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = CORE_R
	cm.bottom_radius = CORE_R
	cm.height = CORE_TOP - BOTTOM
	cm.radial_segments = 24
	cm.rings = 1
	core.mesh = cm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/core.gdshader")
	core.material_override = mat
	core.position = _p3(0.0, (CORE_TOP + BOTTOM) * 0.5, 0.0)
	root.add_child(core)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [BOTTOM + 0.4, -34.0, -18.0, -0.6, 9.0, 19.0, 27.0, CORE_TOP]:
		HallKit.prism(st, _p3(0.0, y - 0.25, 0.0), CORE_R + 0.45, 0.6, 24)
	HallKit.commit(root, st, lvl._mat("struct2"))
	# the mains off the top of the core, up to the roof ring
	for k in 4:
		var ang := k * PI * 0.5 + 0.4
		var d := Vector3(cos(ang), 0, sin(ang))
		_beam("struct2", _p3(0.0, CORE_TOP, 0.0) + d * 3.0, _p3(0.0, ROOF - 3.0, 0.0) + d * (R - 1.0), 0.8)
	lvl.lights.append({"pos": _p3(0.0, -6.0, 0.0), "color": Color8(110, 255, 200), "range": 20.0,
		"energy": 1.8})


## The floor (and the intake hatch in it), and the roof glazing with the
## daylight coming down.
func _build_ends(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	HallKit.prism(st, _p3(0.0, BOTTOM - 0.15, 0.0), R, 0.3, 48)
	HallKit.commit(root, st, lvl._mat("walk1"))
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	HallKit.prism(glow, _p3(0.0, BOTTOM + 0.02, 0.0), CORE_R + 1.6, 0.04, 24)
	HallKit.commit(root, glow, lvl._mat("hot"))
	for g in lvl.goals:
		var gy: float = g["y"]
		var gr: Rect2 = g["rect"]
		var pad := SurfaceTool.new()
		pad.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := gr.get_center()
		HallKit.box(pad, Vector3(c.x, gy + 0.03, c.y), Vector3(gr.size.x, 0.06, gr.size.y))
		HallKit.commit(root, pad, lvl._mat("glow_g"))
		var label := Label3D.new()
		label.text = g["name"]
		label.font_size = 64
		label.pixel_size = 0.0075
		label.modulate = Color8(120, 255, 190)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.shaded = false
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		label.position = Vector3(c.x, gy + 3.2, c.y)
		root.add_child(label)
	# the intake door on the core's face
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(4.4, 3.6, 0.25)
	door.mesh = dm
	door.material_override = lvl._mat("glow_g")
	door.position = _p3(0.0, BOTTOM + 1.8, CORE_R + 0.05)
	root.add_child(door)

	# the roof: glazing lit from above, its ring, and three shafts of daylight
	var sky := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = R
	disc.bottom_radius = R
	disc.height = 0.2
	disc.radial_segments = 48
	sky.mesh = disc
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/furnace.gdshader")
	sky_mat.set_shader_parameter("core_color", Color8(236, 246, 255))
	sky_mat.set_shader_parameter("edge_color", Color8(70, 120, 170))
	sky_mat.set_shader_parameter("strength", 1.0)
	sky.material_override = sky_mat
	sky.position = _p3(0.0, ROOF, 0.0)
	root.add_child(sky)
	for k in 12:
		var ang := k * TAU / 12.0
		var d := Vector3(cos(ang), 0, sin(ang))
		_beam("struct2", _p3(0.0, ROOF - 0.4, 0.0) + d * (R - 0.5), _p3(0.0, ROOF - 0.4, 0.0) + d * 3.0, 0.5)
	var shaft_mat := ShaderMaterial.new()
	shaft_mat.shader = load("res://shaders/light_shaft.gdshader")
	shaft_mat.set_shader_parameter("tint", Color8(220, 236, 255))
	shaft_mat.set_shader_parameter("strength", 0.28)
	var beams := SurfaceTool.new()
	beams.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in [[Vector2(-9, 6), Vector2(-4, 2), 3.5], [Vector2(10, -8), Vector2(5, -3), 2.6],
			[Vector2(2, 14), Vector2(1, 6), 3.0]]:
		var top: Vector2 = spec[0]
		var lean: Vector2 = spec[1]
		var w: float = spec[2]
		var t0 := _p3(top.x, ROOF - 0.3, top.y)
		var b0 := _p3(top.x + lean.x * 6.0, ROOF - 46.0, top.y + lean.y * 6.0)
		for side in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
			var s: Vector3 = side * w
			var quad := [t0 - s, t0 + s, b0 + s * 1.6, b0 - s * 1.6]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			for i in [0, 1, 2, 0, 2, 3]:
				beams.set_uv(uvs[i])
				beams.add_vertex(quad[i])
	HallKit.commit(root, beams, shaft_mat)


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
		bm.size = Vector3(GRID_OUT - CORE_R - 0.8, 0.22, 3.2)
		blade.mesh = bm
		blade.material_override = blade_mat
		blade.position = Vector3(CORE_R + 0.4 + bm.size.x * 0.5, 0, 0)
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
	hm.top_radius = CORE_R + 0.9
	hm.bottom_radius = CORE_R + 0.9
	hm.height = 1.4
	hm.radial_segments = 20
	hub.mesh = hm
	hub.material_override = lvl._mat("machine")
	node.add_child(hub)
	fan["node"] = node
	# the shroud ring on the wall the blades turn inside
	for k in 32:
		var ang := k * TAU / 32.0
		var a := Vector3(cos(ang), 0, sin(ang)) * (R - 0.4)
		var b := Vector3(cos(ang + TAU / 32.0), 0, sin(ang + TAU / 32.0)) * (R - 0.4)
		_beam("struct1", _p3(0.0, FAN_Y + 1.0, 0.0) + a, _p3(0.0, FAN_Y + 1.0, 0.0) + b, 0.5)
		_beam("struct1", _p3(0.0, FAN_Y - 1.0, 0.0) + a, _p3(0.0, FAN_Y - 1.0, 0.0) + b, 0.5)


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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	HallKit.prism(st, _p3(0.0, GRID_Y, 0.0), CORE_R + 0.5, 0.5, 24)
	HallKit.commit(root, st, lvl._mat("signal"))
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
## hook flies to from the interchange's leap, a short one off every hook pad,
## and a green one falling off the end of the wing board, down the glide's
## line — up and down, readable from the door and from the hold.
func _build_beacons(root: Node3D) -> void:
	var specs := []
	var first: Vector3 = hook_anchor()["pos"]
	specs.append([Vector2(first.x, first.z), first.y - 3.0, first.y + 12.0, 1.0, Color8(255, 200, 80)])
	for i in pads.size():
		var pad: Dictionary = pads[i]
		var c: Vector2 = (pad["rect"] as Rect2).get_center()
		var y: float = pad["y"]
		specs.append([c, y + 0.05, y + 3.2, 0.7, Color8(255, 200, 80)])
	specs.append([_p(7.0, 8.6), 0.0, -22.0, 1.3, Color8(110, 255, 190)])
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
	j0_flow["target"] = CHOICE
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


## The interchange: lift on a choice and the ledge's flow takes you that way.
func choose(way: String) -> void:
	route = way
	j0_flow["target"] = _p(-8.0, 20.0) if way == "up" else _p(7.0, 20.0)


## The anchor the hook flies to from the leap: the first up the west wall,
## the one the spur's pad points at.
func hook_anchor() -> Dictionary:
	return pads[0]["anchor"]


## The wings' line out of the leap: down the east side of the core, the way
## the board points.
func glide_line(from: Vector2) -> Vector2:
	return (_p(6.5, 3.0) - from).normalized()


func zone_of(kind: String) -> Dictionary:
	for z in zones:
		if z["kind"] == kind:
			return z
	return {}


## Where to go next from here, for the HUD's marker: {at, label, way}, or
## empty. Up: the hook pad on the deck you are on, the console while the
## crown anchor is locked, then the crown. Down: the end of the board, the
## fan breaker while the fan turns, then the intake.
func objective(p: Vector2, y: float) -> Dictionary:
	var d := deck_at(p, y)
	var name: String = d.get("name", "")
	if route == "up":
		var console := zone_of("console")
		match name:
			"J0", "SPUR":
				return _mark_pad(0, "HOOK PAD")
			"W1":
				return _mark_pad(1, "HOOK PAD")
			"N2":
				return _mark_pad(2, "HOOK PAD")
			"K2", "B4", "E3U":
				if not console["used"]:
					return {"at": (console["at"] as Vector3) + Vector3.UP * 1.0, "label": "ANCHOR CONSOLE",
						"way": "up"}
				return _mark_pad(3, "HOOK PAD")
			"CROWN":
				return {"at": _p3(0.0, 43.5, 0.0), "label": "CORE CROWN", "way": "up"}
		return {}
	if route == "down":
		if name == "J0" or name == "BOARD":
			return {"at": _p3(7.0, 0.5, 8.4), "label": "JUMP", "way": "down"}
		var breaker := zone_of("breaker")
		if not breaker["used"]:
			return {"at": (breaker["at"] as Vector3) + Vector3.UP * 1.0, "label": "FAN BREAKER", "way": "down"}
		return {"at": _p3(0.0, BOTTOM + 0.5, 5.8), "label": "CORE INTAKE", "way": "down"}
	return {}


func _mark_pad(i: int, label: String) -> Dictionary:
	var pad: Dictionary = pads[i]
	var c: Vector2 = (pad["rect"] as Rect2).get_center()
	return {"at": Vector3(c.x, float(pad["y"]) + 0.3, c.y), "label": label, "way": "up"}


func use_zone(z: Dictionary) -> void:
	z["used"] = true
	_paint_zones()


# ---- queries ----------------------------------------------------------------------------
func in_shaft(p: Vector2) -> bool:
	var d := p - CENTRE
	return d.y < 26.0 and d.length() < R + 0.3


## The floor where nothing has been built: the bottom of the pipe.
func base_at(p: Vector2) -> Variant:
	return BOTTOM if in_shaft(p) else null


## The wall and the core, for something at `feet_y` that is `height` tall.
func push(p: Vector2, radius: float, feet_y: float, height: float) -> Vector2:
	var d := p - CENTRE
	var r := d.length()
	if r > R + 1.5 or r < 0.001:
		return p
	var throat := absf(d.x) < THROAT_HW and d.y > 18.0 and feet_y > -0.6 and feet_y < DOOR_TOP
	var wall := R - radius - 0.3
	if r > wall and not throat:
		p = CENTRE + d / r * wall
	if feet_y < CORE_TOP and feet_y + height > BOTTOM and r < CORE_R + radius:
		p = CENTRE + d / r * (CORE_R + radius)
	return p


## A glider is eased along the wall and round the core rather than into them:
## the closer it gets heading in, the harder it is turned onto the tangent.
func steer(p: Vector2, y: float, heading: Vector2, delta: float) -> Vector2:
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
	elif y < CORE_TOP and r < CORE_R + 6.5 and outward < 0.0:
		push_k = clampf((CORE_R + 6.5 - r) / 4.5, 0.0, 1.0) * (0.4 - outward)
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
## Only once you have chosen DOWN at the interchange: the way up never leads
## off an edge, not even off the board's.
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


## Keep a camera inside the pipe and off the core.
func cam_clamp(at: Vector3) -> Vector3:
	var d := Vector2(at.x, at.z) - CENTRE
	var r := d.length()
	if r > R - 1.0:
		d = d / r * (R - 1.0)
	elif r < CORE_R + 1.0 and at.y < CORE_TOP + 0.5 and r > 0.001:
		d = d / r * (CORE_R + 1.0)
	return Vector3(CENTRE.x + d.x, clampf(at.y, BOTTOM + 0.6, ROOF - 1.5), CENTRE.y + d.y)
