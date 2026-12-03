class_name Hud
extends CanvasLayer
## Distance, mode chip and the intersection countdown — the canvas build's DOM
## overlay, rebuilt as Control nodes. No score: hallways have nothing to score.

var _dist: Label
var _chip: Label
var _timer: Label
var _hint: Label
var _alarm: Label
var _bar_bg: ColorRect
var _bar_fill: ColorRect


func _ready() -> void:
	_dist = _make_label(Vector2(6, 4), HORIZONTAL_ALIGNMENT_LEFT, 8)
	_chip = _make_label(Vector2(0, 4), HORIZONTAL_ALIGNMENT_CENTER, 8)
	_timer = _make_label(Vector2(0, 46), HORIZONTAL_ALIGNMENT_CENTER, 16)
	_hint = _make_label(Vector2(0, 150), HORIZONTAL_ALIGNMENT_CENTER, 8)
	_alarm = _make_label(Vector2(0, 118), HORIZONTAL_ALIGNMENT_CENTER, 10)
	for l in [_chip, _timer, _hint, _alarm]:
		l.anchor_right = 1.0
		l.offset_right = 0.0

	# detection meter: the only HUD element the stealth needs, so it sits where
	# the eye already is — just under the runner
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0, 0, 0, 0.55)
	_bar_bg.position = Vector2(110, 132)
	_bar_bg.size = Vector2(100, 4)
	add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.position = Vector2(111, 133)
	_bar_fill.size = Vector2(0, 2)
	add_child(_bar_fill)


func _make_label(pos: Vector2, align: int, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 1)
	add_child(l)
	return l


func update(distance: float, mode: String, variant_name: String,
		hub_timer: float, locked_label: String, detection: float = 0.0) -> void:
	_dist.text = "%d m" % int(distance)
	_chip.text = "%s · %s" % [mode, variant_name]
	_chip.add_theme_color_override("font_color", Tuning.MODE_COL.get(mode, Color.WHITE))

	var seen := detection > 0.01
	_bar_bg.visible = seen
	_bar_fill.visible = seen
	if seen:
		_bar_fill.size.x = 98.0 * clampf(detection, 0.0, 1.0)
		_bar_fill.color = Color8(255, 210, 74).lerp(Color8(255, 70, 60), detection)
	_alarm.visible = detection >= 1.0
	_alarm.text = "SPOTTED"
	_alarm.add_theme_color_override("font_color", Color8(255, 70, 60))

	var in_hub := mode == "HUB"
	_timer.visible = in_hub
	_hint.visible = in_hub
	if in_hub:
		_timer.text = str(maxi(1, ceili(hub_timer)))
		_hint.text = locked_label if locked_label != "" \
			else "Look around · Space to grapple"
