class_name TouchSlider
extends Control

## Multi-touch + mouse horizontal slider built for pointing/emulate_mouse_from_touch=false.
## Handles raw InputEventScreenTouch/Drag (with _input() outside-bounds continuation)
## alongside InputEventMouseButton/Motion, matching HSlider's core API.

signal value_changed(val: float)
signal drag_ended(val: float)

const _IDLE_INDEX: int = -1
const _MOUSE_INDEX: int = -2

var _min_value: float = 0.0
var _max_value: float = 1.0
var _value: float = 0.0
var step: float = 0.01

var track_height: float = 6.0:
	set(v):
		track_height = maxf(2.0, v)
		_sync_styleboxes()
		queue_redraw()

var knob_radius: float = 9.0:
	set(v):
		knob_radius = maxf(4.0, v)
		queue_redraw()

var knob_drag_bonus: float = 2.5:
	set(v):
		knob_drag_bonus = maxf(0.0, v)
		queue_redraw()

var min_value: float:
	get:
		return _min_value
	set(v):
		if not is_finite(v):
			return
		_min_value = v
		_clamp_internal_no_signal()
		queue_redraw()

var max_value: float:
	get:
		return _max_value
	set(v):
		if not is_finite(v):
			return
		_max_value = v
		_clamp_internal_no_signal()
		queue_redraw()

var value: float:
	get:
		return _value
	set(v):
		var nv := _snap_and_clamp(v)
		var changed := absf(nv - _value) > 1e-6
		_value = nv
		queue_redraw()
		if changed:
			value_changed.emit(_value)

var _touch_index: int = _IDLE_INDEX
var _dragging: bool = false

# Themeable colors (updated via apply_colors / ThemeTokens.style_touch_slider)
var _col_track: Color = Color(0.80, 0.36, 0.52, 0.24)
var _col_fill: Color = Color(0.84, 0.32, 0.51, 0.95)
var _col_knob: Color = Color(1.0, 1.0, 1.0, 1.0)
var _col_knob_edge: Color = Color(0.78, 0.28, 0.46, 1.0)
var _col_accent: Color = Color(0.68, 0.18, 0.36, 1.0)

var _track_sb: StyleBoxFlat
var _fill_sb: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(72, 28)
	_track_sb = StyleBoxFlat.new()
	_fill_sb = StyleBoxFlat.new()
	_sync_styleboxes()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_sync_styleboxes()
	queue_redraw()


func _sync_styleboxes() -> void:
	if _track_sb == null or _fill_sb == null:
		return
	var rad := int(ceil(track_height * 0.5))
	_track_sb.bg_color = _col_track
	_track_sb.set_corner_radius_all(rad)
	_track_sb.anti_aliasing = true
	_fill_sb.bg_color = _col_fill
	_fill_sb.set_corner_radius_all(rad)
	_fill_sb.anti_aliasing = true


func apply_colors(track: Color, fill: Color, knob: Color, knob_edge: Color, accent: Color) -> void:
	_col_track = track
	_col_fill = fill
	_col_knob = knob
	_col_knob_edge = knob_edge
	_col_accent = accent
	_sync_styleboxes()
	queue_redraw()


func set_value_no_signal(v: float) -> void:
	if not is_finite(v):
		return
	var lo := minf(_min_value, _max_value)
	var hi := maxf(_min_value, _max_value)
	var nv := clampf(v, lo, hi)
	if absf(nv - _value) > 1e-6:
		_value = nv
		queue_redraw()


func is_dragging() -> bool:
	return _dragging


func _clamp_internal_no_signal() -> void:
	var lo := minf(_min_value, _max_value)
	var hi := maxf(_min_value, _max_value)
	_value = clampf(_value, lo, hi)


func _snap_and_clamp(v: float) -> float:
	if not is_finite(v):
		return _value
	var lo := minf(_min_value, _max_value)
	var hi := maxf(_min_value, _max_value)
	var clamped := clampf(v, lo, hi)
	if step > 0.0:
		clamped = lo + roundf((clamped - lo) / step) * step
		clamped = clampf(clamped, lo, hi)
	return clamped


func _track_pad() -> float:
	return minf(knob_radius + knob_drag_bonus + 1.0, maxf(4.0, size.x * 0.25))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree() and _dragging:
			_end_drag()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _dragging:
			_end_drag()


func _input(event: InputEvent) -> void:
	if not _dragging:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if _touch_index >= 0 and not t.pressed and t.index == _touch_index:
			_end_drag()
			_mark_input_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touch_index >= 0 and d.index == _touch_index:
			var local_pos := get_global_transform_with_canvas().affine_inverse() * d.position
			_update_from_local_x(local_pos.x)
			_mark_input_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _touch_index == _MOUSE_INDEX:
			_end_drag()
			_mark_input_handled()
	elif event is InputEventMouseMotion and _touch_index == _MOUSE_INDEX:
		var mm := event as InputEventMouseMotion
		var local_pos := get_global_transform_with_canvas().affine_inverse() * mm.position
		_update_from_local_x(local_pos.x)
		_mark_input_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == _IDLE_INDEX:
			_begin_drag(t.index, t.position.x)
			_safe_accept_event()
		elif not t.pressed and t.index == _touch_index:
			_end_drag()
			_safe_accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touch_index >= 0 and d.index == _touch_index:
			_update_from_local_x(d.position.x)
			_safe_accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _touch_index == _IDLE_INDEX:
				_begin_drag(_MOUSE_INDEX, mb.position.x)
				_safe_accept_event()
			elif not mb.pressed and _touch_index == _MOUSE_INDEX:
				_end_drag()
				_safe_accept_event()
	elif event is InputEventMouseMotion and _touch_index == _MOUSE_INDEX:
		_update_from_local_x((event as InputEventMouseMotion).position.x)
		_safe_accept_event()


func _begin_drag(idx: int, local_x: float) -> void:
	_touch_index = idx
	_dragging = true
	_update_from_local_x(local_x)
	queue_redraw()


func _end_drag() -> void:
	if not _dragging:
		return
	_touch_index = _IDLE_INDEX
	_dragging = false
	queue_redraw()
	drag_ended.emit(_value)


func _update_from_local_x(local_x: float) -> void:
	var pad := _track_pad()
	var track_w := size.x - pad * 2.0
	if track_w <= 1.0:
		return
	var t := clampf((local_x - pad) / track_w, 0.0, 1.0)
	var span := _max_value - _min_value
	var raw := _min_value + t * span
	var nv := _snap_and_clamp(raw)
	if absf(nv - _value) > 1e-6:
		_value = nv
		queue_redraw()
		value_changed.emit(_value)


func _mark_input_handled() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _safe_accept_event() -> void:
	if is_inside_tree():
		accept_event()


func _draw() -> void:
	if size.x <= 2.0 or size.y <= 2.0:
		return
	var pad := _track_pad()
	var track_w := maxf(1.0, size.x - pad * 2.0)
	var cy := size.y * 0.5
	var th := minf(track_height, size.y * 0.5)
	var r := th * 0.5

	var span := _max_value - _min_value
	var t := clampf((_value - _min_value) / span, 0.0, 1.0) if absf(span) > 1e-9 else 0.0
	var fill_w := track_w * t

	if _track_sb != null:
		draw_style_box(_track_sb, Rect2(pad, cy - r, track_w, th))
	if fill_w > 0.5:
		if fill_w < th:
			draw_circle(Vector2(pad + fill_w * 0.5, cy), maxf(1.0, fill_w * 0.5), _col_fill)
		elif _fill_sb != null:
			draw_style_box(_fill_sb, Rect2(pad, cy - r, fill_w, th))

	var kp := Vector2(pad + fill_w, cy)
	var kr := knob_radius + (knob_drag_bonus if _dragging else 0.0)
	draw_circle(kp + Vector2(0.0, 1.5), kr + 0.8, Color(0.0, 0.0, 0.0, 0.24 if _dragging else 0.16))
	if _dragging:
		draw_circle(kp, kr + 5.0, Color(_col_accent.r, _col_accent.g, _col_accent.b, 0.24))
	draw_circle(kp, kr, _col_knob)
	draw_arc(kp, kr, 0.0, TAU, 32, _col_knob_edge, 2.0 if _dragging else 1.5, true)
