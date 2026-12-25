class_name HudWindows
extends RefCounted

## Windows 11 Fluent / Mica-inspired Desktop HUD:
## - Minimal top-left Brand Chip (custom emblem + scene name + WIN badge)
## - Top-right utility pills (FPS, F11, Hide)
## - Centered floating compact Bottom Dock (mode switcher, Sun/Moon, Auto, Inspector)
## - Right-hand collapsible Fluent Inspector Flyout (6 keycap preset cards, lighting,
##   Windows render tuning: Render Scale, FPS Cap, VSync, MSAA/Quality, Volume, Mouse Sens)

var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false

var brand_chip: PanelContainer
var brand_box: StyleBoxFlat
var brand_title: Label
var brand_sub: Label
var win_badge_box: StyleBoxFlat
var win_badge_lbl: Label

var top_right_bar: HBoxContainer
var stats_pill: PanelContainer
var stats_box: StyleBoxFlat
var stats_lbl: Label

var dock_panel: PanelContainer
var dock_box: StyleBoxFlat
var caption_pill: PanelContainer
var caption_box: StyleBoxFlat
var caption_lbl: Label

var inspector: PanelContainer
var insp_box: StyleBoxFlat
var insp_scroll: ScrollContainer
var insp_vbox: VBoxContainer
var insp_header: Label
var insp_labels: Array[Label] = []
var insp_dividers: Array[ColorRect] = []
var insp_time_sl: HSlider
var insp_time_val: Label
var insp_vol_sl: HSlider
var insp_sens_sl: HSlider
var insp_sens_val: Label

var mode_btns: Dictionary = {}
var preset_btns: Array[Dictionary] = []
var scale_btns: Dictionary = {}
var fps_btns: Dictionary = {}
var all_btns: Array[Dictionary] = []

var btn_sun: Dictionary
var btn_auto: Dictionary
var btn_insp: Dictionary
var btn_gfx: Dictionary
var btn_audio: Dictionary
var btn_theme: Dictionary
var btn_vsync: Dictionary
var btn_touch: Dictionary
var btn_fs: Dictionary
var btn_fps_tog: Dictionary
var btn_hide: Dictionary
var btn_jump: Dictionary
var btn_sprint: Dictionary

var crosshair: ColorRect
var joystick: TouchJoystick


func build(p_host: Node, p_root: Control, p_profile: OsProfile, presets: Array) -> void:
	host = p_host
	root = p_root
	profile = p_profile

	# 1) Top-left Brand Chip (custom emblem + title + OS badge)
	brand_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 10, 1, 10, 6, 8)
	brand_chip = PanelContainer.new()
	brand_chip.add_theme_stylebox_override("panel", brand_box)
	brand_chip.position = Vector2(14, 14)
	root.add_child(brand_chip)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 9)
	brand_chip.add_child(bh)
	bh.add_child(ThemeTokens.make_logo_rect(28))

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 0)
	bh.add_child(bv)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	bv.add_child(title_row)

	brand_title = Label.new()
	brand_title.text = "Cổ trấn Huy Châu"
	brand_title.add_theme_font_size_override("font_size", 13)
	title_row.add_child(brand_title)

	var badge_pc := PanelContainer.new()
	win_badge_box = ThemeTokens.make_box(Color.WHITE, Color(0, 0, 0, 0), 5, 0, 5, 1)
	badge_pc.add_theme_stylebox_override("panel", win_badge_box)
	win_badge_lbl = Label.new()
	win_badge_lbl.text = "WIN"
	win_badge_lbl.add_theme_font_size_override("font_size", 9)
	badge_pc.add_child(win_badge_lbl)
	title_row.add_child(badge_pc)

	brand_sub = Label.new()
	brand_sub.text = "v2.1 · Fluent Desktop"
	brand_sub.add_theme_font_size_override("font_size", 10)
	bv.add_child(brand_sub)

	# 2) Top-right minimal utility pills
	top_right_bar = HBoxContainer.new()
	top_right_bar.add_theme_constant_override("separation", 6)
	top_right_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right_bar.offset_right = -14
	top_right_bar.offset_top = 14
	root.add_child(top_right_bar)

	btn_fps_tog = _reg(ThemeTokens.make_btn("FPS", 11, 9, 5, 8))
	(btn_fps_tog["btn"] as Button).pressed.connect(func(): host.hud_toggle_stats())
	top_right_bar.add_child(btn_fps_tog["btn"])

	btn_fs = _reg(ThemeTokens.make_btn("F11", 11, 9, 5, 8))
	(btn_fs["btn"] as Button).pressed.connect(func(): host.hud_toggle_fullscreen())
	top_right_bar.add_child(btn_fs["btn"])

	btn_hide = _reg(ThemeTokens.make_btn("Ẩn HUD", 11, 9, 5, 8))
	(btn_hide["btn"] as Button).pressed.connect(func(): host.hud_toggle_collapse())
	top_right_bar.add_child(btn_hide["btn"])

	# Telemetry chip under top-left Brand Chip
	stats_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 8, 1, 9, 4)
	stats_pill = PanelContainer.new()
	stats_pill.add_theme_stylebox_override("panel", stats_box)
	stats_pill.position = Vector2(14, 62)
	stats_pill.visible = false
	stats_lbl = Label.new()
	stats_lbl.add_theme_font_size_override("font_size", 11)
	stats_pill.add_child(stats_lbl)
	root.add_child(stats_pill)

	# 3) Caption pill above centered bottom dock
	caption_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 12, 4, 6)
	caption_pill = PanelContainer.new()
	caption_pill.add_theme_stylebox_override("panel", caption_box)
	caption_pill.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	caption_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_lbl = Label.new()
	caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_lbl.add_theme_font_size_override("font_size", 11)
	caption_lbl.clip_text = true
	caption_pill.add_child(caption_lbl)
	root.add_child(caption_pill)

	# 4) Centered floating Windows 11-style Bottom Dock
	dock_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 10, 7, 12)
	dock_panel = PanelContainer.new()
	dock_panel.add_theme_stylebox_override("panel", dock_box)
	dock_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dock_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock_panel.offset_bottom = -14
	root.add_child(dock_panel)

	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 6)
	dock_panel.add_child(dh)

	for pair in [["1P", 0], ["3P", 1], ["Tour", 2]]:
		var e := _reg(ThemeTokens.make_btn(pair[0], 11, 11, 5, 7))
		var mv: int = pair[1]
		(e["btn"] as Button).pressed.connect(func(): host.hud_set_mode(mv))
		dh.add_child(e["btn"])
		mode_btns[mv] = e

	dh.add_child(_vdiv())

	btn_sun = _reg(ThemeTokens.make_btn("Hoàng hôn / Đêm", 11, 10, 5, 7))
	(btn_sun["btn"] as Button).pressed.connect(func(): host.hud_toggle_day_night())
	dh.add_child(btn_sun["btn"])

	btn_auto = _reg(ThemeTokens.make_btn("Auto", 11, 10, 5, 7))
	(btn_auto["btn"] as Button).pressed.connect(func(): host.hud_toggle_auto_tour())
	dh.add_child(btn_auto["btn"])

	dh.add_child(_vdiv())

	btn_theme = _reg(ThemeTokens.make_btn("Sakura", 11, 10, 5, 7))
	(btn_theme["btn"] as Button).pressed.connect(func(): host.hud_toggle_theme())
	dh.add_child(btn_theme["btn"])

	btn_insp = _reg(ThemeTokens.make_btn("Cài đặt [F2]", 11, 11, 5, 7))
	(btn_insp["btn"] as Button).pressed.connect(func(): toggle_panel())
	dh.add_child(btn_insp["btn"])

	# 5) Right-hand collapsible Fluent Inspector Flyout
	insp_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 12, 10, 14)
	inspector = PanelContainer.new()
	inspector.add_theme_stylebox_override("panel", insp_box)
	inspector.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	inspector.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	inspector.offset_left = -284
	inspector.offset_right = -14
	inspector.offset_top = 56
	inspector.offset_bottom = 608
	inspector.visible = false
	root.add_child(inspector)

	insp_scroll = ScrollContainer.new()
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	insp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector.add_child(insp_scroll)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 5)
	iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_vbox = iv
	insp_scroll.add_child(iv)

	insp_header = Label.new()
	insp_header.text = "Bảng điều khiển Windows"
	insp_header.add_theme_font_size_override("font_size", 13)
	iv.add_child(insp_header)

	iv.add_child(_section_lbl("GÓC QUAY [1–6]"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	iv.add_child(grid)
	for i in range(presets.size()):
		var pname := str((presets[i] as Dictionary).get("name", "Preset " + str(i + 1)))
		var pe := _reg(ThemeTokens.make_btn(pname, 10, 7, 4, 7))
		var pb: Button = pe["btn"]
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pb.clip_text = true
		var idx := i
		pb.pressed.connect(func(): host.hud_select_preset(idx))
		grid.add_child(pb)
		preset_btns.append(pe)

	iv.add_child(_hdiv())
	var trow := HBoxContainer.new()
	trow.add_child(_section_lbl("ÁNH SÁNG"))
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; trow.add_child(sp)
	insp_time_val = Label.new(); insp_time_val.add_theme_font_size_override("font_size", 10); trow.add_child(insp_time_val)
	iv.add_child(trow)

	insp_time_sl = HSlider.new()
	insp_time_sl.min_value = 0.0; insp_time_sl.max_value = 1.0; insp_time_sl.step = 0.01
	insp_time_sl.value_changed.connect(func(v: float): host.hud_set_night(v))
	iv.add_child(insp_time_sl)

	var tchips := HBoxContainer.new()
	tchips.add_theme_constant_override("separation", 6)
	for pair in [["Hoàng hôn", 0.08], ["Chạng vạng", 0.48], ["Đêm xanh", 0.96]]:
		var ce := _reg(ThemeTokens.make_btn(pair[0], 10, 8, 4, 6))
		(ce["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nv: float = pair[1]
		(ce["btn"] as Button).pressed.connect(func(): host.hud_set_night_smooth(nv))
		tchips.add_child(ce["btn"])
	iv.add_child(tchips)

	iv.add_child(_hdiv())
	iv.add_child(_section_lbl("TỐI ƯU WINDOWS (ĐỒ HỌA)"))
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 6)
	btn_gfx = _reg(ThemeTokens.make_btn("Đồ họa: Cao", 10, 8, 4, 7))
	(btn_gfx["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_gfx["btn"] as Button).pressed.connect(func(): host.hud_toggle_quality())
	grow.add_child(btn_gfx["btn"])
	btn_vsync = _reg(ThemeTokens.make_btn("VSync: Bật", 10, 8, 4, 7))
	(btn_vsync["btn"] as Button).pressed.connect(func(): host.hud_toggle_vsync())
	grow.add_child(btn_vsync["btn"])
	iv.add_child(grow)

	iv.add_child(_muted_lbl("Tỷ lệ render (Scaling 3D)"))
	var sc_row := HBoxContainer.new()
	sc_row.add_theme_constant_override("separation", 5)
	for sc in [0.7, 0.85, 1.0, 1.25]:
		var se := _reg(ThemeTokens.make_btn("%d%%" % int(round(sc * 100.0)), 10, 6, 4, 6))
		(se["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sv: float = sc
		(se["btn"] as Button).pressed.connect(func(): host.hud_set_render_scale(sv))
		sc_row.add_child(se["btn"])
		scale_btns[int(round(sc * 100.0))] = se
	iv.add_child(sc_row)

	iv.add_child(_muted_lbl("Giới hạn FPS"))
	var fp_row := HBoxContainer.new()
	fp_row.add_theme_constant_override("separation", 5)
	for pair in [["Max", 0], ["60", 60], ["30", 30]]:
		var fe := _reg(ThemeTokens.make_btn(pair[0], 10, 6, 4, 6))
		(fe["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fv: int = pair[1]
		(fe["btn"] as Button).pressed.connect(func(): host.hud_set_fps_cap(fv))
		fp_row.add_child(fe["btn"])
		fps_btns[fv] = fe
	iv.add_child(fp_row)

	iv.add_child(_hdiv())
	iv.add_child(_section_lbl("ÂM THANH & ĐIỀU KHIỂN"))
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	btn_audio = _reg(ThemeTokens.make_btn("Âm: Bật", 10, 8, 4, 7))
	(btn_audio["btn"] as Button).pressed.connect(func(): host.hud_toggle_audio())
	arow.add_child(btn_audio["btn"])
	insp_vol_sl = HSlider.new()
	insp_vol_sl.min_value = 0.0; insp_vol_sl.max_value = 1.0; insp_vol_sl.step = 0.05; insp_vol_sl.value = 0.75
	insp_vol_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_vol_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	insp_vol_sl.value_changed.connect(func(v: float): host.hud_set_volume(v))
	arow.add_child(insp_vol_sl)
	iv.add_child(arow)

	var srow := HBoxContainer.new()
	var sens_lbl := Label.new()
	sens_lbl.text = "Độ nhạy chuột"
	sens_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	sens_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sens_lbl.add_theme_font_size_override("font_size", 10)
	insp_labels.append(sens_lbl)
	srow.add_child(sens_lbl)
	var ssp := Control.new(); ssp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; srow.add_child(ssp)
	insp_sens_val = Label.new(); insp_sens_val.add_theme_font_size_override("font_size", 10); srow.add_child(insp_sens_val)
	iv.add_child(srow)
	insp_sens_sl = HSlider.new()
	insp_sens_sl.min_value = 0.002; insp_sens_sl.max_value = 0.010; insp_sens_sl.step = 0.0004
	insp_sens_sl.value_changed.connect(func(v: float): host.hud_set_mouse_sens(v))
	iv.add_child(insp_sens_sl)

	btn_touch = _reg(ThemeTokens.make_btn("Bật nút cảm ứng", 10, 8, 4, 7))
	(btn_touch["btn"] as Button).pressed.connect(func(): host.hud_toggle_touch())
	iv.add_child(btn_touch["btn"])

	var hint_lbl := Label.new()
	hint_lbl.text = "Phím: WASD · Shift · Space · Click/Esc chuột\nTab đổi góc · 1–6 · N · T · F2 · F11 · H"
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_lbl.add_theme_font_size_override("font_size", 10)
	insp_labels.append(hint_lbl)
	iv.add_child(hint_lbl)

	# 6) Desktop optional touch controls (hidden by default)
	joystick = TouchJoystick.new()
	joystick.custom_minimum_size = Vector2(140, 140)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.value_changed.connect(func(v: Vector2): host.hud_set_joy(v))
	joystick.visible = false
	root.add_child(joystick)

	btn_jump = _reg(ThemeTokens.make_btn("Nhảy", 13, 14, 10, 12))
	(btn_jump["btn"] as Button).set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	(btn_jump["btn"] as Button).pressed.connect(func(): host.hud_jump())
	(btn_jump["btn"] as Button).visible = false
	root.add_child(btn_jump["btn"])

	btn_sprint = _reg(ThemeTokens.make_btn("Chạy", 12, 14, 9, 12))
	(btn_sprint["btn"] as Button).set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	(btn_sprint["btn"] as Button).pressed.connect(func(): host.hud_toggle_sprint())
	(btn_sprint["btn"] as Button).visible = false
	root.add_child(btn_sprint["btn"])

	# Crosshair
	crosshair = ColorRect.new()
	crosshair.size = Vector2(4, 4)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -2; crosshair.offset_top = -2; crosshair.offset_right = 2; crosshair.offset_bottom = 2
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.visible = false
	root.add_child(crosshair)


func _reg(e: Dictionary) -> Dictionary:
	all_btns.append(e)
	return e


func _section_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	insp_labels.append(l)
	return l


func _muted_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 10)
	insp_labels.append(l)
	return l


func _hdiv() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	insp_dividers.append(r)
	return r


func _vdiv() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(1, 18)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	insp_dividers.append(r)
	return r


func apply_theme(theme_id: int) -> void:
	hud_theme = theme_id
	var p := ThemeTokens.palette(theme_id)
	for bx in [brand_box, dock_box, insp_box, stats_box, caption_box]:
		bx.bg_color = p["panel_bg"]
		bx.border_color = p["panel_border"]
		bx.shadow_color = p["shadow"]
	win_badge_box.bg_color = p["badge_bg"]
	win_badge_lbl.add_theme_color_override("font_color", p["accent"])
	brand_title.add_theme_color_override("font_color", p["accent"])
	brand_sub.add_theme_color_override("font_color", p["text_muted"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	caption_lbl.add_theme_color_override("font_color", p["text"])
	insp_header.add_theme_color_override("font_color", p["accent"])
	insp_time_val.add_theme_color_override("font_color", p["text_muted"])
	insp_sens_val.add_theme_color_override("font_color", p["text_muted"])
	for l in insp_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in insp_dividers:
		d.color = p["hairline"]
	for sl in [insp_time_sl, insp_vol_sl, insp_sens_sl]:
		ThemeTokens.style_slider(sl, p)
	ThemeTokens.style_scrollbar(insp_scroll, p)
	crosshair.color = p["accent"]
	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		ThemeTokens.style_btn(e, p, bool(e["active"]))
	(btn_theme["btn"] as Button).text = "Sakura" if theme_id == 0 else "Tối"


func apply_safe_area(_insets: Vector4, vs: Vector2) -> void:
	brand_chip.position = Vector2(14, 14)
	stats_pill.position = Vector2(14, 62)
	var cw := 280.0
	if inspector and insp_scroll and insp_vbox:
		var max_h := maxf(180.0, vs.y - 56.0 - 72.0)
		var content_h := insp_vbox.get_combined_minimum_size().y + 26.0
		var target_h := minf(max_h, content_h)
		insp_scroll.custom_minimum_size = Vector2(0, maxf(100.0, target_h - 20.0))
		inspector.offset_left = -284
		inspector.offset_right = -14
		inspector.offset_top = 56
		inspector.offset_bottom = 56 + target_h
	if caption_pill:
		caption_pill.offset_left = 140
		caption_pill.offset_right = -(300 if panel_open else 140)
		caption_pill.offset_bottom = -64
		caption_pill.offset_top = -90
	if joystick:
		joystick.offset_left = 20
		joystick.offset_right = 160
		joystick.offset_bottom = -78
		joystick.offset_top = -218
	var jb: Button = btn_jump["btn"]
	var sb: Button = btn_sprint["btn"]
	var rx := cw + 20.0 if panel_open else 20.0
	jb.offset_right = -rx; jb.offset_left = -(rx + 84)
	jb.offset_bottom = -78; jb.offset_top = -126
	sb.offset_right = -rx; sb.offset_left = -(rx + 84)
	sb.offset_bottom = -134; sb.offset_top = -178


func sync_state(st: Dictionary) -> void:
	var p := ThemeTokens.palette(hud_theme)
	var vm: int = st["view_mode"]
	var collapsed: bool = st["collapsed"]
	var show_touch: bool = st["show_touch"]

	brand_chip.visible = not collapsed
	(btn_fps_tog["btn"] as Button).visible = not collapsed
	(btn_fs["btn"] as Button).visible = not collapsed
	dock_panel.visible = not collapsed
	inspector.visible = panel_open and not collapsed
	caption_pill.visible = (not collapsed) and (not str(st["caption"]).is_empty())
	caption_lbl.text = str(st["caption"])
	brand_sub.text = str(st["preset_name"]) if not str(st["preset_name"]).is_empty() else "v2.1 · Fluent Desktop"

	var touch_vis := show_touch and (vm != 2) and not collapsed
	joystick.visible = touch_vis
	(btn_jump["btn"] as Button).visible = touch_vis
	(btn_sprint["btn"] as Button).visible = touch_vis
	(btn_sprint["btn"] as Button).text = "Chạy: Bật" if st["touch_sprint"] else "Chạy"
	ThemeTokens.style_btn(btn_sprint, p, bool(st["touch_sprint"]))

	for m in mode_btns:
		ThemeTokens.style_btn(mode_btns[m], p, int(m) == vm)
	for i in range(preset_btns.size()):
		ThemeTokens.style_btn(preset_btns[i], p, i == int(st["preset_idx"]))

	var n: float = st["night"]
	insp_time_sl.set_value_no_signal(n)
	insp_time_val.text = "%d%%" % int(round(n * 100.0))
	(btn_sun["btn"] as Button).text = "Đêm → Sáng" if n > 0.5 else "Sáng → Đêm"
	ThemeTokens.style_btn(btn_auto, p, bool(st["auto_tour"]))
	(btn_auto["btn"] as Button).text = "Dừng" if st["auto_tour"] else "Auto"
	ThemeTokens.style_btn(btn_insp, p, panel_open)
	ThemeTokens.style_btn(btn_gfx, p, bool(st["high_quality"]))
	(btn_gfx["btn"] as Button).text = "Đồ họa: Cao" if st["high_quality"] else "Đồ họa: Nhẹ"
	ThemeTokens.style_btn(btn_vsync, p, bool(st["vsync"]))
	(btn_vsync["btn"] as Button).text = "VSync: Bật" if st["vsync"] else "VSync: Tắt"
	(btn_audio["btn"] as Button).text = "Âm: Tắt" if st["audio_muted"] else "Âm: Bật"
	insp_vol_sl.set_value_no_signal(float(st["volume"]))
	insp_sens_sl.set_value_no_signal(float(st["mouse_sens"]))
	insp_sens_val.text = "%.1fx" % (float(st["mouse_sens"]) / 0.0044)
	ThemeTokens.style_btn(btn_touch, p, show_touch)
	(btn_touch["btn"] as Button).text = "Ẩn nút cảm ứng" if show_touch else "Bật nút cảm ứng"
	ThemeTokens.style_btn(btn_fps_tog, p, bool(st["stats_visible"]))
	stats_pill.visible = bool(st["stats_visible"]) and not collapsed
	(btn_hide["btn"] as Button).text = "Mở HUD" if collapsed else "Ẩn HUD"

	var sc_key := int(round(float(st["render_scale"]) * 100.0))
	for k in scale_btns:
		ThemeTokens.style_btn(scale_btns[k], p, int(k) == sc_key)
	for k in fps_btns:
		ThemeTokens.style_btn(fps_btns[k], p, int(k) == int(st["fps_cap"]))

	crosshair.visible = bool(st["mouse_captured"]) and (vm == 0)


func set_stats_text(txt: String) -> void:
	stats_lbl.text = txt


func toggle_panel() -> void:
	panel_open = not panel_open
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	host.hud_request_sync()
