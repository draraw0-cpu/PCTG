class_name HudLinux
extends RefCounted

## GNOME 46 / Libadwaita-inspired minimalist Linux Desktop HUD (v4.1):
## - Floating top-center Pill HeaderBar (emblem, version, display-server chip, 1P|3P|Tour, popover trigger)
## - Slim left-side Vertical Scene Rail (01–06 numbered pill chips + Auto Tour toggle)
## - Top-right Adwaita Popover Menu (GPU/Wayland info, Quality, Render Scale, Lighting, Audio, FPS cap, Theme)
## - Bottom-right framed Minimap Card + "Bản đồ [V]" pill (clear of left Scene Rail!)
## - Ultra-slim bottom-center Status & Keybind Pill
## - Expanded World Map Fast Travel Overlay + Dynamic Crosshair + Context Interact Prompt Pill
## - Lore / Menu Reader Card + Screen Fade Overlay for Fast Travel

var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false
var world_map_open: bool = false
var reader_open: bool = false
var active_zone_idx: int = -1

var _last_collapsed: bool = false
var _last_vm: int = 0
var _last_has_interact: bool = false
var _last_prompt_text: String = ""
var _last_state_text: String = ""
var _last_player_pos: Vector3 = Vector3.ZERO
var _last_player_yaw: float = 0.0
var _last_boat_pos: Vector3 = Vector3.ZERO
var _last_doors_state: Array = []
var _last_fade_alpha: float = 0.0
var _zones_data: Array = []
var _last_vs: Vector2 = Vector2(1280, 720)
var _last_touch_vis: bool = false

var header_bar: PanelContainer
var header_box: StyleBoxFlat
var header_title: Label
var header_ver_lbl: Label
var ds_badge_box: StyleBoxFlat
var ds_badge_lbl: Label

var rail_panel: PanelContainer
var rail_box: StyleBoxFlat

var popover: PanelContainer
var pop_box: StyleBoxFlat
var pop_scroll: ScrollContainer
var pop_vbox: VBoxContainer
var pop_hw_lbl: Label
var pop_ver_lbl: Label
var pop_labels: Array[Label] = []
var pop_divs: Array[ColorRect] = []
var pop_time_sl: TouchSlider
var pop_time_val: Label
var pop_vol_sl: TouchSlider
var pop_sens_sl: TouchSlider

var stats_pill: PanelContainer
var stats_box: StyleBoxFlat
var stats_lbl: Label

var status_pill: PanelContainer
var status_box: StyleBoxFlat
var status_lbl: Label

var minimap_card: PanelContainer
var minimap_card_box: StyleBoxFlat
var minimap_compact: MinimapWidget
var btn_map_pill: Dictionary

var map_backdrop: ColorRect
var map_modal: PanelContainer
var map_modal_box: StyleBoxFlat
var map_frame_box: StyleBoxFlat
var map_title_lbl: Label
var map_sub_lbl: Label
var map_zones_hdr: Label
var map_div: ColorRect
var map_zones_scroll: ScrollContainer
var map_zones_vbox: VBoxContainer
var minimap_expanded: MinimapWidget
var btn_map_close: Dictionary
var zone_entries: Array[Dictionary] = []
var legend_lbls: Array[Label] = []

var interact_pill: PanelContainer
var interact_box: StyleBoxFlat
var interact_key_box: StyleBoxFlat
var interact_key_lbl: Label
var interact_lbl: Label

var state_chip: PanelContainer
var state_chip_box: StyleBoxFlat
var state_chip_lbl: Label

var reader_backdrop: ColorRect
var reader_modal: PanelContainer
var reader_modal_box: StyleBoxFlat
var reader_accent_bar: ColorRect
var reader_title_lbl: Label
var reader_div: ColorRect
var reader_scroll: ScrollContainer
var reader_body_lbl: Label
var btn_reader_close: Dictionary

var fade_rect: ColorRect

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
var crosshair_halo: Panel
var crosshair_halo_box: StyleBoxFlat
var crosshair_ring: Panel
var crosshair_ring_box: StyleBoxFlat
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

	header_ver_lbl = Label.new()
	header_ver_lbl.text = "v4.1"
	header_ver_lbl.add_theme_font_size_override("font_size", 9)
	header_ver_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(header_ver_lbl)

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

	btn_menu = _reg(ThemeTokens.make_btn("", 11, 7, 4, 14))
	btn_menu["tint_icon"] = true
	var menu_b: Button = btn_menu["btn"]
	menu_b.icon = ThemeTokens.get_ui_icon("settings")
	menu_b.expand_icon = true
	menu_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_b.custom_minimum_size = Vector2(30, 26)
	menu_b.tooltip_text = "Cài đặt [F2]"
	menu_b.pressed.connect(func(): toggle_panel())
	hh.add_child(menu_b)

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

	btn_auto = _reg(ThemeTokens.make_btn("", 11, 8, 6, 14))
	btn_auto["tint_icon"] = true
	var auto_b: Button = btn_auto["btn"]
	auto_b.icon = ThemeTokens.get_ui_icon("play")
	auto_b.expand_icon = true
	auto_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	auto_b.custom_minimum_size = Vector2(36, 30)
	auto_b.tooltip_text = "Auto Tour"
	auto_b.pressed.connect(func(): host.hud_toggle_auto_tour())
	rv.add_child(auto_b)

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

	var phdr := VBoxContainer.new()
	phdr.add_theme_constant_override("separation", 1)
	pv.add_child(phdr)

	pop_hw_lbl = Label.new()
	pop_hw_lbl.text = profile.short_hw_label()
	pop_hw_lbl.add_theme_font_size_override("font_size", 10)
	pop_hw_lbl.clip_text = true
	phdr.add_child(pop_hw_lbl)

	pop_ver_lbl = Label.new()
	pop_ver_lbl.text = "v4.1 · Libadwaita Desktop"
	pop_ver_lbl.add_theme_font_size_override("font_size", 9)
	phdr.add_child(pop_ver_lbl)

	pv.add_child(_hdiv())
	var trow := HBoxContainer.new()
	trow.add_child(_lbl("Ánh sáng"))
	var tsp := Control.new(); tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; trow.add_child(tsp)
	pop_time_val = Label.new(); pop_time_val.add_theme_font_size_override("font_size", 10); trow.add_child(pop_time_val)
	pv.add_child(trow)

	pop_time_sl = TouchSlider.new()
	pop_time_sl.min_value = 0.0; pop_time_sl.max_value = 1.0; pop_time_sl.step = 0.01
	pop_time_sl.track_height = 6.0; pop_time_sl.knob_radius = 8.5; pop_time_sl.knob_drag_bonus = 2.0
	pop_time_sl.custom_minimum_size = Vector2(0, 28)
	pop_time_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_time_sl.value_changed.connect(func(v: float):
		if pop_time_val:
			pop_time_val.text = "%d%%" % int(round(v * 100.0))
		if host.has_method("hud_set_night_drag"):
			host.hud_set_night_drag(v)
		else:
			host.hud_set_night(v)
	)
	pop_time_sl.drag_ended.connect(func(v: float):
		if pop_time_val:
			pop_time_val.text = "%d%%" % int(round(v * 100.0))
		if host.has_method("hud_set_night_commit"):
			host.hud_set_night_commit(v)
		else:
			host.hud_set_night(v)
	)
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
	pop_vol_sl = TouchSlider.new()
	pop_vol_sl.min_value = 0.0; pop_vol_sl.max_value = 1.0; pop_vol_sl.step = 0.05
	pop_vol_sl.track_height = 5.0; pop_vol_sl.knob_radius = 7.5; pop_vol_sl.knob_drag_bonus = 2.0
	pop_vol_sl.custom_minimum_size = Vector2(0, 28)
	pop_vol_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_vol_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pop_vol_sl.value_changed.connect(func(v: float): host.hud_set_volume(v))
	arow.add_child(pop_vol_sl)
	pv.add_child(arow)

	pv.add_child(_lbl("Độ nhạy chuột"))
	pop_sens_sl = TouchSlider.new()
	pop_sens_sl.min_value = 0.002; pop_sens_sl.max_value = 0.010; pop_sens_sl.step = 0.0004
	pop_sens_sl.track_height = 5.0; pop_sens_sl.knob_radius = 7.5; pop_sens_sl.knob_drag_bonus = 2.0
	pop_sens_sl.custom_minimum_size = Vector2(0, 28)
	pop_sens_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	status_pill.add_child(status_lbl)
	root.add_child(status_pill)

	# 6) Compact bottom-right Minimap Card + "Bản đồ [V]" pill (avoids Scene Rail!)
	minimap_card_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 16, 1, 6, 6, 6)
	minimap_card = PanelContainer.new()
	minimap_card.add_theme_stylebox_override("panel", minimap_card_box)
	minimap_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	minimap_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap_card.offset_right = -14
	minimap_card.offset_left = -14
	minimap_card.offset_bottom = -14
	minimap_card.offset_top = -14
	root.add_child(minimap_card)

	var mmv := VBoxContainer.new()
	mmv.add_theme_constant_override("separation", 5)
	minimap_card.add_child(mmv)

	minimap_compact = MinimapWidget.new()
	minimap_compact.custom_minimum_size = Vector2(140, 140)
	minimap_compact.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap_compact.tooltip_text = "Mở Bản đồ Cổ trấn [V]"
	minimap_compact.map_toggled.connect(func(): _request_toggle_world_map())
	mmv.add_child(minimap_compact)

	btn_map_pill = _reg(ThemeTokens.make_btn("Bản đồ [V]", 10, 10, 3, 12))
	var mp_btn: Button = btn_map_pill["btn"]
	mp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_btn.pressed.connect(func(): _request_toggle_world_map())
	mmv.add_child(mp_btn)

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

	# 7) Dynamic Crosshair (dark translucent halo + crisp dot + gold ring when interactable)
	crosshair_ring_box = StyleBoxFlat.new()
	crosshair_ring_box.bg_color = Color(0, 0, 0, 0)
	crosshair_ring_box.set_border_width_all(2)
	crosshair_ring_box.set_corner_radius_all(999)
	crosshair_ring_box.shadow_size = 2
	crosshair_ring_box.shadow_color = Color(0.05, 0.05, 0.08, 0.65)
	crosshair_ring = Panel.new()
	crosshair_ring.add_theme_stylebox_override("panel", crosshair_ring_box)
	crosshair_ring.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_ring.offset_left = -11; crosshair_ring.offset_top = -11
	crosshair_ring.offset_right = 11; crosshair_ring.offset_bottom = 11
	crosshair_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_ring.visible = false
	root.add_child(crosshair_ring)

	crosshair_halo_box = StyleBoxFlat.new()
	crosshair_halo_box.bg_color = Color(0.05, 0.05, 0.08, 0.54)
	crosshair_halo_box.set_corner_radius_all(999)
	crosshair_halo_box.anti_aliasing = true
	crosshair_halo = Panel.new()
	crosshair_halo.add_theme_stylebox_override("panel", crosshair_halo_box)
	crosshair_halo.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_halo.offset_left = -4; crosshair_halo.offset_top = -4
	crosshair_halo.offset_right = 4; crosshair_halo.offset_bottom = 4
	crosshair_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_halo.visible = false
	root.add_child(crosshair_halo)

	crosshair = ColorRect.new()
	crosshair.size = Vector2(4, 4)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -2; crosshair.offset_top = -2; crosshair.offset_right = 2; crosshair.offset_bottom = 2
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.visible = false
	root.add_child(crosshair)

	# 8) Context Interact Prompt Pill (Adwaita capsule)
	interact_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 18, 1, 14, 6, 8)
	interact_pill = PanelContainer.new()
	interact_pill.add_theme_stylebox_override("panel", interact_box)
	interact_pill.set_anchors_preset(Control.PRESET_CENTER)
	interact_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	interact_pill.grow_vertical = Control.GROW_DIRECTION_END
	interact_pill.offset_top = 34
	interact_pill.offset_bottom = 34
	interact_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_pill.visible = false
	root.add_child(interact_pill)

	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 8)
	ih.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_pill.add_child(ih)

	var ikp := PanelContainer.new()
	interact_key_box = ThemeTokens.make_box(Color.WHITE, Color(0, 0, 0, 0), 10, 0, 7, 2)
	ikp.add_theme_stylebox_override("panel", interact_key_box)
	ikp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ikp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_key_lbl = Label.new()
	interact_key_lbl.text = "E"
	interact_key_lbl.add_theme_font_size_override("font_size", 10)
	interact_key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ikp.add_child(interact_key_lbl)
	ih.add_child(ikp)

	interact_lbl = Label.new()
	interact_lbl.add_theme_font_size_override("font_size", 12)
	interact_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	interact_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	interact_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ih.add_child(interact_lbl)

	# Subtle state chip (e.g. "[C] Ngồi")
	state_chip_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 14, 1, 11, 4, 4)
	state_chip = PanelContainer.new()
	state_chip.add_theme_stylebox_override("panel", state_chip_box)
	state_chip.set_anchors_preset(Control.PRESET_CENTER)
	state_chip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	state_chip.grow_vertical = Control.GROW_DIRECTION_END
	state_chip.offset_top = 74
	state_chip.offset_bottom = 74
	state_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_chip.visible = false
	state_chip_lbl = Label.new()
	state_chip_lbl.add_theme_font_size_override("font_size", 10)
	state_chip_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	state_chip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_chip.add_child(state_chip_lbl)
	root.add_child(state_chip)

	# 9) Expanded World Map Fast Travel Overlay
	_build_world_map_overlay()

	# 10) Lore / Menu Reader Card
	_build_reader_overlay()

	# 11) Screen Fade Overlay (highest layer, ignores input)
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.04, 0.03, 0.06, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.visible = false
	root.add_child(fade_rect)


func _build_world_map_overlay() -> void:
	map_backdrop = ColorRect.new()
	map_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	map_backdrop.visible = false
	map_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (ev as InputEventMouseButton).pressed:
			_request_toggle_world_map()
	)
	root.add_child(map_backdrop)

	map_modal_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 18, 1, 18, 16, 14)
	map_modal = PanelContainer.new()
	map_modal.add_theme_stylebox_override("panel", map_modal_box)
	map_modal.set_anchors_preset(Control.PRESET_CENTER)
	map_modal.grow_horizontal = Control.GROW_DIRECTION_BOTH
	map_modal.grow_vertical = Control.GROW_DIRECTION_BOTH
	map_modal.custom_minimum_size = Vector2(588, 396)
	map_modal.visible = false
	root.add_child(map_modal)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_modal.add_child(mv)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	mv.add_child(hdr)

	var htv := VBoxContainer.new()
	htv.add_theme_constant_override("separation", 1)
	htv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(htv)

	map_title_lbl = Label.new()
	map_title_lbl.text = "Bản đồ Cổ trấn Huy Châu"
	map_title_lbl.add_theme_font_size_override("font_size", 14)
	map_title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	htv.add_child(map_title_lbl)

	map_sub_lbl = Label.new()
	map_sub_lbl.text = "Nhấp điểm đánh dấu hoặc chọn khu vực để dịch chuyển · [V/Esc] đóng"
	map_sub_lbl.add_theme_font_size_override("font_size", 10)
	map_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	htv.add_child(map_sub_lbl)

	btn_map_close = _reg(ThemeTokens.make_btn("Đóng [V]", 11, 12, 5, 14))
	(btn_map_close["btn"] as Button).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(btn_map_close["btn"] as Button).pressed.connect(func(): _request_toggle_world_map())
	hdr.add_child(btn_map_close["btn"])

	map_div = ColorRect.new()
	map_div.custom_minimum_size = Vector2(0, 1)
	mv.add_child(map_div)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(body)

	var frame := PanelContainer.new()
	map_frame_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 5, 5)
	frame.add_theme_stylebox_override("panel", map_frame_box)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(frame)

	minimap_expanded = MinimapWidget.new()
	minimap_expanded.custom_minimum_size = Vector2(304, 304)
	minimap_expanded.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minimap_expanded.size_flags_vertical = Control.SIZE_EXPAND_FILL
	minimap_expanded.zone_clicked.connect(func(idx: int): _request_fast_travel(idx))
	frame.add_child(minimap_expanded)

	var rcol := VBoxContainer.new()
	rcol.custom_minimum_size = Vector2(226, 0)
	rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rcol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rcol.add_theme_constant_override("separation", 6)
	body.add_child(rcol)

	map_zones_hdr = Label.new()
	map_zones_hdr.text = "DỊCH CHUYỂN NHANH"
	map_zones_hdr.add_theme_font_size_override("font_size", 10)
	map_zones_hdr.autowrap_mode = TextServer.AUTOWRAP_OFF
	rcol.add_child(map_zones_hdr)

	map_zones_scroll = ScrollContainer.new()
	map_zones_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	map_zones_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	map_zones_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_zones_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rcol.add_child(map_zones_scroll)

	map_zones_vbox = VBoxContainer.new()
	map_zones_vbox.add_theme_constant_override("separation", 5)
	map_zones_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_zones_scroll.add_child(map_zones_vbox)

	var leg := HBoxContainer.new()
	leg.add_theme_constant_override("separation", 10)
	rcol.add_child(leg)
	for item in [
		[Color(0.18, 0.86, 0.78), "Thuyền"],
		[Color(0.22, 0.88, 0.48), "Cửa mở"],
		[Color(0.96, 0.44, 0.22), "Cửa đóng"],
	]:
		var li := HBoxContainer.new()
		li.add_theme_constant_override("separation", 4)
		var sw := ColorRect.new()
		sw.color = item[0]
		sw.custom_minimum_size = Vector2(7, 7)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		li.add_child(sw)
		var ll := Label.new()
		ll.text = item[1]
		ll.add_theme_font_size_override("font_size", 9)
		ll.autowrap_mode = TextServer.AUTOWRAP_OFF
		legend_lbls.append(ll)
		li.add_child(ll)
		leg.add_child(li)


func _build_reader_overlay() -> void:
	reader_backdrop = ColorRect.new()
	reader_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	reader_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	reader_backdrop.visible = false
	reader_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (ev as InputEventMouseButton).pressed:
			_request_close_reader()
	)
	root.add_child(reader_backdrop)

	reader_modal_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 18, 1, 22, 18, 14)
	reader_modal = PanelContainer.new()
	reader_modal.add_theme_stylebox_override("panel", reader_modal_box)
	reader_modal.set_anchors_preset(Control.PRESET_CENTER)
	reader_modal.grow_horizontal = Control.GROW_DIRECTION_BOTH
	reader_modal.grow_vertical = Control.GROW_DIRECTION_BOTH
	reader_modal.custom_minimum_size = Vector2(420, 0)
	reader_modal.visible = false
	root.add_child(reader_modal)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_modal.add_child(rv)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 10)
	rv.add_child(rh)

	reader_accent_bar = ColorRect.new()
	reader_accent_bar.custom_minimum_size = Vector2(3, 22)
	reader_accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(reader_accent_bar)

	reader_title_lbl = Label.new()
	reader_title_lbl.add_theme_font_size_override("font_size", 15)
	reader_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(reader_title_lbl)

	reader_div = ColorRect.new()
	reader_div.custom_minimum_size = Vector2(0, 1)
	rv.add_child(reader_div)

	reader_scroll = ScrollContainer.new()
	reader_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reader_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	reader_scroll.custom_minimum_size = Vector2(380, 120)
	reader_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_child(reader_scroll)

	reader_body_lbl = Label.new()
	reader_body_lbl.add_theme_font_size_override("font_size", 12)
	reader_body_lbl.add_theme_constant_override("line_spacing", 4)
	reader_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_scroll.add_child(reader_body_lbl)

	var rf := HBoxContainer.new()
	rv.add_child(rf)
	var rsp := Control.new()
	rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rf.add_child(rsp)
	btn_reader_close = _reg(ThemeTokens.make_btn("Đóng [E/Esc]", 11, 14, 6, 14))
	(btn_reader_close["btn"] as Button).pressed.connect(func(): _request_close_reader())
	rf.add_child(btn_reader_close["btn"])


func _reg(e: Dictionary) -> Dictionary:
	var b: Button = e["btn"]
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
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


func _request_toggle_world_map() -> void:
	if host and host.has_method("hud_toggle_world_map"):
		host.hud_toggle_world_map()


func _request_fast_travel(idx: int) -> void:
	if host and host.has_method("hud_fast_travel"):
		host.hud_fast_travel(idx)


func _request_close_reader() -> void:
	if host and host.has_method("hud_close_reader"):
		host.hud_close_reader()


func _split_prompt(raw: String) -> Dictionary:
	if raw.begins_with("["):
		var close_idx := raw.find("] ")
		if close_idx > 1:
			return {"key": raw.substr(1, close_idx - 1), "text": raw.substr(close_idx + 2)}
	return {"key": "E", "text": raw}


func setup_world_map(map_shapes: Dictionary, zones: Array) -> void:
	_zones_data = zones.duplicate(true)
	if minimap_compact:
		minimap_compact.setup(map_shapes, zones, false)
	if minimap_expanded:
		minimap_expanded.setup(map_shapes, zones, true)
	_rebuild_zone_buttons()
	_style_zone_buttons(ThemeTokens.palette(hud_theme))
	_update_zone_distances(_last_player_pos)


func _rebuild_zone_buttons() -> void:
	if map_zones_vbox == null:
		return
	for ch in map_zones_vbox.get_children():
		ch.queue_free()
	zone_entries.clear()

	for i in range(_zones_data.size()):
		var z: Dictionary = _zones_data[i]
		var zname := str(z.get("name", z.get("short", "Khu " + str(i + 1))))
		var zp_arr: Array = z.get("pos", [0, 0, 0])
		var zp := Vector3(float(zp_arr[0]), float(zp_arr[1]), float(zp_arr[2]))

		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sn := ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 9, 5)
		var sh := ThemeTokens.make_box(Color.WHITE, Color.GRAY, 12, 1, 9, 5)
		b.add_theme_stylebox_override("normal", sn)
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("pressed", sh)
		var idx := i
		b.pressed.connect(func(): _request_fast_travel(idx))
		map_zones_vbox.add_child(b)

		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 9)
		margin.add_theme_constant_override("margin_right", 9)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(margin)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(row)

		var badge_pc := PanelContainer.new()
		var badge_box := ThemeTokens.make_box(Color.WHITE, Color(0, 0, 0, 0), 9, 0, 5, 1)
		badge_pc.add_theme_stylebox_override("panel", badge_box)
		badge_pc.custom_minimum_size = Vector2(20, 20)
		badge_pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_lbl := Label.new()
		badge_lbl.text = str(i + 1)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge_lbl.add_theme_font_size_override("font_size", 10)
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_pc.add_child(badge_lbl)
		row.add_child(badge_pc)

		var name_lbl := Label.new()
		name_lbl.text = zname
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)

		var dist_lbl := Label.new()
		dist_lbl.text = "--"
		dist_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dist_lbl.add_theme_font_size_override("font_size", 10)
		dist_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		dist_lbl.custom_minimum_size = Vector2(30, 0)
		dist_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dist_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dist_lbl)

		zone_entries.append({
			"btn": b,
			"n": sn,
			"h": sh,
			"badge_box": badge_box,
			"badge_lbl": badge_lbl,
			"name_lbl": name_lbl,
			"dist_lbl": dist_lbl,
			"idx": i,
			"pos": zp,
			"last_m": -1,
		})


func _style_zone_buttons(p: Dictionary) -> void:
	var act_txt: Color = p["btn_active_text"]
	var theme_key: Color = p["text"]
	for ze in zone_entries:
		var is_act := (int(ze["idx"]) == active_zone_idx)
		if ze.has("_s_act") and bool(ze["_s_act"]) == is_act and (ze["_s_fg"] as Color) == theme_key:
			continue
		ze["_s_act"] = is_act
		ze["_s_fg"] = theme_key
		var sn: StyleBoxFlat = ze["n"]
		var sh: StyleBoxFlat = ze["h"]
		var bb: StyleBoxFlat = ze["badge_box"]
		var bl: Label = ze["badge_lbl"]
		var nl: Label = ze["name_lbl"]
		var dl: Label = ze["dist_lbl"]
		if not nl.has_theme_color_override("font_color"):
			nl.add_theme_color_override("font_color", Color.WHITE)
		if is_act:
			sn.bg_color = p["btn_active"]
			sn.border_color = p["btn_active"]
			sh.bg_color = p["btn_active"]
			sh.border_color = p["btn_active"]
			bb.bg_color = Color(act_txt.r, act_txt.g, act_txt.b, 0.22)
			bl.add_theme_color_override("font_color", act_txt)
			nl.self_modulate = act_txt
			dl.add_theme_color_override("font_color", Color(act_txt.r, act_txt.g, act_txt.b, 0.88))
		else:
			sn.bg_color = p["card_item_bg"]
			sn.border_color = p["card_item_border"]
			sh.bg_color = p["btn_hover"]
			sh.border_color = p["panel_border"]
			bb.bg_color = p["keycap_bg"]
			bl.add_theme_color_override("font_color", p["accent"])
			nl.self_modulate = p["text"]
			dl.add_theme_color_override("font_color", p["text_muted"])


func _update_zone_distances(p_pos: Vector3) -> void:
	for ze in zone_entries:
		var zp: Vector3 = ze["pos"]
		var d := int(round(Vector2(p_pos.x - zp.x, p_pos.z - zp.z).length()))
		if d != int(ze["last_m"]):
			ze["last_m"] = d
			(ze["dist_lbl"] as Label).text = "%dm" % d


func update_minimap(player_pos: Vector3, player_yaw: float, boat_pos: Vector3, doors_state: Array, fade_alpha: float) -> void:
	_last_player_pos = player_pos
	_last_player_yaw = player_yaw
	_last_boat_pos = boat_pos
	_last_doors_state = doors_state
	_last_fade_alpha = clampf(fade_alpha, 0.0, 1.0)

	if fade_rect:
		var c := fade_rect.color
		fade_rect.color = Color(c.r, c.g, c.b, _last_fade_alpha)
		fade_rect.visible = _last_fade_alpha > 0.004

	if minimap_compact:
		minimap_compact.active_zone_idx = active_zone_idx
		minimap_compact.update_state(player_pos, player_yaw, boat_pos, doors_state, hud_theme)
	if minimap_expanded and world_map_open:
		minimap_expanded.active_zone_idx = active_zone_idx
		minimap_expanded.update_state(player_pos, player_yaw, boat_pos, doors_state, hud_theme)
		_update_zone_distances(player_pos)


func set_world_map_open(open: bool) -> void:
	world_map_open = open
	if map_backdrop:
		map_backdrop.visible = open
	if map_modal:
		map_modal.visible = open
	if open and minimap_expanded:
		minimap_expanded.active_zone_idx = active_zone_idx
		minimap_expanded.update_state(_last_player_pos, _last_player_yaw, _last_boat_pos, _last_doors_state, hud_theme)
		_update_zone_distances(_last_player_pos)
	_refresh_overlay_visibility()


func show_reader(title: String, body: String) -> void:
	if title.is_empty():
		reader_open = false
		if reader_backdrop:
			reader_backdrop.visible = false
		if reader_modal:
			reader_modal.visible = false
		_refresh_overlay_visibility()
		return
	reader_open = true
	reader_title_lbl.text = title
	reader_body_lbl.text = body
	var max_sh := minf(260.0, maxf(96.0, _last_vs.y - 220.0))
	var est_lines := maxi(3, int(ceil(float(body.length()) / 48.0)) + body.count("\n"))
	reader_scroll.custom_minimum_size = Vector2(minf(380.0, maxf(240.0, _last_vs.x - 88.0)), clampf(float(est_lines) * 20.0 + 14.0, 96.0, max_sh))
	if reader_backdrop:
		reader_backdrop.visible = true
	if reader_modal:
		reader_modal.visible = true
	_refresh_overlay_visibility()


func _refresh_overlay_visibility() -> void:
	var show_reticle := (_last_vm == 0 or _last_vm == 1) and (not _last_collapsed) and (not world_map_open) and (not reader_open)
	if crosshair_halo:
		crosshair_halo.visible = show_reticle
	if crosshair:
		crosshair.visible = show_reticle
	if crosshair_ring:
		crosshair_ring.visible = show_reticle and _last_has_interact
	if interact_pill:
		interact_pill.visible = (not _last_collapsed) and (not world_map_open) and (not reader_open) and (not _last_prompt_text.is_empty())
	if state_chip:
		state_chip.visible = (not _last_collapsed) and (not world_map_open) and (not reader_open) and (not _last_state_text.is_empty())
	if minimap_card:
		minimap_card.visible = (not _last_collapsed) and (not world_map_open) and (not reader_open)


func _update_crosshair_style(p: Dictionary) -> void:
	if crosshair == null or crosshair_ring == null:
		return
	var active := _last_has_interact
	var sz := 6.0 if active else 4.0
	var half := sz * 0.5
	crosshair.offset_left = -half
	crosshair.offset_top = -half
	crosshair.offset_right = half
	crosshair.offset_bottom = half
	if crosshair_halo:
		var hhalf := 5.0 if active else 4.0
		crosshair_halo.offset_left = -hhalf
		crosshair_halo.offset_top = -hhalf
		crosshair_halo.offset_right = hhalf
		crosshair_halo.offset_bottom = hhalf
		crosshair_halo_box.bg_color = Color(0.05, 0.05, 0.08, 0.72 if active else (0.56 if _last_vm == 0 else 0.46))
	if active:
		crosshair.color = Color(1.0, 0.94, 0.78, 1.0)
	else:
		crosshair.color = Color(1.0, 0.99, 0.96, 0.92 if _last_vm == 0 else 0.80)
	var gold: Color = p["accent_gold"]
	crosshair_ring_box.border_color = Color(gold.r, gold.g, gold.b, 0.92)


func apply_theme(theme_id: int) -> void:
	hud_theme = theme_id
	var p := ThemeTokens.palette(theme_id)
	for bx in [header_box, rail_box, pop_box, stats_box, status_box, minimap_card_box]:
		bx.bg_color = p["panel_bg"]
		bx.border_color = p["panel_border"]
		bx.shadow_color = p["shadow"]
	for mbx in [map_modal_box, reader_modal_box]:
		mbx.bg_color = p["modal_bg"]
		mbx.border_color = p["panel_border"]
		mbx.shadow_color = p["shadow"]
	map_frame_box.bg_color = p["panel_alt"]
	map_frame_box.border_color = p["panel_border"]
	interact_box.bg_color = p["prompt_bg"]
	interact_box.border_color = p["accent_gold"]
	interact_box.shadow_color = p["shadow"]
	interact_key_box.bg_color = p["btn_active"]
	interact_key_lbl.add_theme_color_override("font_color", p["btn_active_text"])
	interact_lbl.add_theme_color_override("font_color", p["text"])
	state_chip_box.bg_color = p["panel_bg"]
	state_chip_box.border_color = p["panel_border"]
	state_chip_box.shadow_color = p["shadow"]
	state_chip_lbl.add_theme_color_override("font_color", p["text_muted"])

	map_backdrop.color = p["overlay_dim"]
	reader_backdrop.color = p["overlay_dim"]
	var fc: Color = p["fade_col"]
	fade_rect.color = Color(fc.r, fc.g, fc.b, _last_fade_alpha)

	ds_badge_box.bg_color = p["badge_bg"]
	ds_badge_lbl.add_theme_color_override("font_color", p["accent"])
	header_title.add_theme_color_override("font_color", p["accent"])
	header_ver_lbl.add_theme_color_override("font_color", p["text_muted"])
	pop_hw_lbl.add_theme_color_override("font_color", p["accent"])
	pop_ver_lbl.add_theme_color_override("font_color", p["text_muted"])
	pop_time_val.add_theme_color_override("font_color", p["text_muted"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	status_lbl.add_theme_color_override("font_color", p["text"])
	map_title_lbl.add_theme_color_override("font_color", p["accent"])
	map_sub_lbl.add_theme_color_override("font_color", p["text_muted"])
	map_zones_hdr.add_theme_color_override("font_color", p["text_muted"])
	map_div.color = p["hairline"]
	for ll in legend_lbls:
		ll.add_theme_color_override("font_color", p["text_muted"])
	reader_accent_bar.color = p["accent_gold"]
	reader_title_lbl.add_theme_color_override("font_color", p["accent"])
	reader_div.color = p["hairline"]
	reader_body_lbl.add_theme_color_override("font_color", p["text"])

	for l in pop_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in pop_divs:
		d.color = p["hairline"]
	for sl in [pop_time_sl, pop_vol_sl, pop_sens_sl]:
		ThemeTokens.style_touch_slider(sl, p)
	for sc in [pop_scroll, map_zones_scroll, reader_scroll]:
		ThemeTokens.style_vscrollbar(sc, p)
	_update_crosshair_style(p)
	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		ThemeTokens.style_btn(e, p, bool(e["active"]))
	_style_zone_buttons(p)
	if minimap_compact:
		minimap_compact.hud_theme = theme_id
		minimap_compact.queue_redraw()
	if minimap_expanded:
		minimap_expanded.hud_theme = theme_id
		minimap_expanded.queue_redraw()
	(btn_theme["btn"] as Button).text = "UI: Sakura" if theme_id == 0 else "UI: Tối"


func apply_safe_area(_insets: Vector4, vs: Vector2) -> void:
	_last_vs = vs
	stats_pill.position = Vector2(70, 56)
	if popover and pop_scroll and pop_vbox:
		var reserve_bottom := 54.0 if _last_collapsed else 208.0
		var max_h := maxf(160.0, vs.y - 56.0 - reserve_bottom)
		var content_h := pop_vbox.get_combined_minimum_size().y + 28.0
		var target_h := minf(max_h, content_h)
		pop_scroll.custom_minimum_size = Vector2(0, maxf(100.0, target_h - 24.0))
		popover.offset_left = -296
		popover.offset_right = -12
		popover.offset_top = 56
		popover.offset_bottom = 56 + target_h
	if minimap_card:
		var mm_rx := -108 if _last_touch_vis else -14
		minimap_card.offset_right = mm_rx
		minimap_card.offset_left = mm_rx
		minimap_card.offset_bottom = -14
		minimap_card.offset_top = -14
	if map_modal:
		var mw := minf(588.0, maxf(460.0, vs.x - 36.0))
		var mh := minf(396.0, maxf(330.0, vs.y - 36.0))
		map_modal.custom_minimum_size = Vector2(mw, mh)
	if reader_modal:
		var rw := minf(440.0, maxf(300.0, vs.x - 48.0))
		reader_modal.custom_minimum_size = Vector2(rw, 0)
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
	var vm: int = int(st.get("view_mode", 0))
	var collapsed: bool = bool(st.get("collapsed", false))
	var show_touch: bool = bool(st.get("show_touch", false))
	var raw_prompt: String = str(st.get("interact_prompt", ""))
	var is_crouching: bool = bool(st.get("is_crouching", false))
	var is_seated: bool = bool(st.get("is_seated", false))
	var in_boat: bool = bool(st.get("in_boat", false))
	var map_open: bool = bool(st.get("world_map_open", world_map_open))
	var zidx: int = int(st.get("active_zone_idx", active_zone_idx))

	_last_vm = vm
	_last_collapsed = collapsed

	if zidx != active_zone_idx:
		active_zone_idx = zidx
		_style_zone_buttons(p)
		if minimap_compact:
			minimap_compact.active_zone_idx = active_zone_idx
		if minimap_expanded:
			minimap_expanded.active_zone_idx = active_zone_idx

	if map_open != world_map_open:
		set_world_map_open(map_open)

	rail_panel.visible = not collapsed
	status_pill.visible = not collapsed
	popover.visible = panel_open and not collapsed
	var hide_txt := "Mở" if collapsed else "H"
	if (btn_hide["btn"] as Button).text != hide_txt:
		(btn_hide["btn"] as Button).text = hide_txt

	var pn := str(st.get("preset_name", ""))
	var st_txt := "%s · WASD · E Tương tác · C Ngồi · V Bản đồ · Tab · 1–6 · N · T · H" % pn
	if status_lbl.text != st_txt:
		status_lbl.text = st_txt
	if ds_badge_lbl.text != profile.display_server:
		ds_badge_lbl.text = profile.display_server

	for m in mode_btns:
		ThemeTokens.style_btn(mode_btns[m], p, int(m) == vm)
	for i in range(preset_btns.size()):
		ThemeTokens.style_btn(preset_btns[i], p, i == int(st.get("preset_idx", -1)))

	var n: float = float(st.get("night", 0.08))
	if not pop_time_sl.is_dragging():
		pop_time_sl.set_value_no_signal(n)
		var nt_txt := "%d%%" % int(round(n * 100.0))
		if pop_time_val.text != nt_txt:
			pop_time_val.text = nt_txt
	var sun_txt := "Đêm" if n > 0.5 else "Sáng"
	if (btn_sun["btn"] as Button).text != sun_txt:
		(btn_sun["btn"] as Button).text = sun_txt
	var auto_on := bool(st.get("auto_tour", false))
	ThemeTokens.style_btn(btn_auto, p, auto_on)
	var auto_icon := ThemeTokens.get_ui_icon("pause" if auto_on else "play")
	if (btn_auto["btn"] as Button).icon != auto_icon:
		(btn_auto["btn"] as Button).icon = auto_icon
	ThemeTokens.style_btn(btn_menu, p, panel_open)
	ThemeTokens.style_btn(btn_map_pill, p, world_map_open)
	var hq := bool(st.get("high_quality", true))
	ThemeTokens.style_btn(btn_gfx, p, hq)
	var gfx_txt := "Đồ họa: Cao" if hq else "Đồ họa: Nhẹ"
	if (btn_gfx["btn"] as Button).text != gfx_txt:
		(btn_gfx["btn"] as Button).text = gfx_txt
	var aud_txt := "Âm: Tắt" if bool(st.get("audio_muted", false)) else "Âm: Bật"
	if (btn_audio["btn"] as Button).text != aud_txt:
		(btn_audio["btn"] as Button).text = aud_txt
	if not pop_vol_sl.is_dragging():
		pop_vol_sl.set_value_no_signal(float(st.get("volume", 0.75)))
	if not pop_sens_sl.is_dragging():
		pop_sens_sl.set_value_no_signal(float(st.get("mouse_sens", 0.0044)))
	ThemeTokens.style_btn(btn_touch, p, show_touch)
	ThemeTokens.style_btn(btn_fps_tog, p, bool(st.get("stats_visible", false)))
	stats_pill.visible = bool(st.get("stats_visible", false)) and not collapsed

	var sc_key := int(round(float(st.get("render_scale", 1.0)) * 100.0))
	for k in scale_btns:
		ThemeTokens.style_btn(scale_btns[k], p, int(k) == sc_key)
	for k in fps_btns:
		ThemeTokens.style_btn(fps_btns[k], p, int(k) == int(st.get("fps_cap", 0)))

	var touch_vis := show_touch and (vm != 2) and not collapsed and (not world_map_open) and (not reader_open)
	_last_touch_vis = touch_vis
	joystick.visible = touch_vis
	(btn_jump["btn"] as Button).visible = touch_vis
	(btn_sprint["btn"] as Button).visible = touch_vis
	var sp_txt := "Chạy: Bật" if bool(st.get("touch_sprint", false)) else "Chạy"
	if (btn_sprint["btn"] as Button).text != sp_txt:
		(btn_sprint["btn"] as Button).text = sp_txt
	ThemeTokens.style_btn(btn_sprint, p, bool(st.get("touch_sprint", false)))
	if minimap_card:
		var mm_rx := -108 if touch_vis else -14
		minimap_card.offset_right = mm_rx
		minimap_card.offset_left = mm_rx

	# Context interact prompt pill & crosshair reticle
	var eff_prompt := raw_prompt
	if eff_prompt.is_empty():
		if in_boat:
			eff_prompt = "[E] Rời thuyền"
		elif is_seated:
			eff_prompt = "[E] Đứng dậy"
	_last_has_interact = not raw_prompt.is_empty()
	_last_prompt_text = eff_prompt
	if not eff_prompt.is_empty():
		var parts := _split_prompt(eff_prompt)
		var pk := str(parts["key"])
		var pt := str(parts["text"])
		if interact_key_lbl.text != pk:
			interact_key_lbl.text = pk
		if interact_lbl.text != pt:
			interact_lbl.text = pt

	var chips: PackedStringArray = []
	if is_crouching:
		chips.append("[C] Ngồi")
	if in_boat:
		chips.append("Đang chèo thuyền")
	elif is_seated:
		chips.append("Đang ngồi nghỉ")
	_last_state_text = " · ".join(chips)
	if state_chip_lbl.text != _last_state_text:
		state_chip_lbl.text = _last_state_text

	_update_crosshair_style(p)
	_refresh_overlay_visibility()


func set_stats_text(txt: String) -> void:
	stats_lbl.text = txt


func toggle_panel() -> void:
	panel_open = not panel_open
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	host.hud_request_sync()
