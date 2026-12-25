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
	custom_minimum_size = Vector2(120, 120)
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
	var active := (_touch_index != -1)
	var outer_r := minf(_max_radius + 14.0, maxf(24.0, minf(size.x, size.y) * 0.5 - 2.0))
	var knob_r := clampf(_max_radius * 0.42, 16.0, 26.0)

	var fill_c := Color(ring_fill.r, ring_fill.g, ring_fill.b, clampf(ring_fill.a * (1.28 if active else 0.88), 0.0, 1.0))
	var line_c := Color(ring_line.r, ring_line.g, ring_line.b, clampf(ring_line.a * (1.35 if active else 0.88), 0.0, 1.0))
	var inner_c := Color(ring_inner.r, ring_inner.g, ring_inner.b, clampf(ring_inner.a * (1.35 if active else 0.85), 0.0, 1.0))
	var k_fill := Color(knob_fill.r, knob_fill.g, knob_fill.b, clampf(knob_fill.a * (1.18 if active else 0.84), 0.0, 1.0))
	var k_edge := Color(knob_edge.r, knob_edge.g, knob_edge.b, clampf(knob_edge.a * (1.15 if active else 0.82), 0.0, 1.0))

	draw_circle(center, outer_r, fill_c)
	draw_arc(center, outer_r, 0.0, TAU, 48, line_c, 2.0 if active else 1.5, true)
	draw_arc(center, _max_radius * 0.46, 0.0, TAU, 32, inner_c, 1.0, true)

	# 4 subtle cardinal direction triangles inside outer ring
	var tick_r := outer_r - 9.0
	var tick_h := 4.0
	var tick_w := 3.6
	var tick_c := Color(ring_line.r, ring_line.g, ring_line.b, clampf(line_c.a * (0.95 if active else 0.65), 0.0, 1.0))
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var d: Vector2 = dir
		var perp := Vector2(-d.y, d.x)
		var tip := center + d * (tick_r + tick_h * 0.6)
		var bl := center + d * (tick_r - tick_h * 0.5) - perp * tick_w
		var br := center + d * (tick_r - tick_h * 0.5) + perp * tick_w
		draw_colored_polygon(PackedVector2Array([tip, br, bl]), tick_c)

	var knob_pos := center + _knob_offset
	if active:
		draw_circle(knob_pos, knob_r + 4.5, Color(k_fill.r, k_fill.g, k_fill.b, k_fill.a * 0.22))
	draw_circle(knob_pos, knob_r, k_fill)
	draw_arc(knob_pos, knob_r, 0.0, TAU, 32, k_edge, 1.8 if active else 1.4, true)
