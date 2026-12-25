class_name TouchJoystick
extends Control

## Responsive translucent mobile virtual joystick with multi-touch index tracking.

signal value_changed(vec: Vector2)

var output: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _knob_offset: Vector2 = Vector2.ZERO
var _max_radius: float = 52.0

# Themeable colors (main.gd swaps these with the HUD theme)
var ring_fill: Color = Color(0.08, 0.08, 0.11, 0.36)
var ring_line: Color = Color(0.95, 0.72, 0.34, 0.45)
var ring_inner: Color = Color(1.0, 0.85, 0.58, 0.18)
var knob_fill: Color = Color(0.98, 0.74, 0.34, 0.78)
var knob_edge: Color = Color(1.0, 0.94, 0.82, 0.85)


func apply_colors(fill: Color, line: Color, inner: Color, knob: Color, edge: Color) -> void:
	ring_fill = fill
	ring_line = line
	ring_inner = inner
	knob_fill = knob
	knob_edge = edge
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(140, 140)
	_max_radius = minf(size.x, size.y) * 0.36
	if _max_radius < 32.0:
		_max_radius = 48.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_max_radius = maxf(32.0, minf(size.x, size.y) * 0.36)
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree() and _touch_index != -1:
			_reset()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _touch_index != -1:
			_reset()


func _input(event: InputEvent) -> void:
	# Always handle active touch drag & release outside widget bounds
	if _touch_index == -1:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not t.pressed and t.index == _touch_index:
			_reset()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touch_index >= 0 and _touch_index != 99 and d.index == _touch_index:
			var local_pos := get_global_transform_with_canvas().affine_inverse() * d.position
			_update_knob(local_pos)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _touch_index == 99:
			_reset()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1:
			_touch_index = t.index
			_update_knob(t.position)
			accept_event()
		elif not t.pressed and t.index == _touch_index:
			_reset()
			accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			_update_knob(d.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _touch_index == -1:
				_touch_index = 99
				_update_knob(mb.position)
				accept_event()
			elif not mb.pressed and _touch_index == 99:
				_reset()
				accept_event()
	elif event is InputEventMouseMotion and _touch_index == 99:
		_update_knob((event as InputEventMouseMotion).position)
		accept_event()


func _update_knob(local_pos: Vector2) -> void:
	var center := size * 0.5
	var delta := local_pos - center
	if delta.length() > _max_radius:
		delta = delta.normalized() * _max_radius
	_knob_offset = delta
	output = delta / _max_radius
	value_changed.emit(output)
	queue_redraw()


func _reset() -> void:
	_touch_index = -1
	_knob_offset = Vector2.ZERO
	output = Vector2.ZERO
	value_changed.emit(output)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var outer_r := _max_radius + 14.0
	draw_circle(center, outer_r, ring_fill)
	draw_arc(center, outer_r, 0.0, TAU, 40, ring_line, 2.0, true)
	draw_arc(center, _max_radius * 0.45, 0.0, TAU, 28, ring_inner, 1.0, true)
	var knob_pos := center + _knob_offset
	draw_circle(knob_pos, 22.0, knob_fill)
	draw_arc(knob_pos, 22.0, 0.0, TAU, 28, knob_edge, 1.5, true)
