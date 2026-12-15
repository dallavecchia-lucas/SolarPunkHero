class_name Thumb
extends Node
## The whole control scheme: one thumb, no buttons.
##
## A single touch is read four ways, and which one it is depends only on how
## the thumb moves:
##
##   drag left/right  steering, as a slider — the character moves laterally by
##                    however far the thumb does; held at a screen edge, it
##                    keeps drifting that way
##   drag down        the stance. Distance below where the thumb landed is the
##                    creep, 0..1. The anchor follows the thumb UP, so pushing
##                    forward always restores the jog immediately.
##   quick tap        short and still: throw the lure
##   release          lifting after a hold. Buffered RELEASE_BUFFER seconds so
##                    re-gripping is not a vault; then `released` fires.
##
## In the air and on the line the same drag down / push up is read as a signed
## `vert` instead, measured from where the thumb was when the mode began: down
## flares the wings or brakes the reel, up dives or climbs.
##
## In CQC the same touch is read as swipes and taps on targets instead, from a
## short history of where the thumb has been.
##
## Only the first finger down is tracked. Everything is timed on `clock`, which
## the owner advances in REAL seconds — bullet-time slows the world to 15%, and
## a 120 ms re-grip window must not become 800 ms with it.

signal tapped(pos: Vector2)
signal released
signal swiped(vec: Vector2, from: Vector2, to: Vector2)
signal touched(pos: Vector2)

var clock := 0.0
var down := false
var pos := Vector2.ZERO
var creep := 0.0
var combat := false             ## read swipes instead of steering
var enabled := true
var vert := 0.0                 ## -1 pushed up .. +1 pulled down, from _ref_y
var edge_drift := true          ## a thumb parked at a screen edge keeps steering

var _index := -1
var _anchor_y := 0.0
var _ref_y := 0.0
var _down_at := 0.0
var _down_pos := Vector2.ZERO
var _travel := 0.0
var _steer_px := 0.0
var _look_px := Vector2.ZERO    ## both axes of drag since take_look(): the hover's free-look
var _release_at := -1.0
var _history: Array = []        ## [time, position] pairs, newest last


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _index != -1:
				return              # one thumb: a second finger is ignored
			_press(t.index, t.position)
		elif t.index == _index:
			_lift(t.position)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _index:
			_drag(d.position, d.relative)


func _press(index: int, at: Vector2) -> void:
	_index = index
	down = true
	pos = at
	_anchor_y = at.y
	_ref_y = at.y
	vert = 0.0
	_down_at = clock
	_down_pos = at
	_travel = 0.0
	creep = 0.0
	_release_at = -1.0           # a re-grip inside the buffer cancels the vault
	_history = [[clock, at]]
	touched.emit(at)


func _drag(at: Vector2, relative: Vector2) -> void:
	pos = at
	_travel = maxf(_travel, at.distance_to(_down_pos))
	if not combat:
		_steer_px += relative.x
		_look_px += relative
		_anchor_y = minf(_anchor_y, at.y)
		creep = clampf((at.y - _anchor_y) / StealthTuning.CREEP_RANGE_PX, 0.0, 1.0)
		vert = clampf((at.y - _ref_y) / StealthTuning.VERT_RANGE_PX, -1.0, 1.0)
	_history.append([clock, at])
	_read_swipe()


func _lift(at: Vector2) -> void:
	_index = -1
	down = false
	pos = at
	creep = 0.0
	vert = 0.0
	var quick := clock - _down_at <= StealthTuning.TAP_MAX_TIME \
		and _travel <= StealthTuning.TAP_MAX_MOVE_PX
	_history.clear()
	if combat:
		return
	if quick:
		tapped.emit(at)
	else:
		_release_at = clock + StealthTuning.RELEASE_BUFFER


## A swipe is any stretch of the recent history that covers SWIPE_MIN_PX —
## measured back from now, so a slow drift before the flick does not count
## against it. One swipe consumes the history, so it cannot fire twice.
func _read_swipe() -> void:
	while _history.size() > 1 and clock - float(_history[0][0]) > StealthTuning.SWIPE_WINDOW:
		_history.pop_front()
	if not combat or _history.size() < 2:
		return
	var from: Vector2 = _history[0][1]
	var vec := pos - from
	if vec.length() >= StealthTuning.SWIPE_MIN_PX:
		swiped.emit(vec, from, pos)
		_history = [[clock, pos]]


## Advance the real-time clock. Fires a buffered release once its window has
## passed without the thumb coming back, and keeps a thumb that has been slid
## to the edge of the screen steering that way.
func tick(real_dt: float) -> void:
	clock += real_dt
	if down and not combat and edge_drift:
		var width := get_viewport().get_visible_rect().size.x
		var drift := StealthTuning.EDGE_DRIFT / StealthTuning.STEER_M_PER_PX * real_dt
		# only a thumb that travelled there: one that landed on the edge is not
		# asking to go anywhere yet
		if pos.x < StealthTuning.EDGE_PX and _down_pos.x - pos.x > 8.0:
			_steer_px -= drift
		elif pos.x > width - StealthTuning.EDGE_PX and pos.x - _down_pos.x > 8.0:
			_steer_px += drift
	if _release_at >= 0.0 and clock >= _release_at:
		_release_at = -1.0
		if not down and not combat:
			released.emit()


## The last touch never moved far from where it landed: a press, not a drag.
func was_still() -> bool:
	return _travel <= StealthTuning.TAP_MAX_MOVE_PX


## Lateral drag since the last call, in base pixels.
func take_steer() -> float:
	var s := _steer_px
	_steer_px = 0.0
	return s


## Drag since the last call, both ways, in base pixels: the free-look over
## the intersection's well reads the thumb as a pointer.
func take_look() -> Vector2:
	var l := _look_px
	_look_px = Vector2.ZERO
	return l


## Make wherever the thumb is now the neutral point for `vert` — called when
## the body changes mode, so a thumb that was pulled down to creep up to an
## edge is not read as a flare the instant the wings open.
func recentre() -> void:
	_ref_y = pos.y
	_anchor_y = pos.y
	vert = 0.0
	creep = 0.0


func set_combat(on: bool) -> void:
	combat = on
	_release_at = -1.0
	_steer_px = 0.0
	_look_px = Vector2.ZERO
	_history = [[clock, pos]] if down else []
	creep = 0.0
	vert = 0.0
	_ref_y = pos.y
	# coming out of a fight with the thumb still down: that is where the
	# stance is measured from now, not wherever it first landed
	_anchor_y = pos.y


func reset() -> void:
	_index = -1
	down = false
	creep = 0.0
	vert = 0.0
	_steer_px = 0.0
	_look_px = Vector2.ZERO
	_release_at = -1.0
	_history.clear()
