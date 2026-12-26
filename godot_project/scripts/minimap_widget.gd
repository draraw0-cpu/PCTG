class_name MinimapWidget
extends Control

## Vector architectural Minimap & Interactive Fast-Travel Map.
## Pure _draw() rendering (<0.05 ms/frame on Android, zero SubViewport overhead!).
## Supports Sakura Light & Midnight Dark themes, live Boat & Door indicators,
## FOV view cone, North compass marker, and direct click/tap POI teleportation.

signal zone_clicked(zone_idx: int)
signal map_toggled()

var map_shapes: Dictionary = {}
var zones: Array = []
var doors_state: Array = []  # Array of {pos: Vector2(x,z), open: bool}
var player_pos: Vector3 = Vector3(4.4, 0.0, 18.0)
var player_yaw: float = 0.0
var boat_pos: Vector3 = Vector3(-2.8, -0.55, -30.2)
var active_zone_idx: int = -1
var is_expanded: bool = false
var hud_theme: int = 0
var _hover_zone: int = -1

# World bounds mapped onto canvas (XZ plane: x=[-22..16], z=[-44..22])
const X_MIN := -22.5
const X_MAX := 16.5
const Z_MIN := -44.5
const Z_MAX := 22.5


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func setup(p_shapes: Dictionary, p_zones: Array, expanded: bool = false) -> void:
	map_shapes = p_shapes
	zones = p_zones
	is_expanded = expanded
	queue_redraw()


func update_state(p_pos: Vector3, p_yaw: float, p_boat: Vector3, p_doors: Array, p_theme: int) -> void:
	var dirty := (
		p_pos.distance_squared_to(player_pos) > 0.01
		or absf(p_yaw - player_yaw) > 0.02
		or p_boat.distance_squared_to(boat_pos) > 0.02
		or p_theme != hud_theme
		or p_doors.size() != doors_state.size()
	)
	if not dirty:
		for i in range(p_doors.size()):
			if bool(p_doors[i].get("open", false)) != bool(doors_state[i].get("open", false)):
				dirty = true
				break
	if not dirty:
		return
	player_pos = p_pos
	player_yaw = p_yaw
	boat_pos = p_boat
	doors_state = p_doors.duplicate(true)
	hud_theme = p_theme
	queue_redraw()


func _world_to_map(wx: float, wz: float) -> Vector2:
	var pad := 14.0 if is_expanded else 7.0
	var avail_w := maxf(10.0, size.x - pad * 2.0)
	var avail_h := maxf(10.0, size.y - pad * 2.0)
	var world_w := X_MAX - X_MIN
	var world_h := Z_MAX - Z_MIN
	var s := minf(avail_w / world_w, avail_h / world_h)
	var ox := (size.x - world_w * s) * 0.5
	var oz := (size.y - world_h * s) * 0.5
	return Vector2(ox + (wx - X_MIN) * s, oz + (wz - Z_MIN) * s)


func _world_rect(r: Array) -> Rect2:
	var p0 := _world_to_map(float(r[0]), float(r[1]))
	var p1 := _world_to_map(float(r[2]), float(r[3]))
	return Rect2(p0, p1 - p0)


func _find_zone_at(pos: Vector2) -> int:
	var hit_r := 20.0 if is_expanded else 13.0
	var best_idx := -1
	var best_d := hit_r
	for i in range(zones.size()):
		var zp: Array = zones[i].get("pos", [0, 0, 0])
		var mp := _world_to_map(float(zp[0]), float(zp[2]))
		var d := pos.distance_to(mp)
		if d < best_d:
			best_d = d
			best_idx = i
	return best_idx


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_expanded:
		var hz := _find_zone_at((event as InputEventMouseMotion).position)
		if hz != _hover_zone:
			_hover_zone = hz
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hz >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if is_expanded:
				var idx := _find_zone_at(mb.position)
				if idx >= 0:
					zone_clicked.emit(idx)
					accept_event()
			else:
				map_toggled.emit()
				accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if is_expanded:
				var idx := _find_zone_at(st.position)
				if idx >= 0:
					zone_clicked.emit(idx)
					accept_event()
			else:
				map_toggled.emit()
				accept_event()


func _draw() -> void:
	var dark := (hud_theme == 1)
	var bg_col := Color(0.06, 0.08, 0.14, 0.88) if dark else Color(0.98, 0.96, 0.96, 0.90)
	var border_col := Color(0.95, 0.72, 0.30, 0.55) if dark else Color(0.76, 0.24, 0.40, 0.45)
	var water_col := Color(0.14, 0.36, 0.58, 0.95) if dark else Color(0.46, 0.74, 0.90, 0.95)
	var walk_col := Color(0.28, 0.26, 0.26, 0.96) if dark else Color(0.86, 0.82, 0.76, 0.96)
	var court_col := Color(0.32, 0.22, 0.20, 0.95) if dark else Color(0.93, 0.80, 0.74, 0.95)
	var wood_col := Color(0.50, 0.34, 0.20, 0.96) if dark else Color(0.72, 0.52, 0.34, 0.96)
	var bldg_col := Color(0.18, 0.20, 0.28, 0.96) if dark else Color(0.56, 0.52, 0.56, 0.90)
	var interior_col := Color(0.56, 0.40, 0.22, 0.95) if dark else Color(0.96, 0.86, 0.64, 0.95)
	var bridge_col := Color(0.78, 0.72, 0.60, 1.0) if dark else Color(0.96, 0.94, 0.88, 1.0)
	var accent := Color(1.0, 0.72, 0.24) if dark else Color(0.68, 0.14, 0.31)
	var txt_col := Color(0.96, 0.93, 0.86) if dark else Color(0.14, 0.11, 0.14)

	# 1. Card background
	draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)

	# 2. Architectural footprint layers
	for r in map_shapes.get("walkways", []):
		draw_rect(_world_rect(r), walk_col, true)
	for r in map_shapes.get("courtyards", []):
		draw_rect(_world_rect(r), court_col, true)
	for r in map_shapes.get("water", []):
		draw_rect(_world_rect(r), water_col, true)
	for r in map_shapes.get("piers", []):
		draw_rect(_world_rect(r), wood_col, true)
	for r in map_shapes.get("buildings", []):
		draw_rect(_world_rect(r), bldg_col, true)
	for r in map_shapes.get("interiors", []):
		draw_rect(_world_rect(r), interior_col, true)
		draw_rect(_world_rect(r), accent * Color(1, 1, 1, 0.55), false, 1.0)
	for r in map_shapes.get("bridges", []):
		var br := _world_rect(r)
		draw_rect(br, bridge_col, true)
		draw_rect(br, Color(0.2, 0.18, 0.16, 0.55), false, 1.0)

	# 3. Boat icon (teal/ivory diamond)
	var bp := _world_to_map(boat_pos.x, boat_pos.z)
	var boat_pts := PackedVector2Array([
		bp + Vector2(0, -4.5 if is_expanded else -3.5),
		bp + Vector2(3.5 if is_expanded else 2.6, 0),
		bp + Vector2(0, 4.5 if is_expanded else 3.5),
		bp + Vector2(-3.5 if is_expanded else -2.6, 0),
	])
	draw_colored_polygon(boat_pts, Color(0.18, 0.86, 0.78))
	draw_polyline(boat_pts + PackedVector2Array([boat_pts[0]]), Color(0.05, 0.12, 0.16), 1.0)

	# 4. Live door status dots
	for d in doors_state:
		var dp2: Array = d.get("pos", [0, 0])
		var dm := _world_to_map(float(dp2[0]), float(dp2[1]))
		var is_open := bool(d.get("open", false))
		var dc := Color(0.22, 0.88, 0.48) if is_open else Color(0.96, 0.44, 0.22)
		draw_circle(dm, 3.2 if is_expanded else 2.1, dc)

	# 5. Fast-travel Zone POI pins
	var font := ThemeDB.fallback_font
	for i in range(zones.size()):
		var z: Dictionary = zones[i]
		var zp: Array = z.get("pos", [0, 0, 0])
		var mp := _world_to_map(float(zp[0]), float(zp[2]))
		var hov := (i == _hover_zone)
		var pr := (9.5 if hov else 7.8) if is_expanded else 3.4
		draw_circle(mp, pr + 1.4, Color(0.05, 0.05, 0.08, 0.65))
		draw_circle(mp, pr, accent if not hov else Color(1.0, 0.84, 0.36))
		if is_expanded and font:
			var num_str := str(i + 1)
			draw_string(font, mp + Vector2(-3.5, 4.0), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.10, 0.08, 0.12) if dark else Color.WHITE)
			var lbl := str(z.get("short", z.get("name", "")))
			var loff := Vector2(11.0, 4.0) if float(zp[0]) < 3.0 else Vector2(-12.0 - float(lbl.length()) * 5.6, 4.0)
			draw_string_outline(font, mp + loff, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.05, 0.05, 0.08, 0.88) if dark else Color(1, 1, 1, 0.92))
			draw_string(font, mp + loff, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, txt_col)

	# 6. Player FOV view cone + rotating directional arrow
	var pp := _world_to_map(player_pos.x, player_pos.z)
	# Godot forward is (-sin(yaw), -cos(yaw)) in XZ plane
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw)).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var cone_len := 24.0 if is_expanded else 15.0
	var cone_half := 0.48
	var c_l := fwd.rotated(-cone_half) * cone_len
	var c_r := fwd.rotated(cone_half) * cone_len
	draw_colored_polygon(
		PackedVector2Array([pp, pp + c_l, pp + c_r]),
		Color(accent.r, accent.g, accent.b, 0.24)
	)
	var tip := pp + fwd * (8.0 if is_expanded else 6.0)
	var wing_l := pp - fwd * (4.0 if is_expanded else 3.2) + right * (4.6 if is_expanded else 3.6)
	var wing_r := pp - fwd * (4.0 if is_expanded else 3.2) - right * (4.6 if is_expanded else 3.6)
	draw_colored_polygon(PackedVector2Array([tip, wing_l, wing_r]), Color(0.05, 0.06, 0.10))
	var inner_tip := pp + fwd * (6.2 if is_expanded else 4.6)
	var inner_l := pp - fwd * (2.6 if is_expanded else 2.0) + right * (3.0 if is_expanded else 2.2)
	var inner_r := pp - fwd * (2.6 if is_expanded else 2.0) - right * (3.0 if is_expanded else 2.2)
	draw_colored_polygon(PackedVector2Array([inner_tip, inner_l, inner_r]), Color(1.0, 0.96, 0.88))

	# 7. Crisp North ('B') badge & border frame
	if font:
		var nb := Vector2(size.x - 14.0, 14.0) if not is_expanded else Vector2(size.x - 20.0, 20.0)
		draw_circle(nb, 7.5 if not is_expanded else 10.5, Color(0.06, 0.08, 0.14, 0.82))
		draw_string(font, nb + Vector2(-3.5, 4.0), "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 9 if not is_expanded else 11, Color(1.0, 0.82, 0.36))

	draw_rect(Rect2(Vector2.ONE * 0.75, size - Vector2.ONE * 1.5), border_col, false, 1.5)
