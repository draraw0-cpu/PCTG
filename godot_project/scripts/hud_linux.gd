class_name HudLinux
extends RefCounted

## GNOME 46 / Libadwaita-inspired minimalist Linux Desktop HUD:
## - Floating top-center Pill HeaderBar (emblem, display-server chip, segmented 1P|3P|Tour, popover trigger)
## - Slim left-side Vertical Scene Rail (01–06 numbered pill chips + Auto Tour toggle)
## - Top-right Adwaita Popover Menu (GPU/Wayland info, Quality, Render Scale, Lighting, Audio, FPS cap, Theme)
## - Ultra-slim bottom-center Status & Keybind Pill (no heavy dock, no right sidebar)

var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false

var header_bar: PanelContainer
var header_box: StyleBoxFlat
var header_title: Label
var ds_badge_box: StyleBoxFlat
var ds_badge_lbl: Label

var rail_panel: PanelContainer
var rail_box: StyleBoxFlat

var popover: PanelContainer
var pop_box: StyleBoxFlat
var pop_scroll: ScrollContainer
var pop_vbox: VBoxContainer
var pop_hw_lbl: Label
var pop_labels: Array[Label] = []
var pop_divs: Array[ColorRect] = []
var pop_time_sl: HSlider
var pop_time_val: Label
var pop_vol_sl: HSlider
var pop_sens_sl: HSlider

var stats_pill: PanelContainer
var stats_box: StyleBoxFlat
var stats_lbl: Label

var status_pill: PanelContainer
var status_box: StyleBoxFlat
var status_lbl: Label

var mode_btns: Dictionary = {}
var preset_btns: Array[Dictionary] = []
var scale_btns: Dictionary = {}
var fps_btns: Dictionary = {}
var all_btns: Array[Dictionary] = []

var btn_sun: Dictionary
var btn_auto: Dictionary
var btn_menu: Dictionary
var btn_hide: Dictionary
var btn_gfx: Dictionary
var btn_audio: Dictionary
var btn_theme: Dictionary
var btn_touch: Dictionary
var btn_fs: Dictionary
var btn_fps_tog: Dictionary
var btn_jump: Dictionary
var btn_sprint: Dictionary

var crosshair: ColorRect
var joystick: TouchJoystick


func build(p_host: Node, p_root: Control, p_profile: OsProfile, presets: Array) -> void:
	host = p_host
	root = p_root
	profile = p_profile

	# 1) Floating top-center Adwaita Pill HeaderBar
	header_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 20, 1, 10, 5, 4)
	header_bar = PanelContainer.new()
	header_bar.add_theme_stylebox_override("panel", header_box)
	header_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	header_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	header_bar.offset_top = 12
	root.add_child(header_bar)

	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 8)
	header_bar.add_child(hh)

	hh.add_child(ThemeTokens.make_logo_rect(24))
	header_title = Label.new()
	header_title.text = "Huy Châu"
	header_title.add_theme_font_size_override("font_size", 12)
	hh.add_child(header_title)

	var dsp := PanelContainer.new()
	ds_badge_box = ThemeTokens.make_box(Color.WHITE, Color(0, 0, 0, 0), 9, 0, 6, 1)
	dsp.add_theme_stylebox_override("panel", ds_badge_box)
	ds_badge_lbl = Label.new()
	ds_badge_lbl.text = profile.display_server
	ds_badge_lbl.add_theme_font_size_override("font_size", 9)
	dsp.add_child(ds_badge_lbl)
	hh.add_child(dsp)

	hh.add_child(_vdiv())

	for pair in [["1P", 0], ["3P", 1], ["Tour", 2]]:
		var e := _reg(ThemeTokens.make_btn(pair[0], 11, 10, 4, 14))
		var mv: int = pair[1]
		(e["btn"] as Button).pressed.connect(func(): host.hud_set_mode(mv))
		hh.add_child(e["btn"])
		mode_btns[mv] = e

	hh.add_child(_vdiv())

	btn_sun = _reg(ThemeTokens.make_btn("Ngày/Đêm", 11, 9, 4, 14))
	(btn_sun["btn"] as Button).pressed.connect(func(): host.hud_toggle_day_night())
	hh.add_child(btn_sun["btn"])

	btn_menu = _reg(ThemeTokens.make_btn("≡", 16, 10, 1, 14))
	(btn_menu["btn"] as Button).pressed.connect(func(): toggle_panel())
	hh.add_child(btn_menu["btn"])

	btn_hide = _reg(ThemeTokens.make_btn("H", 11, 8, 4, 14))
	(btn_hide["btn"] as Button).pressed.connect(func(): host.hud_toggle_collapse())
	hh.add_child(btn_hide["btn"])

	# 2) Left-side slim Vertical Scene Rail (01–06 + Auto)
	rail_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 20, 1, 6, 8, 4)
	rail_panel = PanelContainer.new()
	rail_panel.add_theme_stylebox_override("panel", rail_box)
	rail_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	rail_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	rail_panel.offset_left = 12
	root.add_child(rail_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	rail_panel.add_child(rv)

	for i in range(presets.size()):
		var pe := _reg(ThemeTokens.make_btn("%02d" % (i + 1), 11, 8, 7, 14))
		var pb: Button = pe["btn"]
		pb.custom_minimum_size = Vector2(36, 32)
		pb.tooltip_text = str((presets[i] as Dictionary).get("name", ""))
		var idx := i
		pb.pressed.connect(func(): host.hud_select_preset(idx))
		rv.add_child(pb)
		preset_btns.append(pe)

	rv.add_child(_hdiv())

	btn_auto = _reg(ThemeTokens.make_btn("▶", 11, 8, 6, 14))
	(btn_auto["btn"] as Button).custom_minimum_size = Vector2(36, 30)
	(btn_auto["btn"] as Button).tooltip_text = "Auto Tour"
	(btn_auto["btn"] as Button).pressed.connect(func(): host.hud_toggle_auto_tour())
	rv.add_child(btn_auto["btn"])

	# 3) Top-right Adwaita Preferences Popover
	pop_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 16, 1, 14, 12, 8)
	popover = PanelContainer.new()
	popover.add_theme_stylebox_override("panel", pop_box)
	popover.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	popover.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	popover.offset_left = -296
	popover.offset_right = -12
	popover.offset_top = 56
	popover.offset_bottom = 420
	popover.visible = false
	root.add_child(popover)

	pop_scroll = ScrollContainer.new()
	pop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pop_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	pop_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	popover.add_child(pop_scroll)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 7)
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_vbox = pv
	pop_scroll.add_child(pv)

	pop_hw_lbl = Label.new()
	pop_hw_lbl.text = profile.short_hw_label()
	pop_hw_lbl.add_theme_font_size_override("font_size", 10)
	pop_hw_lbl.clip_text = true
	pv.add_child(pop_hw_lbl)

	pv.add_child(_hdiv())
	var trow := HBoxContainer.new()
	trow.add_child(_lbl("Ánh sáng"))
	var tsp := Control.new(); tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; trow.add_child(tsp)
	pop_time_val = Label.new(); pop_time_val.add_theme_font_size_override("font_size", 10); trow.add_child(pop_time_val)
	pv.add_child(trow)

	pop_time_sl = HSlider.new()
	pop_time_sl.min_value = 0.0; pop_time_sl.max_value = 1.0; pop_time_sl.step = 0.01
	pop_time_sl.value_changed.connect(func(v: float): host.hud_set_night(v))
	pv.add_child(pop_time_sl)

	pv.add_child(_hdiv())
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	btn_gfx = _reg(ThemeTokens.make_btn("Đồ họa: Cao", 10, 8, 5, 12))
	(btn_gfx["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_gfx["btn"] as Button).pressed.connect(func(): host.hud_toggle_quality())
	row1.add_child(btn_gfx["btn"])
	btn_theme = _reg(ThemeTokens.make_btn("UI: Sakura", 10, 8, 5, 12))
	(btn_theme["btn"] as Button).pressed.connect(func(): host.hud_toggle_theme())
	row1.add_child(btn_theme["btn"])
	pv.add_child(row1)

	pv.add_child(_lbl("Tỷ lệ render (Linux GPU)"))
	var scr := HBoxContainer.new()
	scr.add_theme_constant_override("separation", 5)
	for sc in [0.7, 0.85, 1.0]:
		var se := _reg(ThemeTokens.make_btn("%d%%" % int(round(sc * 100.0)), 10, 6, 4, 10))
		(se["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sv: float = sc
		(se["btn"] as Button).pressed.connect(func(): host.hud_set_render_scale(sv))
		scr.add_child(se["btn"])
		scale_btns[int(round(sc * 100.0))] = se
	pv.add_child(scr)

	pv.add_child(_lbl("Giới hạn FPS"))
	var fpr := HBoxContainer.new()
	fpr.add_theme_constant_override("separation", 5)
	for pair in [["60", 60], ["30", 30], ["Max", 0]]:
		var fe := _reg(ThemeTokens.make_btn(pair[0], 10, 6, 4, 10))
		(fe["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fv: int = pair[1]
		(fe["btn"] as Button).pressed.connect(func(): host.hud_set_fps_cap(fv))
		fpr.add_child(fe["btn"])
		fps_btns[fv] = fe
	pv.add_child(fpr)

	pv.add_child(_hdiv())
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	btn_audio = _reg(ThemeTokens.make_btn("Âm: Bật", 10, 8, 5, 12))
	(btn_audio["btn"] as Button).pressed.connect(func(): host.hud_toggle_audio())
	arow.add_child(btn_audio["btn"])
	pop_vol_sl = HSlider.new()
	pop_vol_sl.min_value = 0.0; pop_vol_sl.max_value = 1.0; pop_vol_sl.step = 0.05
	pop_vol_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_vol_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pop_vol_sl.value_changed.connect(func(v: float): host.hud_set_volume(v))
	arow.add_child(pop_vol_sl)
	pv.add_child(arow)

	pv.add_child(_lbl("Độ nhạy chuột"))
	pop_sens_sl = HSlider.new()
	pop_sens_sl.min_value = 0.002; pop_sens_sl.max_value = 0.010; pop_sens_sl.step = 0.0004
	pop_sens_sl.value_changed.connect(func(v: float): host.hud_set_mouse_sens(v))
	pv.add_child(pop_sens_sl)

	var utilr := HBoxContainer.new()
	utilr.add_theme_constant_override("separation", 5)
	btn_fs = _reg(ThemeTokens.make_btn("F11", 10, 8, 4, 10))
	(btn_fs["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_fs["btn"] as Button).pressed.connect(func(): host.hud_toggle_fullscreen())
	utilr.add_child(btn_fs["btn"])
	btn_fps_tog = _reg(ThemeTokens.make_btn("FPS", 10, 8, 4, 10))
	(btn_fps_tog["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_fps_tog["btn"] as Button).pressed.connect(func(): host.hud_toggle_stats())
	utilr.add_child(btn_fps_tog["btn"])
	btn_touch = _reg(ThemeTokens.make_btn("Touch", 10, 8, 4, 10))
	(btn_touch["btn"] as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(btn_touch["btn"] as Button).pressed.connect(func(): host.hud_toggle_touch())
	utilr.add_child(btn_touch["btn"])
	pv.add_child(utilr)

	# 4) Telemetry pill (below header_bar, right of left rail)
	stats_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 9, 4)
	stats_pill = PanelContainer.new()
	stats_pill.add_theme_stylebox_override("panel", stats_box)
	stats_pill.position = Vector2(70, 56)
	stats_pill.visible = false
	stats_lbl = Label.new()
	stats_lbl.add_theme_font_size_override("font_size", 10)
	stats_pill.add_child(stats_lbl)
	root.add_child(stats_pill)

	# 5) Bottom-center ultra-minimal Status Pill
	status_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 16, 1, 14, 5, 4)
	status_pill = PanelContainer.new()
	status_pill.add_theme_stylebox_override("panel", status_box)
	status_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_pill.offset_bottom = -12
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl = Label.new()
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_pill.add_child(status_lbl)
	root.add_child(status_pill)

	# Optional touch controls (hidden by default on Linux desktop)
	joystick = TouchJoystick.new()
	joystick.custom_minimum_size = Vector2(140, 140)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.value_changed.connect(func(v: Vector2): host.hud_set_joy(v))
	joystick.visible = false
	root.add_child(joystick)

	btn_jump = _reg(ThemeTokens.make_btn("Nhảy", 13, 14, 10, 18))
	(btn_jump["btn"] as Button).set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	(btn_jump["btn"] as Button).pressed.connect(func(): host.hud_jump())
	(btn_jump["btn"] as Button).visible = false
	root.add_child(btn_jump["btn"])

	btn_sprint = _reg(ThemeTokens.make_btn("Chạy", 12, 14, 9, 18))
	(btn_sprint["btn"] as Button).set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	(btn_sprint["btn"] as Button).pressed.connect(func(): host.hud_toggle_sprint())
	(btn_sprint["btn"] as Button).visible = false
	root.add_child(btn_sprint["btn"])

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


func _lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	pop_labels.append(l)
	return l


func _hdiv() -> ColorRect:
	var r := ColorRect.new(); r.custom_minimum_size = Vector2(0, 1); pop_divs.append(r); return r


func _vdiv() -> ColorRect:
	var r := ColorRect.new(); r.custom_minimum_size = Vector2(1, 18); r.size_flags_vertical = Control.SIZE_SHRINK_CENTER; pop_divs.append(r); return r


func apply_theme(theme_id: int) -> void:
	hud_theme = theme_id
	var p := ThemeTokens.palette(theme_id)
	for bx in [header_box, rail_box, pop_box, stats_box, status_box]:
		bx.bg_color = p["panel_bg"]
		bx.border_color = p["panel_border"]
		bx.shadow_color = p["shadow"]
	ds_badge_box.bg_color = p["badge_bg"]
	ds_badge_lbl.add_theme_color_override("font_color", p["accent"])
	header_title.add_theme_color_override("font_color", p["accent"])
	pop_hw_lbl.add_theme_color_override("font_color", p["accent"])
	pop_time_val.add_theme_color_override("font_color", p["text_muted"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	status_lbl.add_theme_color_override("font_color", p["text"])
	for l in pop_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in pop_divs:
		d.color = p["hairline"]
	for sl in [pop_time_sl, pop_vol_sl, pop_sens_sl]:
		ThemeTokens.style_slider(sl, p)
	ThemeTokens.style_scrollbar(pop_scroll, p)
	crosshair.color = p["accent"]
	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		ThemeTokens.style_btn(e, p, bool(e["active"]))
	(btn_theme["btn"] as Button).text = "UI: Sakura" if theme_id == 0 else "UI: Tối"


func apply_safe_area(_insets: Vector4, vs: Vector2) -> void:
	stats_pill.position = Vector2(70, 56)
	if popover and pop_scroll and pop_vbox:
		var max_h := maxf(160.0, vs.y - 56.0 - 54.0)
		var content_h := pop_vbox.get_combined_minimum_size().y + 28.0
		var target_h := minf(max_h, content_h)
		pop_scroll.custom_minimum_size = Vector2(0, maxf(100.0, target_h - 24.0))
		popover.offset_left = -296
		popover.offset_right = -12
		popover.offset_top = 56
		popover.offset_bottom = 56 + target_h
	joystick.offset_left = 70
	joystick.offset_right = 210
	joystick.offset_bottom = -58
	joystick.offset_top = -198
	var jb: Button = btn_jump["btn"]
	var sb: Button = btn_sprint["btn"]
	jb.offset_right = -18; jb.offset_left = -98; jb.offset_bottom = -58; jb.offset_top = -106
	sb.offset_right = -18; sb.offset_left = -98; sb.offset_bottom = -114; sb.offset_top = -158


func sync_state(st: Dictionary) -> void:
	var p := ThemeTokens.palette(hud_theme)
	var vm: int = st["view_mode"]
	var collapsed: bool = st["collapsed"]
	var show_touch: bool = st["show_touch"]

	rail_panel.visible = not collapsed
	status_pill.visible = not collapsed
	popover.visible = panel_open and not collapsed
	(btn_hide["btn"] as Button).text = "Mở" if collapsed else "H"

	var pn := str(st["preset_name"])
	status_lbl.text = "%s  ·  WASD · Tab · 1–6 · N · T · F2 · H" % pn
	ds_badge_lbl.text = profile.display_server

	for m in mode_btns:
		ThemeTokens.style_btn(mode_btns[m], p, int(m) == vm)
	for i in range(preset_btns.size()):
		ThemeTokens.style_btn(preset_btns[i], p, i == int(st["preset_idx"]))

	var n: float = st["night"]
	pop_time_sl.set_value_no_signal(n)
	pop_time_val.text = "%d%%" % int(round(n * 100.0))
	(btn_sun["btn"] as Button).text = "Đêm" if n > 0.5 else "Sáng"
	ThemeTokens.style_btn(btn_auto, p, bool(st["auto_tour"]))
	(btn_auto["btn"] as Button).text = "‖" if st["auto_tour"] else "▶"
	ThemeTokens.style_btn(btn_menu, p, panel_open)
	ThemeTokens.style_btn(btn_gfx, p, bool(st["high_quality"]))
	(btn_gfx["btn"] as Button).text = "Đồ họa: Cao" if st["high_quality"] else "Đồ họa: Nhẹ"
	(btn_audio["btn"] as Button).text = "Âm: Tắt" if st["audio_muted"] else "Âm: Bật"
	pop_vol_sl.set_value_no_signal(float(st["volume"]))
	pop_sens_sl.set_value_no_signal(float(st["mouse_sens"]))
	ThemeTokens.style_btn(btn_touch, p, show_touch)
	ThemeTokens.style_btn(btn_fps_tog, p, bool(st["stats_visible"]))
	stats_pill.visible = bool(st["stats_visible"]) and not collapsed

	var sc_key := int(round(float(st["render_scale"]) * 100.0))
	for k in scale_btns:
		ThemeTokens.style_btn(scale_btns[k], p, int(k) == sc_key)
	for k in fps_btns:
		ThemeTokens.style_btn(fps_btns[k], p, int(k) == int(st["fps_cap"]))

	var touch_vis := show_touch and (vm != 2) and not collapsed
	joystick.visible = touch_vis
	(btn_jump["btn"] as Button).visible = touch_vis
	(btn_sprint["btn"] as Button).visible = touch_vis
	(btn_sprint["btn"] as Button).text = "Chạy: Bật" if st["touch_sprint"] else "Chạy"
	ThemeTokens.style_btn(btn_sprint, p, bool(st["touch_sprint"]))
	crosshair.visible = bool(st["mouse_captured"]) and (vm == 0)


func set_stats_text(txt: String) -> void:
	stats_lbl.text = txt


func toggle_panel() -> void:
	panel_open = not panel_open
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	host.hud_request_sync()
