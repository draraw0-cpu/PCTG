class_name HudAndroid
extends RefCounted

## Android Material You Touch-First Mobile HUD:
## - Zero heavy full-width bars: 88%+ of viewport stays open 3D world!
## - Top-left compact Brand/Scene Pill (tap to open slide-up Scene & Lighting Bottom Sheet)
## - Top-right circular floating quick buttons (Sun/Moon, Settings Drawer, Hide)
## - Bottom-left dynamic TouchJoystick (1P/3P)
## - Bottom-right ergonomic circular thumb cluster (big Jump, Sprint toggle, Mode cycle pill)
## - In Tour mode: sleek compact bottom pill for 1P/3P/Tour + Góc quay & Ánh sáng
## - Full safe-area inset handling + Portrait/Landscape responsive layout + haptics

var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false

var scene_pill: PanelContainer
var scene_box: StyleBoxFlat
var scene_lbl: Label
var scene_sub: Label

var top_right: HBoxContainer
var stats_pill: PanelContainer
var stats_box: StyleBoxFlat
var stats_lbl: Label

var tour_pill: PanelContainer
var tour_box: StyleBoxFlat

var bottom_sheet: PanelContainer
var sheet_box: StyleBoxFlat
var sheet_vbox: VBoxContainer
var preset_scroll: ScrollContainer
var sheet_title: Label
var sheet_labels: Array[Label] = []
var sheet_divs: Array[ColorRect] = []
var sheet_time_sl: HSlider
var sheet_time_val: Label

var joystick: TouchJoystick
var all_btns: Array[Dictionary] = []
var preset_btns: Array[Dictionary] = []
var scale_btns: Dictionary = {}
var tour_mode_btns: Dictionary = {}

var btn_scene_open: Dictionary
var btn_sun: Dictionary
var btn_gear: Dictionary
var btn_hide: Dictionary
var btn_sheet_close: Dictionary
var btn_auto: Dictionary
var btn_gfx: Dictionary
var btn_audio: Dictionary
var btn_theme: Dictionary
var btn_haptic: Dictionary
var btn_fps_tog: Dictionary
var btn_jump: Dictionary
var btn_sprint: Dictionary
var btn_mode_cycle: Dictionary
var btn_sheet_from_tour: Dictionary


func build(p_host: Node, p_root: Control, p_profile: OsProfile, presets: Array) -> void:
	host = p_host
	root = p_root
	profile = p_profile

	# 1) Top-left floating Logo + Active Scene Pill (tappable anywhere)
	scene_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 24, 1, 10, 6, 8)
	scene_pill = PanelContainer.new()
	scene_pill.add_theme_stylebox_override("panel", scene_box)
	scene_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	scene_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	scene_pill.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			host.hud_haptic()
			toggle_panel()
	)
	root.add_child(scene_pill)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_pill.add_child(sh)
	sh.add_child(ThemeTokens.make_logo_rect(28))

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 0)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(sv)
	scene_lbl = Label.new()
	scene_lbl.text = "Cổ trấn Huy Châu"
	scene_lbl.add_theme_font_size_override("font_size", 12)
	scene_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(scene_lbl)
	scene_sub = Label.new()
	scene_sub.text = "Chạm chọn góc ▾"
	scene_sub.add_theme_font_size_override("font_size", 10)
	scene_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(scene_sub)

	btn_scene_open = _reg(ThemeTokens.make_btn("▾", 15, 10, 6, 18))
	(btn_scene_open["btn"] as Button).custom_minimum_size = Vector2(36, 36)
	(btn_scene_open["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		toggle_panel()
	)
	sh.add_child(btn_scene_open["btn"])

	# 2) Top-right circular floating thumb buttons (no crowded row!)
	top_right = HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 8)
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	root.add_child(top_right)

	btn_sun = _reg(ThemeTokens.make_btn("☾", 20, 0, 0, 23))
	(btn_sun["btn"] as Button).custom_minimum_size = Vector2(46, 46)
	(btn_sun["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_day_night()
	)
	top_right.add_child(btn_sun["btn"])

	btn_gear = _reg(ThemeTokens.make_btn("⚙", 19, 0, 0, 23))
	(btn_gear["btn"] as Button).custom_minimum_size = Vector2(46, 46)
	(btn_gear["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		toggle_panel()
	)
	top_right.add_child(btn_gear["btn"])

	btn_hide = _reg(ThemeTokens.make_btn("◉", 18, 0, 0, 23))
	(btn_hide["btn"] as Button).custom_minimum_size = Vector2(46, 46)
	(btn_hide["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_collapse()
	)
	top_right.add_child(btn_hide["btn"])

	# Telemetry pill
	stats_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 14, 1, 10, 4)
	stats_pill = PanelContainer.new()
	stats_pill.add_theme_stylebox_override("panel", stats_box)
	stats_pill.visible = false
	stats_lbl = Label.new()
	stats_lbl.add_theme_font_size_override("font_size", 11)
	stats_pill.add_child(stats_lbl)
	root.add_child(stats_pill)

	# 3) Bottom-center compact Tour-mode floating pill
	tour_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 26, 1, 10, 7, 10)
	tour_pill = PanelContainer.new()
	tour_pill.add_theme_stylebox_override("panel", tour_box)
	tour_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tour_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tour_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(tour_pill)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	tour_pill.add_child(th)
	for pair in [["1P", 0], ["3P", 1], ["Tour", 2]]:
		var e := _reg(ThemeTokens.make_btn(pair[0], 13, 14, 9, 20))
		var mv: int = pair[1]
		(e["btn"] as Button).pressed.connect(func():
			host.hud_haptic()
			host.hud_set_mode(mv)
		)
		th.add_child(e["btn"])
		tour_mode_btns[mv] = e

	btn_sheet_from_tour = _reg(ThemeTokens.make_btn("Góc & Đèn ▴", 13, 14, 9, 20))
	(btn_sheet_from_tour["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		toggle_panel()
	)
	th.add_child(btn_sheet_from_tour["btn"])

	# 4) Dynamic Touch Joystick (1P/3P only)
	joystick = TouchJoystick.new()
	joystick.custom_minimum_size = Vector2(156, 156)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.value_changed.connect(func(v: Vector2): host.hud_set_joy(v))
	root.add_child(joystick)

	# 5) Ergonomic circular thumb cluster (1P/3P only)
	btn_jump = _reg(ThemeTokens.make_btn("Nhảy", 15, 0, 0, 38))
	var jb: Button = btn_jump["btn"]
	jb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jb.pressed.connect(func():
		host.hud_haptic()
		host.hud_jump()
	)
	root.add_child(jb)

	btn_sprint = _reg(ThemeTokens.make_btn("Chạy", 13, 0, 0, 29))
	var sb: Button = btn_sprint["btn"]
	sb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sb.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_sprint()
	)
	root.add_child(sb)

	btn_mode_cycle = _reg(ThemeTokens.make_btn("1P ▸", 13, 14, 8, 20))
	var mb: Button = btn_mode_cycle["btn"]
	mb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mb.pressed.connect(func():
		host.hud_haptic()
		host.hud_cycle_mode()
	)
	root.add_child(mb)

	# 6) Material You Slide-Up Bottom Sheet (Scenes, Lighting & Mobile Tuning)
	sheet_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 26, 1, 16, 12, 14)
	bottom_sheet = PanelContainer.new()
	bottom_sheet.add_theme_stylebox_override("panel", sheet_box)
	bottom_sheet.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_sheet.visible = false
	root.add_child(bottom_sheet)

	var bs_v := VBoxContainer.new()
	bs_v.add_theme_constant_override("separation", 8)
	sheet_vbox = bs_v
	bottom_sheet.add_child(bs_v)

	# Sheet header
	var sh_row := HBoxContainer.new()
	sh_row.add_child(ThemeTokens.make_logo_rect(24))
	var sp1 := Control.new(); sp1.custom_minimum_size = Vector2(6, 0); sh_row.add_child(sp1)
	sheet_title = Label.new()
	sheet_title.text = "Góc quay & Tối ưu Android"
	sheet_title.add_theme_font_size_override("font_size", 14)
	sh_row.add_child(sheet_title)
	var sp2 := Control.new(); sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sh_row.add_child(sp2)
	btn_sheet_close = _reg(ThemeTokens.make_btn("Đóng", 12, 12, 6, 16))
	(btn_sheet_close["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		set_panel_open(false)
	)
	sh_row.add_child(btn_sheet_close["btn"])
	bs_v.add_child(sh_row)

	# Horizontal scrollable preset cards
	preset_scroll = ScrollContainer.new()
	preset_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preset_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preset_scroll.custom_minimum_size = Vector2(0, 44)
	bs_v.add_child(preset_scroll)
	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_bottom", 3)
	preset_scroll.add_child(pm)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	pm.add_child(pr)
	for i in range(presets.size()):
		var pname := str((presets[i] as Dictionary).get("name", "Preset " + str(i + 1)))
		var pe := _reg(ThemeTokens.make_btn(pname, 12, 14, 8, 18))
		var idx := i
		(pe["btn"] as Button).pressed.connect(func():
			host.hud_haptic()
			host.hud_select_preset(idx)
			set_panel_open(false)
		)
		pr.add_child(pe["btn"])
		preset_btns.append(pe)

	bs_v.add_child(_hdiv())

	# Lighting row
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	var slbl := _lbl("Hoàng hôn")
	lrow.add_child(slbl)
	sheet_time_sl = HSlider.new()
	sheet_time_sl.min_value = 0.0; sheet_time_sl.max_value = 1.0; sheet_time_sl.step = 0.01
	sheet_time_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_time_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet_time_sl.value_changed.connect(func(v: float): host.hud_set_night(v))
	lrow.add_child(sheet_time_sl)
	lrow.add_child(_lbl("Đêm"))
	sheet_time_val = _lbl("8%")
	lrow.add_child(sheet_time_val)
	bs_v.add_child(lrow)

	# Mobile quick toggles grid
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	btn_gfx = _reg(ThemeTokens.make_btn("Cao", 12, 12, 9, 18))
	(btn_gfx["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_gfx["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_quality()
	)
	trow.add_child(btn_gfx["btn"])

	btn_theme = _reg(ThemeTokens.make_btn("Sakura", 12, 12, 9, 18))
	(btn_theme["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_theme["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_theme()
	)
	trow.add_child(btn_theme["btn"])

	btn_audio = _reg(ThemeTokens.make_btn("Âm: Bật", 12, 12, 9, 18))
	(btn_audio["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_audio["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_audio()
	)
	trow.add_child(btn_audio["btn"])

	btn_auto = _reg(ThemeTokens.make_btn("Auto Tour", 12, 12, 9, 18))
	(btn_auto["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_auto["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_auto_tour()
	)
	trow.add_child(btn_auto["btn"])
	bs_v.add_child(trow)

	# Battery / Render scale & Haptics row
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 6)
	for sc in [0.7, 0.85, 1.0]:
		var se := _reg(ThemeTokens.make_btn("Res %d%%" % int(round(sc * 100.0)), 11, 6, 7, 16))
		(se["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc_val: float = sc
		(se["btn"] as Button).pressed.connect(func():
			host.hud_haptic()
			host.hud_set_render_scale(sc_val)
		)
		brow.add_child(se["btn"])
		scale_btns[int(round(sc * 100.0))] = se

	btn_haptic = _reg(ThemeTokens.make_btn("Rung", 11, 6, 7, 16))
	(btn_haptic["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_haptic["btn"] as Button).pressed.connect(func(): host.hud_toggle_haptics())
	brow.add_child(btn_haptic["btn"])

	btn_fps_tog = _reg(ThemeTokens.make_btn("FPS", 11, 6, 7, 16))
	(btn_fps_tog["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_fps_tog["btn"] as Button).pressed.connect(func(): host.hud_toggle_stats())
	brow.add_child(btn_fps_tog["btn"])
	bs_v.add_child(brow)


func _reg(e: Dictionary) -> Dictionary:
	all_btns.append(e)
	return e


func _lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	sheet_labels.append(l)
	return l


func _hdiv() -> ColorRect:
	var r := ColorRect.new(); r.custom_minimum_size = Vector2(0, 1); sheet_divs.append(r); return r


func apply_theme(theme_id: int) -> void:
	hud_theme = theme_id
	var p := ThemeTokens.palette(theme_id)
	for bx in [scene_box, tour_box, sheet_box, stats_box]:
		bx.bg_color = p["panel_bg"]
		bx.border_color = p["panel_border"]
		bx.shadow_color = p["shadow"]
	scene_lbl.add_theme_color_override("font_color", p["accent"])
	scene_sub.add_theme_color_override("font_color", p["text_muted"])
	sheet_title.add_theme_color_override("font_color", p["accent"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	for l in sheet_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in sheet_divs:
		d.color = p["hairline"]
	ThemeTokens.style_slider(sheet_time_sl, p)
	ThemeTokens.style_hscrollbar(preset_scroll, p)
	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		ThemeTokens.style_btn(e, p, bool(e["active"]))
	(btn_theme["btn"] as Button).text = "Sakura" if theme_id == 0 else "Tối"


func apply_safe_area(insets: Vector4, vs: Vector2) -> void:
	var l := insets.x
	var t := insets.y
	var r := insets.z
	var b := insets.w
	var portrait := vs.y > vs.x

	scene_pill.position = Vector2(l, t)
	top_right.offset_right = -r
	top_right.offset_top = t
	stats_pill.position = Vector2(l, t + 58.0)

	tour_pill.offset_bottom = -b

	var joy_sz := 162.0 if portrait else 150.0
	joystick.offset_left = l + 6.0
	joystick.offset_right = l + 6.0 + joy_sz
	joystick.offset_bottom = -(b + 10.0)
	joystick.offset_top = -(b + 10.0 + joy_sz)

	var jb: Button = btn_jump["btn"]
	var sb: Button = btn_sprint["btn"]
	var mb: Button = btn_mode_cycle["btn"]
	jb.offset_right = -(r + 8.0)
	jb.offset_left = -(r + 84.0)
	jb.offset_bottom = -(b + 14.0)
	jb.offset_top = -(b + 90.0)

	sb.offset_right = -(r + 96.0)
	sb.offset_left = -(r + 154.0)
	sb.offset_bottom = -(b + 44.0)
	sb.offset_top = -(b + 102.0)

	mb.offset_right = -(r + 8.0)
	mb.offset_left = -(r + 96.0)
	mb.offset_bottom = -(b + 102.0)
	mb.offset_top = -(b + 138.0)

	var avail_w := maxf(280.0, vs.x - l - r)
	var sheet_w := minf(avail_w, 720.0) if vs.x > 760.0 else avail_w
	var cx_off := (l - r) * 0.5
	var content_h := 224.0
	if sheet_vbox and sheet_box:
		content_h = sheet_vbox.get_combined_minimum_size().y + sheet_box.content_margin_top + sheet_box.content_margin_bottom
	var sheet_h := minf(maxf(180.0, vs.y - t - b - 12.0), content_h)
	bottom_sheet.offset_left = cx_off - sheet_w * 0.5
	bottom_sheet.offset_right = cx_off + sheet_w * 0.5
	bottom_sheet.offset_bottom = -b
	bottom_sheet.offset_top = -(b + sheet_h)


func sync_state(st: Dictionary) -> void:
	var p := ThemeTokens.palette(hud_theme)
	var vm: int = st["view_mode"]
	var collapsed: bool = st["collapsed"]
	var in_play := (vm != 2)

	scene_pill.visible = not collapsed
	stats_pill.visible = bool(st["stats_visible"]) and not collapsed
	(btn_sun["btn"] as Button).visible = not collapsed
	(btn_gear["btn"] as Button).visible = not collapsed
	(btn_hide["btn"] as Button).text = "◎" if collapsed else "◉"

	bottom_sheet.visible = panel_open and not collapsed
	tour_pill.visible = (not in_play) and (not panel_open) and (not collapsed)

	var play_vis := in_play and (not panel_open) and (not collapsed)
	joystick.visible = play_vis
	(btn_jump["btn"] as Button).visible = play_vis
	(btn_sprint["btn"] as Button).visible = play_vis
	(btn_mode_cycle["btn"] as Button).visible = play_vis
	ThemeTokens.style_btn(btn_jump, p, true)
	ThemeTokens.style_btn(btn_sprint, p, bool(st["touch_sprint"]))
	(btn_sprint["btn"] as Button).text = "ON" if st["touch_sprint"] else "Chạy"
	(btn_mode_cycle["btn"] as Button).text = ("1P ▸" if vm == 0 else "3P ▸")

	scene_lbl.text = str(st["preset_name"]) if not str(st["preset_name"]).is_empty() else "Cổ trấn Huy Châu"
	scene_sub.text = "Android · %s" % ("Cao" if st["high_quality"] else "Nhẹ")

	var n: float = st["night"]
	sheet_time_sl.set_value_no_signal(n)
	sheet_time_val.text = "%d%%" % int(round(n * 100.0))
	(btn_sun["btn"] as Button).text = "☀" if n > 0.5 else "☾"

	for m in tour_mode_btns:
		ThemeTokens.style_btn(tour_mode_btns[m], p, int(m) == vm)
	for i in range(preset_btns.size()):
		ThemeTokens.style_btn(preset_btns[i], p, i == int(st["preset_idx"]))
	ThemeTokens.style_btn(btn_gfx, p, bool(st["high_quality"]))
	(btn_gfx["btn"] as Button).text = "Đồ họa: Cao" if st["high_quality"] else "Đồ họa: Nhẹ"
	(btn_audio["btn"] as Button).text = "Âm: Tắt" if st["audio_muted"] else "Âm: Bật"
	ThemeTokens.style_btn(btn_auto, p, bool(st["auto_tour"]))
	(btn_auto["btn"] as Button).text = "Dừng Tour" if st["auto_tour"] else "Auto Tour"
	ThemeTokens.style_btn(btn_haptic, p, bool(st["haptics"]))
	ThemeTokens.style_btn(btn_fps_tog, p, bool(st["stats_visible"]))
	ThemeTokens.style_btn(btn_gear, p, panel_open)

	var sc_key := int(round(float(st["render_scale"]) * 100.0))
	for k in scale_btns:
		ThemeTokens.style_btn(scale_btns[k], p, int(k) == sc_key)


func set_stats_text(txt: String) -> void:
	stats_lbl.text = txt


func toggle_panel() -> void:
	panel_open = not panel_open
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	host.hud_request_sync()
