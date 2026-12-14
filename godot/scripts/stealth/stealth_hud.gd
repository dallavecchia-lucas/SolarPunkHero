class_name StealthHud
extends CanvasLayer
## Everything drawn flat over the 3D view, in one _draw pass.
##
## The spec forbids on-screen buttons, so nothing here is touchable; it is all
## read-outs. Most of it is anchored to something in the world — a guard's
## head, the player's feet, the prompt on a body — and projected each frame.
## The bottom of the screen is left to the thumb.

var data := {}
var _popups: Array = []          ## {text, color, t}
var _canvas: Control
var _font: Font
var _flash := 0.0
var _clock := 0.0


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)


func push(state: Dictionary, real_dt: float) -> void:
	data = state
	_clock += real_dt
	_flash = maxf(0.0, _flash - real_dt * 2.5)
	for p in _popups:
		p["t"] += real_dt
	_popups = _popups.filter(func(p): return p["t"] < 1.6)
	_canvas.queue_redraw()


func popup(text: String, color: Color) -> void:
	for p in _popups:
		if p["text"] == text and p["t"] < 0.5:
			return
	_popups.append({"text": text, "color": color, "t": 0.0})
	if _popups.size() > 3:
		_popups.pop_front()          # the newest news wins: never a wall of text


func clear_popups() -> void:
	_popups.clear()


func flash() -> void:
	_flash = 1.0


func _text(at: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER,
		width: float = -1.0) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0.0:
		width = 180.0
		at.x -= 90.0
	_canvas.draw_string(_font, at + Vector2(1, 1), s, align, width, size, Color(0, 0, 0, col.a * 0.85))
	_canvas.draw_string(_font, at, s, align, width, size, col)


func _draw_hud() -> void:
	if data.is_empty():
		return
	var size := _canvas.get_viewport_rect().size
	var w := size.x
	var h := size.y
	var cx := w * 0.5

	# --- world-anchored read-outs first, so the frame chrome sits on top ----
	for m in data.get("markers", []):
		_marker(m, size)
	var ret: Dictionary = data.get("reticle", {})
	if not ret.is_empty():
		_reticle(ret["at"], float(ret["k"]))
	var surf: Dictionary = data.get("surface", {})
	if not surf.is_empty():
		_text(surf["at"] + Vector2(0, 14), surf["label"], 7, surf["color"])
	# the next place to make for in the shaft
	var nx: Dictionary = data.get("next", {})
	if not nx.is_empty():
		_next_marker(nx, size)
	# the snap-hook's targets: a pip on each, brackets on the marked one
	for m in data.get("aim", []):
		var at: Vector2 = m["at"]
		if m["sel"]:
			_reticle(at, 1.0)
		else:
			_canvas.draw_arc(at, 3.5, 0, TAU, 12, Color(1, 1, 1, 0.55), 1.0)

	# --- lockdown and damage: the border of the frame --------------------
	if data.get("lockdown", false):
		var a := 0.25 + 0.2 * sin(_clock * 9.0)
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(1, 0.1, 0.05, a), false, 4.0)
	if _flash > 0.0:
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(1, 0.15, 0.1, _flash * 0.5), false, 8.0)

	# --- top bar -------------------------------------------------------------
	_canvas.draw_rect(Rect2(0, 0, w, 2), Color(0, 0, 0, 0.6))
	_canvas.draw_rect(Rect2(0, 0, w * clampf(data.get("progress", 0.0), 0.0, 1.0), 2),
		Color8(90, 255, 190))
	_text(Vector2(4, 12), data.get("section", ""), 8, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 120)
	var lures: int = data.get("lures", 0)
	var regen: float = data.get("regen", 0.0)
	for i in StealthTuning.LURE_MAX:
		var c := Vector2(w - 8 - i * 9, 8)
		var filled := i < lures
		var col := Color8(120, 230, 255) if filled else Color(1, 1, 1, 0.25)
		_diamond(c, 3.5, col, filled)
		if i == lures and regen > 0.0:
			_canvas.draw_arc(c, 5.0, -PI * 0.5, -PI * 0.5 + TAU * regen, 12, Color8(120, 230, 255, 160), 1.0)
	var armor: int = data.get("armor", 0)
	for i in StealthTuning.ARMOR_MAX:
		var r := Rect2(w - 30 + i * 9, 15, 7, 3)
		_canvas.draw_rect(r, Color8(255, 210, 90) if i < armor else Color(1, 1, 1, 0.2))

	var chip: Array = data.get("chip", ["", Color.WHITE])
	if chip[0] != "":
		var blink: bool = chip.size() > 2 and chip[2]
		var col: Color = chip[1]
		if blink:
			col.a = 0.55 + 0.45 * sin(_clock * 10.0)
		_text(Vector2(cx, 26), chip[0], 8, col)
	var alt: String = data.get("alt", "")
	if alt != "":
		_text(Vector2(w - 64, 30), alt, 7, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, 60)

	# --- the shaft's interchange: the two ways -----------------------------
	var choice: Dictionary = data.get("choice", {})
	if not choice.is_empty():
		_choice(choice, size)

	# --- what the thumb does now: above the thumb's half of the screen -------
	var hint: Dictionary = data.get("hint", {})
	if not hint.is_empty():
		var col: Color = hint["color"]
		if hint["title"] != "":
			_text(Vector2(cx, h * 0.6), hint["title"], 9, col)
		var sub := col
		sub.a *= 0.75
		_text(Vector2(cx, h * 0.6 + 11), hint["sub"], 6, sub)

	# --- CQC -------------------------------------------------------------------
	var cqc: Dictionary = data.get("cqc", {})
	if not cqc.is_empty():
		_text(Vector2(cx, 50), cqc["label"], 10, StealthTuning.COL_PROMPT)
		var at: Vector2 = cqc["anchor"]
		var left: float = cqc["left"]
		if left > 0.0:
			var col := StealthTuning.COL_PROMPT.lerp(StealthTuning.COL_THREAT, 1.0 - left)
			_canvas.draw_arc(at, 30.0, -PI * 0.5, -PI * 0.5 + TAU * left, 32, col, 2.0)

	# --- popups ----------------------------------------------------------------
	# in a fight the middle of the frame belongs to the prompts: stack the
	# popups under the move label instead
	var y := 66.0 if not cqc.is_empty() else h * 0.33
	for p in _popups:
		var t: float = p["t"]
		var col: Color = p["color"]
		col.a = clampf(1.6 - t, 0.0, 1.0)
		_text(Vector2(cx, y - t * 10.0), p["text"], 9, col)
		y += 12

	# --- the thumb ------------------------------------------------------------
	var thumb: Dictionary = data.get("thumb", {})
	if not thumb.is_empty():
		var at: Vector2 = thumb["pos"]
		var creep: float = thumb["creep"]
		_canvas.draw_arc(at, 11.0, 0, TAU, 20, Color(1, 1, 1, 0.22), 1.0)
		if creep > 0.02:
			var col := Color8(150, 255, 140).lerp(Color8(255, 255, 255), 1.0 - creep)
			col.a = 0.6
			_canvas.draw_arc(at, 14.0, PI * 0.5 - creep * PI, PI * 0.5 + creep * PI, 20, col, 2.0)
		if creep > 0.85:
			_text(at + Vector2(0, -18), "CREEP", 7, Color8(150, 255, 140, 200))
		# in the air and on the line: which way the thumb is pushing
		var vert: float = thumb.get("vert", 0.0)
		if absf(vert) > 0.05:
			var col := Color8(120, 255, 200, 170)
			var tip := at + Vector2(0, vert * 18.0)
			_canvas.draw_line(at, tip, col, 2.0)
			_canvas.draw_circle(tip, 2.0, col)

	# --- full-screen states ---------------------------------------------------
	var screen: String = data.get("screen", "")
	match screen:
		"intro":
			_canvas.draw_rect(Rect2(0, h * 0.5 - 70, w, 150), Color(0, 0, 0, 0.62))
			_text(Vector2(cx, h * 0.5 - 52), "INFILTRATION", 12, Color8(90, 255, 190))
			_text(Vector2(cx, h * 0.5 - 40), "PHASE 1  ·  REACH THE CORE", 7, Color(1, 1, 1, 0.7))
			var lines := [["DRAG", "steer"], ["PULL DOWN", "creep: silent, low"],
				["RELEASE", "vault / hop"], ["TAP", "lure + EMP"],
				["GET BEHIND", "silent takedown"], ["THE SHAFT", "wings down, hook up"]]
			var ly := h * 0.5 - 20
			for l in lines:
				_text(Vector2(18, ly), l[0], 8, Color8(255, 210, 90), HORIZONTAL_ALIGNMENT_LEFT, 80)
				_text(Vector2(88, ly), l[1], 8, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 90)
				ly += 13
			var a := 0.5 + 0.5 * sin(_clock * 4.0)
			_text(Vector2(cx, h * 0.5 + 64), "TOUCH TO BEGIN", 9, Color(1, 1, 1, a))
		"captured":
			_canvas.draw_rect(Rect2(0, 0, w, h), Color(0.25, 0, 0, 0.45))
			_text(Vector2(cx, h * 0.45), "CAPTURED", 14, StealthTuning.COL_ALERT)
			_text(Vector2(cx, h * 0.45 + 16), "back to the checkpoint", 8, Color(1, 1, 1, 0.8))
		"complete":
			_canvas.draw_rect(Rect2(0, 0, w, h), Color(0, 0.05, 0.04, 0.72))
			var stats: Dictionary = data.get("stats", {})
			_text(Vector2(cx, h * 0.3), "CORE REACHED", 13, Color8(90, 255, 190))
			var goal: String = stats.get("goal", "")
			if goal != "":
				_text(Vector2(cx, h * 0.3 + 11), "VIA THE " + goal, 7, Color(1, 1, 1, 0.75))
			_text(Vector2(cx, h * 0.3 + 26), stats.get("rating", ""), 10, Color8(255, 210, 90))
			var sy := h * 0.3 + 48
			for row in stats.get("rows", []):
				_text(Vector2(24, sy), row[0], 8, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_LEFT, 90)
				_text(Vector2(w - 24 - 60, sy), row[1], 8, Color(1, 1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT, 60)
				sy += 12
			var a := 0.5 + 0.5 * sin(_clock * 4.0)
			_text(Vector2(cx, sy + 18), "TOUCH TO RUN IT AGAIN", 8, Color(1, 1, 1, a))


## The interchange: UP across the top, DOWN across the bottom, the one the
## thumb has picked lit and boxed, and what to do in between.
## The interchange's two ways, sliding in from the top and the bottom as the
## somersault opens out into the hold.
func _choice(ch: Dictionary, size: Vector2) -> void:
	var w := size.x
	var h := size.y
	var pick: int = ch["pick"]
	var f: float = ch.get("ready", 1.0)
	if f <= 0.01:
		return
	var slide := (1.0 - f) * 34.0
	_way(Rect2(8, 36 - slide, w - 16, 46), true, pick, Color8(255, 210, 90), "UP", "SNAP-HOOK",
		"CLIMB TO THE CORE CROWN", f)
	_way(Rect2(8, h * 0.74 + slide, w - 16, 46), false, pick, Color8(120, 255, 200), "DOWN", "WINGS",
		"GLIDE TO THE CORE INTAKE", f)
	var a := (0.6 + 0.4 * sin(_clock * 4.0)) * f
	var y := 96.0
	match pick:
		-1:
			_text(Vector2(w * 0.5, y), "LIFT TO GO UP", 9, Color(1, 0.83, 0.36, a))
		1:
			_text(Vector2(w * 0.5, h * 0.74 - 8.0), "LIFT TO GO DOWN", 9, Color(0.5, 1, 0.8, a))
		_:
			_text(Vector2(w * 0.5, y), "THE INTERCHANGE", 9, Color(1, 1, 1, 0.95 * f))
			_text(Vector2(w * 0.5, y + 10), "DRAG UP OR DOWN TO LOOK AND PICK", 6, Color(1, 1, 1, 0.85 * f))
			_text(Vector2(w * 0.5, y + 18), "THEN LIFT  -  OR TAP A WAY", 6, Color(1, 1, 1, 0.85 * f))


func _way(r: Rect2, up: bool, pick: int, col: Color, word: String, tool: String, line: String,
		fade: float = 1.0) -> void:
	var mine := (pick == -1) if up else (pick == 1)
	var other := pick != 0 and not mine
	var c := col
	c.a = (1.0 if mine else (0.35 if other else 0.75)) * fade
	_canvas.draw_rect(r, Color(0, 0, 0, (0.55 if mine else 0.4) * fade))
	if mine:
		var pulse := 1.0 + 0.6 * (0.5 + 0.5 * sin(_clock * 8.0))
		_canvas.draw_rect(r, c, false, pulse)
	else:
		_canvas.draw_rect(r, Color(c.r, c.g, c.b, c.a * 0.4), false, 1.0)
	# the arrow, pointing the way
	var ax := r.position.x + 18.0
	var ay := r.get_center().y
	var tip := Vector2(ax, ay - 10.0) if up else Vector2(ax, ay + 10.0)
	var base := ay + 7.0 if up else ay - 7.0
	_canvas.draw_colored_polygon(PackedVector2Array([tip, Vector2(ax - 9.0, base), Vector2(ax + 9.0, base)]), c)
	var tx := r.position.x + 36.0
	_text(Vector2(tx, r.position.y + 17), word, 14, c, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40)
	var sub := c
	sub.a *= 0.9
	_text(Vector2(tx, r.position.y + 29), tool, 8, sub, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40)
	sub.a *= 0.8
	_text(Vector2(tx, r.position.y + 39), line, 6, sub, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40)


## Where to make for next: a diamond on it with its name and how far, pinned
## to the edge of the frame (pointing at it) when it is out of view.
func _next_marker(m: Dictionary, size: Vector2) -> void:
	var at: Vector2 = m["at"]
	var col: Color = m["color"]
	var margin := 12.0
	var front: bool = m.get("front", true)
	var inside := front and at.x > margin and at.x < size.x - margin and at.y > 40 and at.y < size.y * 0.72
	var pulse := 0.65 + 0.35 * sin(_clock * 5.0)
	col.a = pulse
	if not inside:
		var c := Vector2(size.x * 0.5, size.y * 0.42)
		var d := at - c
		if not front:
			d = -d
		if d.length() < 0.01:
			return
		var k := minf((size.x * 0.5 - margin) / maxf(absf(d.x), 0.01),
			((size.y * 0.3 if d.y > 0.0 else size.y * 0.42 - 42.0)) / maxf(absf(d.y), 0.01))
		at = c + d * k
		var dir := d.normalized()
		var tip := at + dir * 7.0
		var side := Vector2(-dir.y, dir.x) * 4.5
		_canvas.draw_colored_polygon(PackedVector2Array([tip, at + side, at - side]), col)
		at -= dir * 10.0
	else:
		_diamond(at, 5.0 + 1.5 * pulse, col, false)
		_diamond(at, 2.0, col, true)
	var label: String = m["label"]
	_text(at + Vector2(0, -9), label, 7, col)
	_text(at + Vector2(0, 16), "%d M" % int(m["dist"]), 6, Color(col.r, col.g, col.b, col.a * 0.8))


func _diamond(c: Vector2, r: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r),
		c + Vector2(-r, 0)])
	if filled:
		_canvas.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		_canvas.draw_polyline(pts, col, 1.0)


## A guard's state over its head: ? amber, ! red with the radio wind-up as a
## filling ring. Off-screen ones are pinned to the edge, pointing at them.
func _marker(m: Dictionary, size: Vector2) -> void:
	var at: Vector2 = m["at"]
	var col: Color = m["color"]
	var glyph: String = m["glyph"]
	var margin := 10.0
	var inside: bool = at.x > margin and at.x < size.x - margin and at.y > 20 and at.y < size.y - margin \
		and m.get("front", true)
	if not inside:
		var c := size * 0.5
		var d := at - c
		if not m.get("front", true):
			d = -d
		if d.length() < 0.01:
			return
		var k := minf((size.x * 0.5 - margin) / maxf(absf(d.x), 0.01),
			(size.y * 0.5 - 22) / maxf(absf(d.y), 0.01))
		at = c + d * k
		var dir := d.normalized()
		var tip := at + dir * 6.0
		var side := Vector2(-dir.y, dir.x) * 4.0
		_canvas.draw_colored_polygon(PackedVector2Array([tip, at + side, at - side]), col)
		at -= dir * 8.0
	if m.has("ring"):
		var k: float = m["ring"]
		_canvas.draw_arc(at, 8.0, 0, TAU, 20, Color(0, 0, 0, 0.5), 3.0)
		_canvas.draw_arc(at, 8.0, -PI * 0.5, -PI * 0.5 + TAU * k, 20, col, 2.0)
	_text(at + Vector2(0, 4), glyph, 10, col)


## Brackets that close in on a guard you can take down.
func _reticle(at: Vector2, k: float) -> void:
	var r := lerpf(20.0, 9.0, k)
	var col := StealthTuning.COL_PROMPT
	col.a = 0.5 + 0.5 * k
	var l := 5.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := at + Vector2(sx * r, sy * r)
			_canvas.draw_line(c, c - Vector2(sx * l, 0), col, 1.0)
			_canvas.draw_line(c, c - Vector2(0, sy * l), col, 1.0)
	if k >= 0.99:
		_canvas.draw_circle(at, 1.5, col)
