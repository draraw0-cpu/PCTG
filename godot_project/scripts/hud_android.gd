class_name HudAndroid
extends RefCounted

## Flagship Android Mobile-Game HUD (true physical dp layout: 1 unit = 1 dp)
## - Zero Unicode emoji/glyph hacks: unified 96x96 vector icons from res://assets/icons/ui/
## - Landscape (~890-916 x 400-412 dp): floating brand pill + 4x 44dp circular top-right buttons,
##   132dp dynamic joystick, ergonomic Jump (72dp) / Run (52dp) / Camera pill thumb arc,
##   sleek Tour-mode bottom pill (>88% open 3D world), centered 2-column modal (<=620x324dp)
## - Portrait (~400-412 x 890-916 dp): compact 42dp top-right buttons, ellipsized brand pill,
##   1-column bottom sheet with horizontal preset scroll & styled 5px pill scrollbar
## - Full safe-area inset handling, Sakura light / Midnight dark WCAG AA+ icon+text tinting

const ICON_DIR := "res://assets/icons/ui/"

var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false

var _icon_cache: Dictionary = {}
var _last_insets: Vector4 = Vector4.ZERO
var _last_vs: Vector2 = Vector2(916.0, 412.0)
var _last_night: float = 0.08
var _sheet_layout_mode: int = -1  # -1 unset, 0 portrait, 1 landscape
var _is_portrait_ui: bool = false
var _presets_data: Array = []

# Top-left floating brand/scene pill
var scene_pill: PanelContainer
var scene_box: StyleBoxFlat
var scene_logo: PanelContainer
var scene_lbl: Label
var scene_chevron: TextureRect

# Top-right circular floating buttons
var top_right: HBoxContainer

# Telemetry pill
var stats_pill: PanelContainer
var stats_box: StyleBoxFlat
var stats_lbl: Label

# Bottom-center Tour pill
var tour_pill: PanelContainer
var tour_box: StyleBoxFlat
var tour_div: ColorRect

# Modal backdrop + responsive sheet
var modal_backdrop: ColorRect
var bottom_sheet: PanelContainer
var sheet_box: StyleBoxFlat
var sheet_vbox: VBoxContainer
var sheet_cols: BoxContainer
var sheet_left_col: VBoxContainer
var sheet_right_col: VBoxContainer
var sheet_vdiv: ColorRect
var sheet_hdiv_mid: ColorRect
var sheet_preset_lbl: Label
var sheet_right_lbl: Label
var preset_grid: GridContainer
var preset_scroll: ScrollContainer
var preset_hrow: HBoxContainer
var sheet_title: Label
var sheet_labels: Array[Label] = []
var sheet_divs: Array[ColorRect] = []
var sheet_time_sl: HSlider
var sheet_time_val: Label

# Touch controls
var joystick: TouchJoystick
var jump_icon_rect: TextureRect
var jump_lbl: Label
var auto_icon_rect: TextureRect
var auto_lbl: Label
var tour_sheet_icon_rect: TextureRect
var tour_sheet_lbl: Label

# Registered buttons
var all_btns: Array[Dictionary] = []
var floating_btns: Array[Dictionary] = []
var preset_btns: Array[Dictionary] = []
var scale_btns: Dictionary = {}
var tour_mode_btns: Dictionary = {}

var btn_sun: Dictionary
var btn_rotate: Dictionary
var btn_gear: Dictionary
var btn_hide: Dictionary
var btn_sheet_close: Dictionary
var btn_auto: Dictionary
var btn_gfx: Dictionary
var btn_audio: Dictionary
var btn_theme: Dictionary
var btn_haptic: Dictionary
var btn_rotate_modal: Dictionary
var btn_fps_tog: Dictionary
var btn_jump: Dictionary
var btn_sprint: Dictionary
var btn_mode_cycle: Dictionary
var btn_sheet_from_tour: Dictionary


func _load_icon(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name] as Texture2D
	var path := ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_icon_cache[icon_name] = tex
		return tex
	_icon_cache[icon_name] = null
	return null


func _make_icon_rect(icon_name: String, sz: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _load_icon(icon_name)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


func _make_icon_btn(icon_name: String, sz: int, icon_pad: int, is_floating: bool = false, accent_icon: bool = false) -> Dictionary:
	var e := ThemeTokens.make_btn("", 12, icon_pad, icon_pad, int(ceil(float(sz) * 0.5)))
	var b: Button = e["btn"]
	b.icon = _load_icon(icon_name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	e["accent_icon"] = accent_icon
	e["floating"] = is_floating
	e["custom_icon_color"] = null
	if is_floating:
		_enable_shadow(e, 6, 2.0)
		floating_btns.append(e)
	return _reg(e)


func _make_label_icon_btn(text: String, icon_name: String, fsize: int, pad_x: int, pad_y: int, radius: int, icon_sz: int = 16, sep: int = 6, is_floating: bool = false, accent_icon: bool = false) -> Dictionary:
	var e := ThemeTokens.make_btn(text, fsize, pad_x, pad_y, radius)
	var b: Button = e["btn"]
	b.icon = _load_icon(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", icon_sz)
	b.add_theme_constant_override("h_separation", sep)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = false
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	e["accent_icon"] = accent_icon
	e["floating"] = is_floating
	e["custom_icon_color"] = null
	if is_floating:
		_enable_shadow(e, 6, 2.0)
		floating_btns.append(e)
	return _reg(e)


func _enable_shadow(e: Dictionary, shadow_sz: int, offset_y: float) -> void:
	for k in ["n", "h"]:
		var sb: StyleBoxFlat = e[k]
		sb.shadow_size = shadow_sz
		sb.shadow_offset = Vector2(0.0, offset_y)


func _set_btn_radius_pad(e: Dictionary, sz: int, icon_pad: int) -> void:
	var b: Button = e["btn"]
	b.custom_minimum_size = Vector2(sz, sz)
	var rad := int(ceil(float(sz) * 0.5))
	e["radius"] = rad
	e["px"] = icon_pad
	e["py"] = icon_pad
	for k in ["n", "h"]:
		var sb: StyleBoxFlat = e[k]
		sb.set_corner_radius_all(rad)
		sb.content_margin_left = icon_pad
		sb.content_margin_right = icon_pad
		sb.content_margin_top = icon_pad
		sb.content_margin_bottom = icon_pad


func _reg(e: Dictionary) -> Dictionary:
	if not e.has("accent_icon"):
		e["accent_icon"] = false
	if not e.has("custom_icon_color"):
		e["custom_icon_color"] = null
	(e["btn"] as Button).focus_mode = Control.FOCUS_NONE
	all_btns.append(e)
	return e


func _style_entry(e: Dictionary, p: Dictionary, is_active: bool) -> void:
	ThemeTokens.style_btn(e, p, is_active)
	var b: Button = e["btn"]
	var ic: Color = p["btn_active_text"] if is_active else p["text"]
	var custom_col: Variant = e.get("custom_icon_color", null)
	if custom_col != null and not is_active:
		ic = custom_col
	elif bool(e.get("accent_icon", false)) and not is_active:
		ic = p["accent"]
	for ck in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(ck, ic)
	if bool(e.get("floating", false)):
		for k in ["n", "h"]:
			(e[k] as StyleBoxFlat).shadow_color = p["shadow"]


func _tint_sun_btn(p: Dictionary, night_val: float) -> void:
	var is_night := night_val > 0.5
	var b: Button = btn_sun["btn"]
	b.icon = _load_icon("sun" if is_night else "moon")
	btn_sun["custom_icon_color"] = p["sun"] if is_night else p["night"]
	_style_entry(btn_sun, p, false)


func _tint_jump_visuals(p: Dictionary) -> void:
	if jump_icon_rect:
		jump_icon_rect.modulate = p["btn_active_text"]
	if jump_lbl:
		jump_lbl.add_theme_color_override("font_color", p["btn_active_text"])


func _tint_auto_visuals(p: Dictionary, is_active: bool) -> void:
	var c: Color = p["btn_active_text"] if is_active else p["text"]
	if auto_icon_rect:
		auto_icon_rect.modulate = p["btn_active_text"] if is_active else p["accent"]
	if auto_lbl:
		auto_lbl.add_theme_color_override("font_color", c)


func _tint_tour_sheet_visuals(p: Dictionary) -> void:
	if tour_sheet_icon_rect:
		tour_sheet_icon_rect.modulate = p["accent"]
	if tour_sheet_lbl:
		tour_sheet_lbl.add_theme_color_override("font_color", p["text"])


func _lbl(txt: String, fsize: int = 11) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fsize)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_labels.append(l)
	return l


func _hdiv() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_divs.append(r)
	return r


func _vdiv(min_h: float = 0.0) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(1, min_h)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_divs.append(r)
	return r


func _on_orient_toggle() -> void:
	host.hud_haptic()
	if host.has_method("hud_toggle_orientation"):
		host.hud_toggle_orientation()


func build(p_host: Node, p_root: Control, p_profile: OsProfile, presets: Array) -> void:
	host = p_host
	root = p_root
	profile = p_profile
	_presets_data = presets

	# 1) Top-left floating brand/scene pill (44dp tall, radius 22, whole pill tappable)
	scene_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 22, 1, 8, 6, 8, Color(0, 0, 0, 0.2))
	scene_box.content_margin_left = 8
	scene_box.content_margin_right = 14
	scene_box.content_margin_top = 0
	scene_box.content_margin_bottom = 0
	scene_pill = PanelContainer.new()
	scene_pill.add_theme_stylebox_override("panel", scene_box)
	scene_pill.custom_minimum_size = Vector2(128, 44)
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
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_pill.add_child(sh)

	scene_logo = ThemeTokens.make_logo_rect(28)
	sh.add_child(scene_logo)

	scene_lbl = Label.new()
	scene_lbl.text = "Cổ trấn Huy Châu"
	scene_lbl.add_theme_font_size_override("font_size", 13)
	scene_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scene_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scene_lbl.clip_text = true
	scene_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	scene_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(scene_lbl)

	scene_chevron = _make_icon_rect("chevron_down", 16)
	sh.add_child(scene_chevron)

	# 2) Top-right 4 crisp circular icon buttons (44dp landscape / 42dp portrait)
	top_right = HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 8)
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_right)

	btn_sun = _make_icon_btn("moon", 44, 11, true, false)
	(btn_sun["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_day_night()
	)
	top_right.add_child(btn_sun["btn"])

	btn_rotate = _make_icon_btn("rotate", 44, 11, true, false)
	(btn_rotate["btn"] as Button).pressed.connect(_on_orient_toggle)
	top_right.add_child(btn_rotate["btn"])

	btn_gear = _make_icon_btn("settings", 44, 11, true, false)
	(btn_gear["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		toggle_panel()
	)
	top_right.add_child(btn_gear["btn"])

	btn_hide = _make_icon_btn("eye", 44, 11, true, false)
	(btn_hide["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_collapse()
	)
	top_right.add_child(btn_hide["btn"])

	# Telemetry pill
	stats_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 14, 1, 10, 5, 6, Color(0, 0, 0, 0.16))
	stats_pill = PanelContainer.new()
	stats_pill.add_theme_stylebox_override("panel", stats_box)
	stats_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_pill.visible = false
	stats_lbl = Label.new()
	stats_lbl.add_theme_font_size_override("font_size", 11)
	stats_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_pill.add_child(stats_lbl)
	root.add_child(stats_pill)

	# 3) Bottom-center sleek Tour-mode pill (>88% pure unobstructed 3D world)
	tour_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 26, 1, 6, 6, 10, Color(0, 0, 0, 0.22))
	tour_pill = PanelContainer.new()
	tour_pill.add_theme_stylebox_override("panel", tour_box)
	tour_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tour_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tour_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tour_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(tour_pill)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tour_pill.add_child(th)

	for pair in [["1P", 0], ["3P", 1], ["Tour", 2]]:
		var e := _reg(ThemeTokens.make_btn(pair[0], 13, 12, 0, 20))
		var mb: Button = e["btn"]
		mb.custom_minimum_size = Vector2(54, 40)
		var mv: int = pair[1]
		mb.pressed.connect(func():
			host.hud_haptic()
			host.hud_set_mode(mv)
		)
		th.add_child(mb)
		tour_mode_btns[mv] = e

	tour_div = ColorRect.new()
	tour_div.custom_minimum_size = Vector2(1, 22)
	tour_div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tour_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(tour_div)

	btn_sheet_from_tour = _reg(ThemeTokens.make_btn("", 13, 14, 0, 20))
	var sftb: Button = btn_sheet_from_tour["btn"]
	sftb.custom_minimum_size = Vector2(126, 40)
	sftb.pressed.connect(func():
		host.hud_haptic()
		toggle_panel()
	)
	var sfv := HBoxContainer.new()
	sfv.set_anchors_preset(Control.PRESET_FULL_RECT)
	sfv.alignment = BoxContainer.ALIGNMENT_CENTER
	sfv.add_theme_constant_override("separation", 6)
	sfv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sftb.add_child(sfv)
	tour_sheet_icon_rect = _make_icon_rect("chevron_up", 16)
	sfv.add_child(tour_sheet_icon_rect)
	tour_sheet_lbl = Label.new()
	tour_sheet_lbl.text = "Góc & Đèn"
	tour_sheet_lbl.add_theme_font_size_override("font_size", 13)
	tour_sheet_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tour_sheet_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sfv.add_child(tour_sheet_lbl)
	th.add_child(sftb)

	# 4) Dynamic Touch Joystick (1P/3P only, 132x132dp)
	joystick = TouchJoystick.new()
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.value_changed.connect(func(v: Vector2): host.hud_set_joy(v))
	root.add_child(joystick)
	joystick.custom_minimum_size = Vector2(132, 132)

	# 5) Ergonomic AAA Thumb Arc (1P/3P only)
	btn_jump = _reg(ThemeTokens.make_btn("", 11, 0, 0, 36))
	btn_jump["floating"] = true
	_enable_shadow(btn_jump, 10, 3.0)
	floating_btns.append(btn_jump)
	var jb: Button = btn_jump["btn"]
	jb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jb.custom_minimum_size = Vector2(72, 72)
	jb.pressed.connect(func():
		host.hud_haptic()
		host.hud_jump()
	)
	var jv := VBoxContainer.new()
	jv.set_anchors_preset(Control.PRESET_FULL_RECT)
	jv.alignment = BoxContainer.ALIGNMENT_CENTER
	jv.add_theme_constant_override("separation", 1)
	jv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jb.add_child(jv)
	jump_icon_rect = _make_icon_rect("jump", 26)
	jv.add_child(jump_icon_rect)
	jump_lbl = Label.new()
	jump_lbl.text = "Nhảy"
	jump_lbl.add_theme_font_size_override("font_size", 11)
	jump_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jump_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jv.add_child(jump_lbl)
	root.add_child(jb)

	btn_sprint = _make_icon_btn("run", 52, 13, true, false)
	var sb: Button = btn_sprint["btn"]
	sb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sb.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_sprint()
	)
	root.add_child(sb)

	btn_mode_cycle = _make_label_icon_btn("1P", "camera", 13, 12, 0, 20, 16, 6, true, true)
	var mcb: Button = btn_mode_cycle["btn"]
	mcb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mcb.custom_minimum_size = Vector2(80, 40)
	mcb.clip_text = false
	mcb.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	mcb.pressed.connect(func():
		host.hud_haptic()
		host.hud_cycle_mode()
	)
	root.add_child(mcb)

	# 6) Lightweight tap-outside backdrop + responsive Modal / Bottom Sheet
	modal_backdrop = ColorRect.new()
	modal_backdrop.color = Color(0.0, 0.0, 0.0, 0.24)
	modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_backdrop.visible = false
	modal_backdrop.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			host.hud_haptic()
			set_panel_open(false)
	)
	root.add_child(modal_backdrop)

	sheet_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 24, 1, 16, 14, 16, Color(0, 0, 0, 0.28))
	bottom_sheet = PanelContainer.new()
	bottom_sheet.add_theme_stylebox_override("panel", sheet_box)
	bottom_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_sheet.visible = false
	root.add_child(bottom_sheet)

	sheet_vbox = VBoxContainer.new()
	sheet_vbox.add_theme_constant_override("separation", 8)
	sheet_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_sheet.add_child(sheet_vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(ThemeTokens.make_logo_rect(24))
	sheet_title = Label.new()
	sheet_title.text = "Góc quay & Cài đặt"
	sheet_title.add_theme_font_size_override("font_size", 14)
	sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(sheet_title)
	btn_sheet_close = _make_icon_btn("close", 40, 11, false, false)
	(btn_sheet_close["btn"] as Button).pressed.connect(func():
		host.hud_haptic()
		set_panel_open(false)
	)
	hdr.add_child(btn_sheet_close["btn"])
	sheet_vbox.add_child(hdr)

	sheet_vbox.add_child(_hdiv())

	# Responsive split container (horizontal 2-col in landscape, vertical 1-col in portrait)
	sheet_cols = BoxContainer.new()
	sheet_cols.vertical = false
	sheet_cols.add_theme_constant_override("separation", 10)
	sheet_cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_vbox.add_child(sheet_cols)

	# Left column: Presets (+ Auto Tour in landscape)
	sheet_left_col = VBoxContainer.new()
	sheet_left_col.add_theme_constant_override("separation", 6)
	sheet_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_cols.add_child(sheet_left_col)

	sheet_preset_lbl = _lbl("Góc quay", 11)
	sheet_left_col.add_child(sheet_preset_lbl)

	preset_grid = GridContainer.new()
	preset_grid.columns = 2
	preset_grid.add_theme_constant_override("h_separation", 8)
	preset_grid.add_theme_constant_override("v_separation", 8)
	preset_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_left_col.add_child(preset_grid)

	preset_scroll = ScrollContainer.new()
	preset_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preset_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preset_scroll.follow_focus = false
	preset_scroll.custom_minimum_size = Vector2(0, 56)
	preset_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_scroll.visible = false
	sheet_left_col.add_child(preset_scroll)

	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_bottom", 8)
	pm.mouse_filter = Control.MOUSE_FILTER_PASS
	preset_scroll.add_child(pm)

	preset_hrow = HBoxContainer.new()
	preset_hrow.add_theme_constant_override("separation", 8)
	preset_hrow.mouse_filter = Control.MOUSE_FILTER_PASS
	pm.add_child(preset_hrow)

	for i in range(presets.size()):
		var pname := str((presets[i] as Dictionary).get("name", "Preset " + str(i + 1)))
		var pe := _reg(ThemeTokens.make_btn(pname, 12, 10, 0, 14))
		var pb: Button = pe["btn"]
		pb.custom_minimum_size = Vector2(0, 42)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.clip_text = true
		pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var idx := i
		pb.pressed.connect(func():
			host.hud_haptic()
			host.hud_select_preset(idx)
			set_panel_open(false)
		)
		preset_grid.add_child(pb)
		preset_btns.append(pe)

	btn_auto = _reg(ThemeTokens.make_btn("", 13, 14, 0, 18))
	var ab: Button = btn_auto["btn"]
	ab.custom_minimum_size = Vector2(0, 44)
	ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_auto_tour()
	)
	var av := HBoxContainer.new()
	av.set_anchors_preset(Control.PRESET_FULL_RECT)
	av.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_theme_constant_override("separation", 7)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab.add_child(av)
	auto_icon_rect = _make_icon_rect("play", 16)
	av.add_child(auto_icon_rect)
	auto_lbl = Label.new()
	auto_lbl.text = "Auto Tour"
	auto_lbl.add_theme_font_size_override("font_size", 13)
	auto_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	auto_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(auto_lbl)
	sheet_left_col.add_child(ab)

	sheet_vdiv = _vdiv(180.0)
	sheet_cols.add_child(sheet_vdiv)

	sheet_hdiv_mid = _hdiv()
	sheet_hdiv_mid.visible = false
	sheet_cols.add_child(sheet_hdiv_mid)

	# Right column: Lighting slider + quick toggles + resolution + haptics/rotate/FPS
	sheet_right_col = VBoxContainer.new()
	sheet_right_col.add_theme_constant_override("separation", 8)
	sheet_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_cols.add_child(sheet_right_col)

	sheet_right_lbl = _lbl("Ánh sáng & Cài đặt", 11)
	sheet_right_col.add_child(sheet_right_lbl)

	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 6)
	lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	lrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lrow.add_child(_lbl("Hoàng hôn", 11))
	sheet_time_sl = HSlider.new()
	sheet_time_sl.min_value = 0.0
	sheet_time_sl.max_value = 1.0
	sheet_time_sl.step = 0.01
	sheet_time_sl.focus_mode = Control.FOCUS_NONE
	sheet_time_sl.custom_minimum_size = Vector2(0, 32)
	sheet_time_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_time_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet_time_sl.value_changed.connect(func(v: float): host.hud_set_night(v))
	lrow.add_child(sheet_time_sl)
	lrow.add_child(_lbl("Đêm", 11))
	sheet_time_val = _lbl("8%", 11)
	sheet_time_val.custom_minimum_size = Vector2(36, 0)
	sheet_time_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lrow.add_child(sheet_time_val)
	sheet_right_col.add_child(lrow)

	# Row A: Quality / Theme / Audio
	var row_a := HBoxContainer.new()
	row_a.add_theme_constant_override("separation", 6)
	row_a.mouse_filter = Control.MOUSE_FILTER_IGNORE

	btn_gfx = _reg(ThemeTokens.make_btn("Cao", 12, 8, 0, 16))
	var gb: Button = btn_gfx["btn"]
	gb.custom_minimum_size = Vector2(0, 44)
	gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gb.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_quality()
	)
	row_a.add_child(gb)

	btn_theme = _reg(ThemeTokens.make_btn("Sakura", 12, 8, 0, 16))
	var tb: Button = btn_theme["btn"]
	tb.custom_minimum_size = Vector2(0, 44)
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_theme()
	)
	row_a.add_child(tb)

	btn_audio = _make_label_icon_btn("Bật", "volume_on", 12, 8, 0, 16, 16, 5, false, false)
	var aub: Button = btn_audio["btn"]
	aub.custom_minimum_size = Vector2(0, 44)
	aub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aub.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_audio()
	)
	row_a.add_child(aub)
	sheet_right_col.add_child(row_a)

	# Row B: Render scale 70 / 85 / 100%
	var row_b := HBoxContainer.new()
	row_b.add_theme_constant_override("separation", 6)
	row_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for sc in [0.7, 0.85, 1.0]:
		var key := int(round(sc * 100.0))
		var se := _reg(ThemeTokens.make_btn("Res %d%%" % key, 12, 6, 0, 16))
		var seb: Button = se["btn"]
		seb.custom_minimum_size = Vector2(0, 40)
		seb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc_val: float = sc
		seb.pressed.connect(func():
			host.hud_haptic()
			host.hud_set_render_scale(sc_val)
		)
		row_b.add_child(seb)
		scale_btns[key] = se
	sheet_right_col.add_child(row_b)

	# Row C: Haptics / Rotate / FPS
	var row_c := HBoxContainer.new()
	row_c.add_theme_constant_override("separation", 6)
	row_c.mouse_filter = Control.MOUSE_FILTER_IGNORE

	btn_haptic = _make_label_icon_btn("Rung", "haptic", 12, 6, 0, 16, 16, 5, false, false)
	var hb: Button = btn_haptic["btn"]
	hb.custom_minimum_size = Vector2(0, 44)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.pressed.connect(func():
		host.hud_toggle_haptics()
		host.hud_haptic()
	)
	row_c.add_child(hb)

	btn_rotate_modal = _make_label_icon_btn("Xoay", "rotate", 12, 6, 0, 16, 16, 5, false, false)
	var rb: Button = btn_rotate_modal["btn"]
	rb.custom_minimum_size = Vector2(0, 44)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(_on_orient_toggle)
	row_c.add_child(rb)

	btn_fps_tog = _reg(ThemeTokens.make_btn("FPS", 12, 6, 0, 16))
	var fb: Button = btn_fps_tog["btn"]
	fb.custom_minimum_size = Vector2(0, 44)
	fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fb.pressed.connect(func():
		host.hud_haptic()
		host.hud_toggle_stats()
	)
	row_c.add_child(fb)
	sheet_right_col.add_child(row_c)

	_set_sheet_layout(true)


func _set_sheet_layout(landscape: bool) -> void:
	var target_mode := 1 if landscape else 0
	if _sheet_layout_mode == target_mode:
		return
	_sheet_layout_mode = target_mode

	sheet_cols.vertical = not landscape
	sheet_vdiv.visible = landscape
	sheet_hdiv_mid.visible = not landscape
	preset_grid.visible = landscape
	preset_scroll.visible = not landscape

	var dst_presets: Control = preset_grid if landscape else preset_hrow
	for pe in preset_btns:
		var pb: Button = pe["btn"]
		var cur_p := pb.get_parent()
		if cur_p != dst_presets:
			if cur_p != null:
				cur_p.remove_child(pb)
			dst_presets.add_child(pb)
		if landscape:
			pb.custom_minimum_size = Vector2(0, 42)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.clip_text = true
			pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			pb.update_minimum_size()
		else:
			pb.custom_minimum_size = Vector2(0, 44)
			pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			pb.clip_text = false
			pb.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			pb.update_minimum_size()

	# Keep Auto Tour at bottom of left col in landscape, or bottom of right col in portrait
	var ab: Button = btn_auto["btn"]
	var dst_auto: Control = sheet_left_col if landscape else sheet_right_col
	if ab.get_parent() != dst_auto:
		if ab.get_parent() != null:
			ab.get_parent().remove_child(ab)
		dst_auto.add_child(ab)

	if landscape:
		sheet_left_col.custom_minimum_size = Vector2(268, 0)
		sheet_right_col.custom_minimum_size = Vector2(286, 0)
		sheet_cols.add_theme_constant_override("separation", 10)
		sheet_right_col.add_theme_constant_override("separation", 8)
		sheet_box.corner_radius_top_left = 24
		sheet_box.corner_radius_top_right = 24
		sheet_box.corner_radius_bottom_left = 24
		sheet_box.corner_radius_bottom_right = 24
		sheet_box.content_margin_left = 16
		sheet_box.content_margin_right = 16
		sheet_box.content_margin_top = 14
		sheet_box.content_margin_bottom = 14
	else:
		sheet_left_col.custom_minimum_size = Vector2.ZERO
		sheet_right_col.custom_minimum_size = Vector2.ZERO
		sheet_cols.add_theme_constant_override("separation", 8)
		sheet_right_col.add_theme_constant_override("separation", 8)
		sheet_box.corner_radius_top_left = 26
		sheet_box.corner_radius_top_right = 26
		sheet_box.corner_radius_bottom_left = 0
		sheet_box.corner_radius_bottom_right = 0
		sheet_box.content_margin_left = 16
		sheet_box.content_margin_right = 16
		sheet_box.content_margin_top = 14
		sheet_box.content_margin_bottom = 16


func _layout_scene_pill(insets: Vector4, vs: Vector2) -> void:
	var l := insets.x
	var t := insets.y
	var r := insets.z
	var portrait := vs.y > vs.x
	var edge_x := 8.0 if portrait else 12.0
	var top_bar_w := (42.0 * 4.0 + 6.0 * 3.0) if portrait else (44.0 * 4.0 + 8.0 * 3.0)
	var max_pill_w := maxf(120.0, vs.x - l - r - edge_x - top_bar_w - edge_x - 8.0)
	if not portrait:
		max_pill_w = minf(max_pill_w, 290.0)
	else:
		max_pill_w = minf(max_pill_w, maxf(120.0, vs.x - l - r - 196.0))

	var font: Font = scene_lbl.get_theme_font("font")
	var txt_w := font.get_string_size(scene_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x if font else float(scene_lbl.text.length()) * 7.5
	# logo(28) + sep(8) + txt + sep(8) + chevron(16) + pad(8+14) + safety(6)
	var desired_w := txt_w + 88.0
	var pill_w := clampf(desired_w, minf(128.0, max_pill_w), max_pill_w)

	scene_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene_pill.offset_left = l + edge_x
	scene_pill.offset_top = t + 8.0
	scene_pill.offset_right = l + edge_x + pill_w
	scene_pill.offset_bottom = t + 8.0 + 44.0


func apply_theme(theme_id: int) -> void:
	hud_theme = theme_id
	var p := ThemeTokens.palette(theme_id)
	for bx in [scene_box, tour_box, sheet_box, stats_box]:
		bx.bg_color = p["panel_bg"]
		bx.border_color = p["panel_border"]
		bx.shadow_color = p["shadow"]
	modal_backdrop.color = Color(0.06, 0.03, 0.06, 0.24) if theme_id == 0 else Color(0.0, 0.0, 0.0, 0.34)
	scene_lbl.add_theme_color_override("font_color", p["text"])
	scene_chevron.modulate = p["accent"]
	sheet_title.add_theme_color_override("font_color", p["accent"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	tour_div.color = p["hairline"]
	for l in sheet_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in sheet_divs:
		d.color = p["hairline"]

	ThemeTokens.style_slider(sheet_time_sl, p)
	var grab := ThemeTokens.dot_tex(p["knob"], p["knob_edge"], 10)
	sheet_time_sl.add_theme_icon_override("grabber", grab)
	sheet_time_sl.add_theme_icon_override("grabber_highlight", grab)
	ThemeTokens.style_hscrollbar(preset_scroll, p)

	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		_style_entry(e, p, bool(e["active"]))
	_tint_sun_btn(p, _last_night)
	_tint_jump_visuals(p)
	_tint_auto_visuals(p, bool(btn_auto.get("active", false)))
	_tint_tour_sheet_visuals(p)
	(btn_theme["btn"] as Button).text = "Sakura" if theme_id == 0 else "Tối"


func apply_safe_area(insets: Vector4, vs: Vector2) -> void:
	_last_insets = insets
	_last_vs = vs
	var l := insets.x
	var t := insets.y
	var r := insets.z
	var b := insets.w
	var portrait := vs.y > vs.x
	var landscape := not portrait
	_is_portrait_ui = portrait

	# Top-right buttons reflow cleanly between 44dp (landscape) and 42dp (portrait)
	var tr_sz := 42 if portrait else 44
	var tr_pad := 10 if portrait else 11
	var tr_gap := 6 if portrait else 8
	var tr_edge := 8.0 if portrait else 12.0
	top_right.add_theme_constant_override("separation", tr_gap)
	for entry in [btn_sun, btn_rotate, btn_gear, btn_hide]:
		_set_btn_radius_pad(entry, tr_sz, tr_pad)
	top_right.offset_right = -(r + tr_edge)
	top_right.offset_top = t + 8.0

	_layout_scene_pill(insets, vs)
	stats_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
	stats_pill.offset_left = l + tr_edge
	stats_pill.offset_top = t + 60.0
	stats_pill.offset_right = l + tr_edge + 10.0
	stats_pill.offset_bottom = t + 60.0 + 10.0
	stats_pill.reset_size()

	tour_pill.offset_bottom = -(b + 12.0)

	# Bottom-left dynamic TouchJoystick (132x132dp, punch-hole safe)
	var joy_sz := 132.0
	joystick.custom_minimum_size = Vector2(joy_sz, joy_sz)
	joystick.offset_left = l + 12.0
	joystick.offset_right = l + 12.0 + joy_sz
	joystick.offset_bottom = -(b + (14.0 if portrait else 12.0))
	joystick.offset_top = -(b + (14.0 if portrait else 12.0) + joy_sz)

	# Bottom-right ergonomic thumb arc (zero bounding-box overlap!)
	var jb: Button = btn_jump["btn"]
	var sb: Button = btn_sprint["btn"]
	var mb: Button = btn_mode_cycle["btn"]
	if portrait:
		_set_btn_radius_pad(btn_jump, 70, 0)
		_set_btn_radius_pad(btn_sprint, 50, 12)
		jb.offset_right = -(r + 14.0)
		jb.offset_left = -(r + 84.0)
		jb.offset_bottom = -(b + 16.0)
		jb.offset_top = -(b + 86.0)

		sb.offset_right = -(r + 98.0)
		sb.offset_left = -(r + 148.0)
		sb.offset_bottom = -(b + 38.0)
		sb.offset_top = -(b + 88.0)

		mb.offset_right = -(r + 12.0)
		mb.offset_left = -(r + 92.0)
		mb.offset_bottom = -(b + 102.0)
		mb.offset_top = -(b + 142.0)
	else:
		_set_btn_radius_pad(btn_jump, 72, 0)
		_set_btn_radius_pad(btn_sprint, 52, 13)
		jb.offset_right = -(r + 16.0)
		jb.offset_left = -(r + 88.0)
		jb.offset_bottom = -(b + 14.0)
		jb.offset_top = -(b + 86.0)

		sb.offset_right = -(r + 102.0)
		sb.offset_left = -(r + 154.0)
		sb.offset_bottom = -(b + 38.0)
		sb.offset_top = -(b + 90.0)

		mb.offset_right = -(r + 14.0)
		mb.offset_left = -(r + 94.0)
		mb.offset_bottom = -(b + 102.0)
		mb.offset_top = -(b + 142.0)

	# Modal (landscape: centered <=620x324dp) / Bottom Sheet (portrait: full safe-area width)
	_set_sheet_layout(landscape)
	var avail_w := maxf(280.0, vs.x - l - r)
	var avail_h := maxf(180.0, vs.y - t - b)
	var content_h := sheet_vbox.get_combined_minimum_size().y + sheet_box.content_margin_top + sheet_box.content_margin_bottom

	if landscape:
		var sheet_w := minf(avail_w - 24.0, 620.0)
		var max_h := minf(324.0, avail_h - 16.0)
		var sheet_h := minf(max_h, content_h)
		var cx := l + avail_w * 0.5
		var cy := t + avail_h * 0.5
		bottom_sheet.set_anchors_preset(Control.PRESET_TOP_LEFT)
		bottom_sheet.offset_left = cx - sheet_w * 0.5
		bottom_sheet.offset_right = cx + sheet_w * 0.5
		bottom_sheet.offset_top = maxf(t + 8.0, cy - sheet_h * 0.5)
		bottom_sheet.offset_bottom = bottom_sheet.offset_top + sheet_h
	else:
		var sheet_w := avail_w
		var max_h := maxf(200.0, avail_h - 72.0)
		var sheet_h := minf(max_h, content_h)
		bottom_sheet.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		bottom_sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
		bottom_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var cx_off := (l - r) * 0.5
		bottom_sheet.offset_left = cx_off - sheet_w * 0.5
		bottom_sheet.offset_right = cx_off + sheet_w * 0.5
		bottom_sheet.offset_bottom = -b
		bottom_sheet.offset_top = -(b + sheet_h)


func sync_state(st: Dictionary) -> void:
	var p := ThemeTokens.palette(hud_theme)
	var vm: int = int(st.get("view_mode", 2))
	var collapsed: bool = bool(st.get("collapsed", false))
	var is_land: bool = bool(st.get("is_landscape", true))
	var in_play := (vm != 2)

	scene_pill.visible = not collapsed
	stats_pill.visible = bool(st.get("stats_visible", false)) and not collapsed
	(btn_sun["btn"] as Button).visible = not collapsed
	(btn_rotate["btn"] as Button).visible = not collapsed
	(btn_gear["btn"] as Button).visible = not collapsed
	(btn_hide["btn"] as Button).icon = _load_icon("eye_off" if collapsed else "eye")

	var show_modal := panel_open and not collapsed
	modal_backdrop.visible = show_modal
	bottom_sheet.visible = show_modal
	tour_pill.visible = (not in_play) and (not panel_open) and (not collapsed)

	var play_vis := in_play and (not panel_open) and (not collapsed)
	joystick.visible = play_vis
	(btn_jump["btn"] as Button).visible = play_vis
	(btn_sprint["btn"] as Button).visible = play_vis
	(btn_mode_cycle["btn"] as Button).visible = play_vis

	_style_entry(btn_jump, p, true)
	_tint_jump_visuals(p)
	_style_entry(btn_sprint, p, bool(st.get("touch_sprint", false)))
	(btn_mode_cycle["btn"] as Button).text = "1P" if vm == 0 else "3P"
	_style_entry(btn_mode_cycle, p, false)

	var pname := str(st.get("preset_name", ""))
	scene_lbl.text = pname if not pname.is_empty() else "Cổ trấn Huy Châu"
	_layout_scene_pill(_last_insets, _last_vs)

	var n: float = float(st.get("night", 0.08))
	_last_night = n
	sheet_time_sl.set_value_no_signal(n)
	sheet_time_val.text = "%d%%" % int(round(n * 100.0))
	_tint_sun_btn(p, n)

	for m in tour_mode_btns:
		_style_entry(tour_mode_btns[m], p, int(m) == vm)
	_style_entry(btn_sheet_from_tour, p, false)
	_tint_tour_sheet_visuals(p)

	var pidx := int(st.get("preset_idx", 0))
	for i in range(preset_btns.size()):
		_style_entry(preset_btns[i], p, i == pidx)

	var hq := bool(st.get("high_quality", true))
	_style_entry(btn_gfx, p, hq)
	(btn_gfx["btn"] as Button).text = "Cao" if hq else "Nhẹ"

	var muted := bool(st.get("audio_muted", false))
	(btn_audio["btn"] as Button).icon = _load_icon("volume_off" if muted else "volume_on")
	(btn_audio["btn"] as Button).text = "Tắt" if muted else "Bật"
	_style_entry(btn_audio, p, not muted)

	var auto_on := bool(st.get("auto_tour", false))
	if auto_icon_rect:
		auto_icon_rect.texture = _load_icon("pause" if auto_on else "play")
	if auto_lbl:
		auto_lbl.text = "Dừng Tour" if auto_on else "Auto Tour"
	_style_entry(btn_auto, p, auto_on)
	_tint_auto_visuals(p, auto_on)

	_style_entry(btn_haptic, p, bool(st.get("haptics", true)))
	_style_entry(btn_fps_tog, p, bool(st.get("stats_visible", false)))
	_style_entry(btn_gear, p, panel_open)
	_style_entry(btn_hide, p, false)
	_style_entry(btn_rotate, p, not is_land)
	_style_entry(btn_rotate_modal, p, not is_land)
	_style_entry(btn_theme, p, hud_theme == 1)

	var sc_key := int(round(float(st.get("render_scale", 1.0)) * 100.0))
	for k in scale_btns:
		_style_entry(scale_btns[k], p, int(k) == sc_key)


func set_stats_text(txt: String) -> void:
	stats_lbl.text = txt


func toggle_panel() -> void:
	panel_open = not panel_open
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	host.hud_request_sync()
