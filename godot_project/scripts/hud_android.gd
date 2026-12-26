class_name HudAndroid
extends RefCounted

## Flagship Android Mobile-Game HUD v4.1 (true physical dp layout: 1 unit = 1 dp)
## - Zero Unicode emoji/glyph hacks: unified 96x96 vector icons from res://assets/icons/ui/
## - Landscape (~890-916 x 400-412 dp): floating brand pill + compact 88dp Minimap +
##   4x 44dp circular top-right buttons, 132dp dynamic joystick, ergonomic Jump (72dp) /
##   Run (52dp) / Crouch (44dp) / Interact (58dp) / Camera pill thumb arc, subtle crosshair,
##   centered 2-column Settings modal (<=620x324dp) & World Map overlay (<=580x330dp)
## - Portrait (~400-412 x 890-916 dp): compact 42dp top-right buttons, 72dp Minimap,
##   1-column bottom sheet with horizontal preset scroll, stacked World Map (<=384x540dp)
## - Full safe-area inset handling, Sakura light / Midnight dark WCAG AA+ icon+text tinting

const ICON_DIR := "res://assets/icons/ui/"


class CrosshairDot:
	extends Control
	var active: bool = false
	var accent_col: Color = Color(1.0, 0.78, 0.30, 1.0)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(28, 28)

	func set_state(p_active: bool, p_accent: Color) -> void:
		if p_active == active and p_accent.is_equal_approx(accent_col):
			return
		active = p_active
		accent_col = p_accent
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		if active:
			draw_arc(c, 8.5, 0.0, TAU, 24, Color(0.05, 0.05, 0.08, 0.65), 3.6, true)
			draw_arc(c, 8.5, 0.0, TAU, 24, accent_col, 2.0, true)
			draw_circle(c, 3.2, Color(0.05, 0.05, 0.08, 0.72))
			draw_circle(c, 2.1, Color(1.0, 0.96, 0.86, 0.98))
		else:
			draw_circle(c, 3.1, Color(0.05, 0.05, 0.08, 0.45))
			draw_circle(c, 1.9, Color(1.0, 1.0, 1.0, 0.84))


var host: Node
var root: Control
var profile: OsProfile
var hud_theme: int = 0
var panel_open: bool = false
var world_map_open: bool = false

var _icon_cache: Dictionary = {}
var _last_insets: Vector4 = Vector4.ZERO
var _last_vs: Vector2 = Vector2(916.0, 412.0)
var _last_night: float = 0.08
var _sheet_layout_mode: int = -1  # -1 unset, 0 portrait, 1 landscape
var _map_layout_mode: int = -1    # -1 unset, 0 portrait, 1 landscape
var _is_portrait_ui: bool = false
var _presets_data: Array = []
var _map_shapes: Dictionary = {}
var _zones_data: Array = []
var _last_player_pos: Vector3 = Vector3.ZERO
var _last_dist_pos: Vector3 = Vector3(1e9, 0.0, 1e9)
var _last_fade_alpha: float = -1.0
var _reader_open: bool = false
var _in_play: bool = false
var _collapsed: bool = false
var _interact_prompt_raw: String = ""
var _interact_kind: String = ""
var _is_crouching: bool = false
var _is_seated: bool = false
var _in_boat: bool = false
var _active_zone_idx: int = -1

# Center crosshair
var crosshair: CrosshairDot

# Top-left floating brand/scene pill
var scene_pill: PanelContainer
var scene_box: StyleBoxFlat
var scene_logo: PanelContainer
var scene_lbl: Label
var scene_chevron: TextureRect

# Compact Minimap card (all modes except collapsed/modal)
var minimap_wrap: PanelContainer
var minimap_box: StyleBoxFlat
var minimap_compact: MinimapWidget
var minimap_badge: PanelContainer
var minimap_badge_box: StyleBoxFlat
var minimap_badge_icon: TextureRect
var minimap_badge_lbl: Label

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

# Context Interact floating label chip
var interact_chip: PanelContainer
var interact_chip_box: StyleBoxFlat
var interact_chip_lbl: Label

# Modal backdrop + responsive Settings sheet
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
var sheet_time_sl: TouchSlider
var sheet_time_val: Label

# World Map Fast Travel overlay
var map_backdrop: ColorRect
var map_modal: PanelContainer
var map_box: StyleBoxFlat
var map_vbox: VBoxContainer
var map_header_icon: TextureRect
var map_title_lbl: Label
var map_cols: BoxContainer
var minimap_expanded: MinimapWidget
var map_vdiv: ColorRect
var map_hdiv_mid: ColorRect
var map_zone_scroll: ScrollContainer
var map_zone_list: VBoxContainer
var map_divs: Array[ColorRect] = []
var zone_btns: Array[Dictionary] = []

# Lore / Menu Reader card
var reader_backdrop: ColorRect
var reader_card: PanelContainer
var reader_box: StyleBoxFlat
var reader_header_icon: TextureRect
var reader_title_lbl: Label
var reader_div: ColorRect
var reader_scroll: ScrollContainer
var reader_body_lbl: Label

# Full-screen Fast Travel fade overlay
var fade_overlay: ColorRect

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
var btn_crouch: Dictionary
var btn_interact: Dictionary
var btn_mode_cycle: Dictionary
var btn_sheet_from_tour: Dictionary
var btn_map_close: Dictionary
var btn_reader_close: Dictionary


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
	var sh_col: Color = p["shadow"]
	if e.has("_s_ic") and (e["_s_ic"] as Color) == ic and (e["_s_sh"] as Color) == sh_col:
		return
	e["_s_ic"] = ic
	e["_s_sh"] = sh_col
	for ck in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(ck, ic)
	if bool(e.get("floating", false)):
		for k in ["n", "h"]:
			(e[k] as StyleBoxFlat).shadow_color = sh_col


func _tint_sun_btn(p: Dictionary, night_val: float) -> void:
	var is_night := night_val > 0.5
	var b: Button = btn_sun["btn"]
	var target_ic := _load_icon("sun" if is_night else "moon")
	if b.icon != target_ic:
		b.icon = target_ic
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


func _on_minimap_toggled() -> void:
	if world_map_open:
		return
	host.hud_haptic()
	if host.has_method("hud_toggle_world_map"):
		host.hud_toggle_world_map()
	else:
		set_world_map_open(true)


func _on_map_close_pressed() -> void:
	if not world_map_open:
		return
	host.hud_haptic()
	if host.has_method("hud_toggle_world_map"):
		host.hud_toggle_world_map()
	else:
		set_world_map_open(false)


func _on_zone_selected(idx: int) -> void:
	if not world_map_open:
		return
	host.hud_haptic()
	if host.has_method("hud_fast_travel"):
		host.hud_fast_travel(idx)
	if world_map_open:
		set_world_map_open(false)


func _on_reader_close_pressed() -> void:
	if not _reader_open:
		return
	host.hud_haptic()
	show_reader("", "")
	if host.has_method("hud_close_reader"):
		host.hud_close_reader()


func _short_mobile_prompt(raw: String, in_boat: bool, is_seated: bool) -> String:
	var s := raw.strip_edges()
	if s.begins_with("[E]") or s.begins_with("[e]"):
		s = s.substr(3).strip_edges()
	if s.is_empty():
		if in_boat:
			return "Rời thuyền"
		if is_seated:
			return "Đứng dậy"
		return ""
	return s


func _interact_icon_name(kind: String, in_boat: bool, is_seated: bool) -> String:
	if is_seated and kind.is_empty():
		return "chevron_up"
	if in_boat and kind.is_empty():
		return "door"
	match kind:
		"door":
			return "door"
		"board":
			return "map"
		"lantern":
			return "sun"
		"seat":
			return "chevron_up" if is_seated else "crouch"
		"boat":
			return "door"
		"chime":
			return "volume_on"
		_:
			return "door"


func _tint_interact_visuals(p: Dictionary) -> void:
	var ac: Color = p["accent"]
	var ib: Button = btn_interact["btn"]
	for k in ["n", "h"]:
		var sb: StyleBoxFlat = btn_interact[k]
		sb.set_border_width_all(2)
		sb.border_color = p["btn_active_text"] if hud_theme == 0 else Color(1.0, 0.94, 0.78, 0.95)
		sb.shadow_size = 12
		sb.shadow_offset = Vector2(0.0, 2.0)
		sb.shadow_color = Color(ac.r, ac.g, ac.b, 0.52)
	var icon_name := _interact_icon_name(_interact_kind, _in_boat, _is_seated)
	ib.icon = _load_icon(icon_name)
	interact_chip_box.bg_color = p["panel_bg"]
	interact_chip_box.border_color = Color(ac.r, ac.g, ac.b, 0.72)
	interact_chip_box.shadow_color = p["shadow"]
	interact_chip_lbl.add_theme_color_override("font_color", p["text"])


func _tint_zone_btns(p: Dictionary) -> void:
	var ac: Color = p["accent"]
	var theme_key: Color = p["text"]
	for i in range(zone_btns.size()):
		var ze: Dictionary = zone_btns[i]
		var is_active := (i == _active_zone_idx)
		_style_entry(ze, p, is_active)
		if ze.has("_z_act") and bool(ze["_z_act"]) == is_active and (ze["_z_fg"] as Color) == theme_key:
			continue
		ze["_z_act"] = is_active
		ze["_z_fg"] = theme_key
		var badge_box: StyleBoxFlat = ze["badge_box"]
		var badge_lbl: Label = ze["badge_lbl"]
		var name_lbl: Label = ze["name_lbl"]
		var dist_lbl: Label = ze["dist_lbl"]
		if not name_lbl.has_theme_color_override("font_color"):
			name_lbl.add_theme_color_override("font_color", Color.WHITE)
		if is_active:
			badge_box.bg_color = p["btn_active_text"]
			badge_lbl.add_theme_color_override("font_color", p["btn_active"])
			name_lbl.self_modulate = p["btn_active_text"]
			dist_lbl.add_theme_color_override("font_color", p["btn_active_text"])
		else:
			badge_box.bg_color = Color(ac.r, ac.g, ac.b, 0.16)
			badge_lbl.add_theme_color_override("font_color", ac)
			name_lbl.self_modulate = p["text"]
			dist_lbl.add_theme_color_override("font_color", p["text_muted"])


func _update_zone_distances(force: bool = false) -> void:
	if zone_btns.is_empty():
		return
	if not force and _last_player_pos.distance_squared_to(_last_dist_pos) < 0.25:
		return
	_last_dist_pos = _last_player_pos
	for i in range(mini(zone_btns.size(), _zones_data.size())):
		var zp: Array = (_zones_data[i] as Dictionary).get("pos", [0.0, 0.0, 0.0])
		var target := Vector2(float(zp[0]), float(zp[2]))
		var cur := Vector2(_last_player_pos.x, _last_player_pos.z)
		var d := int(round(cur.distance_to(target)))
		var dl: Label = zone_btns[i]["dist_lbl"]
		dl.text = "%dm" % d


func _layout_interact_chip(insets: Vector4, vs: Vector2) -> void:
	if interact_chip == null:
		return
	var r := insets.z
	var b := insets.w
	var portrait := vs.y > vs.x
	var txt := interact_chip_lbl.text
	var font: Font = interact_chip_lbl.get_theme_font("font")
	var txt_w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x if font else float(txt.length()) * 7.0
	var max_w := 176.0 if portrait else 168.0
	var chip_w := clampf(txt_w + 24.0, 66.0, max_w)
	interact_chip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	if portrait:
		interact_chip.offset_right = -(r + 14.0)
		interact_chip.offset_left = -(r + 14.0 + chip_w)
		interact_chip.offset_bottom = -(b + 170.0)
		interact_chip.offset_top = -(b + 200.0)
	else:
		interact_chip.offset_right = -(r + 174.0)
		interact_chip.offset_left = -(r + 174.0 + chip_w)
		interact_chip.offset_bottom = -(b + 122.0)
		interact_chip.offset_top = -(b + 152.0)


func _refresh_layer_visibility() -> void:
	var any_modal := panel_open or world_map_open or _reader_open
	var hud_vis := not _collapsed
	scene_pill.visible = hud_vis
	(btn_sun["btn"] as Button).visible = hud_vis
	(btn_rotate["btn"] as Button).visible = hud_vis
	(btn_gear["btn"] as Button).visible = hud_vis
	(btn_hide["btn"] as Button).icon = _load_icon("eye_off" if _collapsed else "eye")

	# Compact minimap visible in ALL modes (1P, 3P, Tour), hidden when collapsed or modal open
	var mm_vis := hud_vis and (not any_modal)
	if minimap_wrap:
		minimap_wrap.visible = mm_vis
	if minimap_badge:
		minimap_badge.visible = mm_vis

	var show_settings := panel_open and hud_vis
	modal_backdrop.visible = show_settings
	bottom_sheet.visible = show_settings

	var show_map := world_map_open and hud_vis
	if map_backdrop:
		map_backdrop.visible = show_map
	if map_modal:
		map_modal.visible = show_map

	var show_reader := _reader_open and hud_vis
	if reader_backdrop:
		reader_backdrop.visible = show_reader
	if reader_card:
		reader_card.visible = show_reader

	tour_pill.visible = (not _in_play) and (not any_modal) and hud_vis

	var play_vis := _in_play and (not any_modal) and hud_vis
	joystick.visible = play_vis
	(btn_jump["btn"] as Button).visible = play_vis
	(btn_sprint["btn"] as Button).visible = play_vis
	(btn_crouch["btn"] as Button).visible = play_vis
	(btn_mode_cycle["btn"] as Button).visible = play_vis

	var prompt_txt := _short_mobile_prompt(_interact_prompt_raw, _in_boat, _is_seated)
	var show_interact := play_vis and (not prompt_txt.is_empty())
	(btn_interact["btn"] as Button).visible = show_interact
	if interact_chip:
		interact_chip.visible = show_interact

	if crosshair:
		crosshair.visible = play_vis and (not _in_boat)


func build(p_host: Node, p_root: Control, p_profile: OsProfile, presets: Array) -> void:
	host = p_host
	root = p_root
	profile = p_profile
	_presets_data = presets

	# 0) Subtle center crosshair (behind all controls, 1P/3P only)
	crosshair = CrosshairDot.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -14.0
	crosshair.offset_top = -14.0
	crosshair.offset_right = 14.0
	crosshair.offset_bottom = 14.0
	crosshair.visible = false
	root.add_child(crosshair)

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

	# 1b) Compact floating Minimap card (88x88dp landscape / 72x72dp portrait; tap opens World Map)
	minimap_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 14, 1, 3, 3, 8, Color(0, 0, 0, 0.22))
	minimap_wrap = PanelContainer.new()
	minimap_wrap.add_theme_stylebox_override("panel", minimap_box)
	minimap_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_wrap.custom_minimum_size = Vector2(88, 88)
	root.add_child(minimap_wrap)

	var mm_holder := Control.new()
	mm_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	mm_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_wrap.add_child(mm_holder)

	minimap_compact = MinimapWidget.new()
	minimap_compact.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_compact.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap_compact.map_toggled.connect(_on_minimap_toggled)
	mm_holder.add_child(minimap_compact)

	# Compact high-contrast "Bản đồ" pill placed cleanly BELOW minimap canvas (never overlaps player arrow)
	minimap_badge_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 11, 1, 6, 0, 5, Color(0, 0, 0, 0.22))
	minimap_badge = PanelContainer.new()
	minimap_badge.add_theme_stylebox_override("panel", minimap_badge_box)
	minimap_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap_badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap_badge.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			_on_minimap_toggled()
	)
	var mb_row := HBoxContainer.new()
	mb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mb_row.add_theme_constant_override("separation", 4)
	mb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_badge.add_child(mb_row)
	minimap_badge_icon = _make_icon_rect("map", 12)
	mb_row.add_child(minimap_badge_icon)
	minimap_badge_lbl = Label.new()
	minimap_badge_lbl.text = "Bản đồ"
	minimap_badge_lbl.add_theme_font_size_override("font_size", 10)
	minimap_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	minimap_badge_lbl.clip_text = false
	minimap_badge_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	minimap_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mb_row.add_child(minimap_badge_lbl)
	root.add_child(minimap_badge)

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

	btn_crouch = _make_icon_btn("crouch", 44, 11, true, false)
	var cb: Button = btn_crouch["btn"]
	cb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cb.pressed.connect(func():
		host.hud_haptic()
		if host.has_method("hud_toggle_crouch"):
			host.hud_toggle_crouch()
	)
	root.add_child(cb)

	btn_interact = _make_icon_btn("door", 58, 14, true, true)
	var ib: Button = btn_interact["btn"]
	ib.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ib.visible = false
	ib.pressed.connect(func():
		host.hud_haptic()
		if host.has_method("hud_interact"):
			host.hud_interact()
	)
	root.add_child(ib)

	interact_chip_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 15, 1, 12, 0, 6, Color(0, 0, 0, 0.20))
	interact_chip = PanelContainer.new()
	interact_chip.add_theme_stylebox_override("panel", interact_chip_box)
	interact_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	interact_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	interact_chip.visible = false
	interact_chip.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			host.hud_haptic()
			if host.has_method("hud_interact"):
				host.hud_interact()
	)
	interact_chip_lbl = Label.new()
	interact_chip_lbl.add_theme_font_size_override("font_size", 12)
	interact_chip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	interact_chip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_chip_lbl.clip_text = true
	interact_chip_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	interact_chip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_chip.add_child(interact_chip_lbl)
	root.add_child(interact_chip)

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
	lrow.custom_minimum_size = Vector2(0, 44)
	lrow.add_theme_constant_override("separation", 6)
	lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	lrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lrow.add_child(_lbl("Hoàng hôn", 11))
	sheet_time_sl = TouchSlider.new()
	sheet_time_sl.min_value = 0.0
	sheet_time_sl.max_value = 1.0
	sheet_time_sl.step = 0.01
	sheet_time_sl.track_height = 7.0
	sheet_time_sl.knob_radius = 11.0
	sheet_time_sl.knob_drag_bonus = 2.5
	sheet_time_sl.custom_minimum_size = Vector2(100, 44)
	sheet_time_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_time_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet_time_sl.value_changed.connect(func(v: float):
		_last_night = v
		if sheet_time_val:
			sheet_time_val.text = "%d%%" % int(round(v * 100.0))
		if host.has_method("hud_set_night_drag"):
			host.hud_set_night_drag(v)
		else:
			host.hud_set_night(v)
	)
	sheet_time_sl.drag_ended.connect(func(v: float):
		_last_night = v
		if sheet_time_val:
			sheet_time_val.text = "%d%%" % int(round(v * 100.0))
		if host.has_method("hud_set_night_commit"):
			host.hud_set_night_commit(v)
		else:
			host.hud_set_night(v)
	)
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

	# 7) World Map Fast Travel Overlay (responsive <=580x330dp land / <=384x540dp port)
	map_backdrop = ColorRect.new()
	map_backdrop.color = Color(0.0, 0.0, 0.0, 0.28)
	map_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	map_backdrop.visible = false
	map_backdrop.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			_on_map_close_pressed()
	)
	root.add_child(map_backdrop)

	map_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 24, 1, 14, 12, 18, Color(0, 0, 0, 0.30))
	map_modal = PanelContainer.new()
	map_modal.add_theme_stylebox_override("panel", map_box)
	map_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	map_modal.visible = false
	root.add_child(map_modal)

	map_vbox = VBoxContainer.new()
	map_vbox.add_theme_constant_override("separation", 6)
	map_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_modal.add_child(map_vbox)

	var mhdr := HBoxContainer.new()
	mhdr.add_theme_constant_override("separation", 8)
	mhdr.alignment = BoxContainer.ALIGNMENT_CENTER
	mhdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_header_icon = _make_icon_rect("map", 20)
	mhdr.add_child(map_header_icon)
	map_title_lbl = Label.new()
	map_title_lbl.text = "Bản đồ & Di chuyển nhanh"
	map_title_lbl.add_theme_font_size_override("font_size", 14)
	map_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_title_lbl.clip_text = true
	map_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mhdr.add_child(map_title_lbl)
	btn_map_close = _make_icon_btn("close", 40, 11, false, false)
	(btn_map_close["btn"] as Button).pressed.connect(_on_map_close_pressed)
	mhdr.add_child(btn_map_close["btn"])
	map_vbox.add_child(mhdr)

	var map_top_div := ColorRect.new()
	map_top_div.custom_minimum_size = Vector2(0, 1)
	map_top_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_top_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_divs.append(map_top_div)
	map_vbox.add_child(map_top_div)

	map_cols = BoxContainer.new()
	map_cols.vertical = false
	map_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_cols.add_theme_constant_override("separation", 10)
	map_cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_vbox.add_child(map_cols)

	minimap_expanded = MinimapWidget.new()
	minimap_expanded.is_expanded = true
	minimap_expanded.custom_minimum_size = Vector2(268, 240)
	minimap_expanded.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minimap_expanded.size_flags_vertical = Control.SIZE_EXPAND_FILL
	minimap_expanded.zone_clicked.connect(_on_zone_selected)
	map_cols.add_child(minimap_expanded)

	map_vdiv = ColorRect.new()
	map_vdiv.custom_minimum_size = Vector2(1, 0)
	map_vdiv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_divs.append(map_vdiv)
	map_cols.add_child(map_vdiv)

	map_hdiv_mid = ColorRect.new()
	map_hdiv_mid.custom_minimum_size = Vector2(0, 1)
	map_hdiv_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_hdiv_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_hdiv_mid.visible = false
	map_divs.append(map_hdiv_mid)
	map_cols.add_child(map_hdiv_mid)

	map_zone_scroll = ScrollContainer.new()
	map_zone_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	map_zone_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	map_zone_scroll.follow_focus = false
	map_zone_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_zone_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_cols.add_child(map_zone_scroll)

	map_zone_list = VBoxContainer.new()
	map_zone_list.add_theme_constant_override("separation", 4)
	map_zone_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_zone_list.mouse_filter = Control.MOUSE_FILTER_PASS
	map_zone_scroll.add_child(map_zone_list)

	_set_map_layout(true)

	# 8) Lore / Menu Reader Card
	reader_backdrop = ColorRect.new()
	reader_backdrop.color = Color(0.0, 0.0, 0.0, 0.30)
	reader_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	reader_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	reader_backdrop.visible = false
	reader_backdrop.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			_on_reader_close_pressed()
	)
	root.add_child(reader_backdrop)

	reader_box = ThemeTokens.make_box(Color.WHITE, Color.GRAY, 22, 1, 16, 14, 18, Color(0, 0, 0, 0.30))
	reader_card = PanelContainer.new()
	reader_card.add_theme_stylebox_override("panel", reader_box)
	reader_card.mouse_filter = Control.MOUSE_FILTER_STOP
	reader_card.visible = false
	root.add_child(reader_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reader_card.add_child(rv)

	var rhdr := HBoxContainer.new()
	rhdr.add_theme_constant_override("separation", 8)
	rhdr.alignment = BoxContainer.ALIGNMENT_CENTER
	rhdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reader_header_icon = _make_icon_rect("map", 18)
	rhdr.add_child(reader_header_icon)
	reader_title_lbl = Label.new()
	reader_title_lbl.add_theme_font_size_override("font_size", 15)
	reader_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rhdr.add_child(reader_title_lbl)
	rv.add_child(rhdr)

	reader_div = ColorRect.new()
	reader_div.custom_minimum_size = Vector2(0, 1)
	reader_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(reader_div)

	reader_scroll = ScrollContainer.new()
	reader_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reader_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	reader_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(reader_scroll)

	reader_body_lbl = Label.new()
	reader_body_lbl.add_theme_font_size_override("font_size", 13)
	reader_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reader_scroll.add_child(reader_body_lbl)

	var rfoot := HBoxContainer.new()
	rfoot.alignment = BoxContainer.ALIGNMENT_END
	rfoot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_reader_close = _reg(ThemeTokens.make_btn("Đóng", 13, 20, 0, 20))
	var rcb: Button = btn_reader_close["btn"]
	rcb.custom_minimum_size = Vector2(108, 42)
	rcb.clip_text = false
	rcb.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	rcb.pressed.connect(_on_reader_close_pressed)
	rfoot.add_child(rcb)
	rv.add_child(rfoot)

	# 9) Full-screen Fast Travel Fade Overlay (topmost, click-through)
	fade_overlay = ColorRect.new()
	fade_overlay.color = Color(0.04, 0.04, 0.07, 0.0)
	fade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.visible = false
	root.add_child(fade_overlay)


func _set_map_layout(landscape: bool) -> void:
	var target_mode := 1 if landscape else 0
	if _map_layout_mode == target_mode:
		return
	_map_layout_mode = target_mode
	map_cols.vertical = not landscape
	map_vdiv.visible = landscape
	map_hdiv_mid.visible = not landscape
	if landscape:
		map_cols.add_theme_constant_override("separation", 10)
		map_box.content_margin_left = 14
		map_box.content_margin_right = 14
		map_box.content_margin_top = 10
		map_box.content_margin_bottom = 12
		minimap_expanded.custom_minimum_size = Vector2(268, 240)
		minimap_expanded.size_flags_vertical = Control.SIZE_EXPAND_FILL
		map_zone_scroll.custom_minimum_size = Vector2(180, 0)
		map_zone_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		map_cols.add_theme_constant_override("separation", 8)
		map_box.content_margin_left = 14
		map_box.content_margin_right = 14
		map_box.content_margin_top = 12
		map_box.content_margin_bottom = 14
		minimap_expanded.custom_minimum_size = Vector2(0, 190)
		minimap_expanded.size_flags_vertical = Control.SIZE_EXPAND_FILL
		map_zone_scroll.custom_minimum_size = Vector2(0, 250)
		map_zone_scroll.size_flags_vertical = Control.SIZE_FILL


func _layout_reader(insets: Vector4, vs: Vector2) -> void:
	if reader_card == null:
		return
	var l := insets.x
	var t := insets.y
	var r := insets.z
	var b := insets.w
	var portrait := vs.y > vs.x
	var avail_w := maxf(260.0, vs.x - l - r)
	var avail_h := maxf(180.0, vs.y - t - b)
	var card_w := minf(avail_w - 28.0, 368.0 if portrait else 420.0)
	var card_h := minf(avail_h - 40.0, 340.0 if portrait else 264.0)
	var cx := l + avail_w * 0.5
	var cy := t + avail_h * 0.5
	reader_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	reader_card.offset_left = cx - card_w * 0.5
	reader_card.offset_right = cx + card_w * 0.5
	reader_card.offset_top = maxf(t + 12.0, cy - card_h * 0.5)
	reader_card.offset_bottom = reader_card.offset_top + card_h


func setup_world_map(map_shapes: Dictionary, zones: Array) -> void:
	_map_shapes = map_shapes
	_zones_data = zones
	if minimap_compact:
		minimap_compact.setup(map_shapes, zones, false)
	if minimap_expanded:
		minimap_expanded.setup(map_shapes, zones, true)

	# Remove old zone button entries cleanly before rebuilding
	for ze in zone_btns:
		var old_b: Variant = ze.get("btn", null)
		all_btns.erase(ze)
		if old_b != null and is_instance_valid(old_b):
			(old_b as Node).queue_free()
	zone_btns.clear()

	for i in range(zones.size()):
		var z: Dictionary = zones[i]
		var zname := str(z.get("name", z.get("short", "Khu %d" % (i + 1))))
		var ze := _reg(ThemeTokens.make_btn("", 12, 8, 0, 12))
		var zb: Button = ze["btn"]
		zb.custom_minimum_size = Vector2(0, 38)
		zb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		zb.pressed.connect(func(): _on_zone_selected(idx))

		var zh := HBoxContainer.new()
		zh.set_anchors_preset(Control.PRESET_FULL_RECT)
		zh.offset_left = 8.0
		zh.offset_right = -10.0
		zh.alignment = BoxContainer.ALIGNMENT_CENTER
		zh.add_theme_constant_override("separation", 8)
		zh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zb.add_child(zh)

		var badge_box := ThemeTokens.make_box(Color(1, 1, 1, 0.2), Color(0, 0, 0, 0), 10, 0, 0, 0)
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", badge_box)
		badge.custom_minimum_size = Vector2(20, 20)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_lbl := Label.new()
		badge_lbl.text = str(i + 1)
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(badge_lbl)
		zh.add_child(badge)

		var name_lbl := Label.new()
		name_lbl.text = zname
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zh.add_child(name_lbl)

		var dist_lbl := Label.new()
		dist_lbl.text = "--m"
		dist_lbl.add_theme_font_size_override("font_size", 11)
		dist_lbl.custom_minimum_size = Vector2(36, 0)
		dist_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dist_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dist_lbl.clip_text = false
		dist_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		dist_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zh.add_child(dist_lbl)

		map_zone_list.add_child(zb)
		ze["badge_box"] = badge_box
		ze["badge_lbl"] = badge_lbl
		ze["name_lbl"] = name_lbl
		ze["dist_lbl"] = dist_lbl
		zone_btns.append(ze)

	_tint_zone_btns(ThemeTokens.palette(hud_theme))
	_update_zone_distances(true)


func update_minimap(player_pos: Vector3, player_yaw: float, boat_pos: Vector3, doors_state: Array, fade_alpha: float) -> void:
	_last_player_pos = player_pos
	if absf(fade_alpha - _last_fade_alpha) > 0.002 and fade_overlay:
		_last_fade_alpha = fade_alpha
		var a := clampf(fade_alpha, 0.0, 1.0)
		fade_overlay.color = Color(0.04, 0.04, 0.07, a)
		fade_overlay.visible = a > 0.005
	if minimap_compact:
		minimap_compact.update_state(player_pos, player_yaw, boat_pos, doors_state, hud_theme)
	if minimap_expanded:
		minimap_expanded.update_state(player_pos, player_yaw, boat_pos, doors_state, hud_theme)
	if world_map_open:
		_update_zone_distances(false)


func set_world_map_open(open: bool) -> void:
	world_map_open = open
	if open:
		panel_open = false
		_reader_open = false
		_update_zone_distances(true)
		_tint_zone_btns(ThemeTokens.palette(hud_theme))
		if minimap_expanded:
			minimap_expanded.queue_redraw()
	_refresh_layer_visibility()


func show_reader(title: String, body: String) -> void:
	if title.is_empty():
		_reader_open = false
		_refresh_layer_visibility()
		return
	_reader_open = true
	panel_open = false
	world_map_open = false
	reader_title_lbl.text = title
	reader_body_lbl.text = body
	reader_scroll.scroll_vertical = 0
	_layout_reader(_last_insets, _last_vs)
	_refresh_layer_visibility()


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
	for bx in [scene_box, tour_box, sheet_box, stats_box, minimap_box, map_box, reader_box]:
		if bx:
			bx.bg_color = p["panel_bg"]
			bx.border_color = p["panel_border"]
			bx.shadow_color = p["shadow"]
	if minimap_badge_box:
		minimap_badge_box.bg_color = p["btn_active"]
		minimap_badge_box.border_color = p["btn_active"]
		minimap_badge_box.shadow_color = p["shadow"]
	if minimap_badge_icon:
		minimap_badge_icon.modulate = p["btn_active_text"]
	if minimap_badge_lbl:
		minimap_badge_lbl.add_theme_color_override("font_color", p["btn_active_text"])
	modal_backdrop.color = Color(0.06, 0.03, 0.06, 0.24) if theme_id == 0 else Color(0.0, 0.0, 0.0, 0.34)
	if map_backdrop:
		map_backdrop.color = Color(0.06, 0.03, 0.06, 0.28) if theme_id == 0 else Color(0.0, 0.0, 0.0, 0.40)
	if reader_backdrop:
		reader_backdrop.color = Color(0.06, 0.03, 0.06, 0.30) if theme_id == 0 else Color(0.0, 0.0, 0.0, 0.42)
	scene_lbl.add_theme_color_override("font_color", p["text"])
	scene_chevron.modulate = p["accent"]
	sheet_title.add_theme_color_override("font_color", p["accent"])
	stats_lbl.add_theme_color_override("font_color", p["text"])
	tour_div.color = p["hairline"]
	if map_header_icon:
		map_header_icon.modulate = p["accent"]
	if map_title_lbl:
		map_title_lbl.add_theme_color_override("font_color", p["accent"])
	for d in map_divs:
		d.color = p["hairline"]
	if reader_header_icon:
		reader_header_icon.modulate = p["accent"]
	if reader_title_lbl:
		reader_title_lbl.add_theme_color_override("font_color", p["accent"])
	if reader_body_lbl:
		reader_body_lbl.add_theme_color_override("font_color", p["text"])
	if reader_div:
		reader_div.color = p["hairline"]
	for l in sheet_labels:
		l.add_theme_color_override("font_color", p["text_muted"])
	for d in sheet_divs:
		d.color = p["hairline"]

	ThemeTokens.style_touch_slider(sheet_time_sl, p)
	ThemeTokens.style_hscrollbar(preset_scroll, p)
	ThemeTokens.style_scrollbar(map_zone_scroll, p)
	ThemeTokens.style_scrollbar(reader_scroll, p)

	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	for e in all_btns:
		_style_entry(e, p, bool(e["active"]))
	_tint_sun_btn(p, _last_night)
	_tint_jump_visuals(p)
	_tint_auto_visuals(p, bool(btn_auto.get("active", false)))
	_tint_tour_sheet_visuals(p)
	_tint_interact_visuals(p)
	_tint_zone_btns(p)
	_style_entry(btn_reader_close, p, true)
	if crosshair:
		crosshair.set_state(not _short_mobile_prompt(_interact_prompt_raw, _in_boat, _is_seated).is_empty(), p["accent"])
	if minimap_compact:
		minimap_compact.hud_theme = theme_id
		minimap_compact.queue_redraw()
	if minimap_expanded:
		minimap_expanded.hud_theme = theme_id
		minimap_expanded.queue_redraw()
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

	# Compact Minimap cleanly below scene_pill (respects left punch-hole inset)
	var mm_sz := 72.0 if portrait else 88.0
	minimap_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	minimap_wrap.custom_minimum_size = Vector2(mm_sz, mm_sz)
	minimap_wrap.offset_left = l + tr_edge
	minimap_wrap.offset_top = t + 60.0
	minimap_wrap.offset_right = l + tr_edge + mm_sz
	minimap_wrap.offset_bottom = t + 60.0 + mm_sz

	# High-contrast "Bản đồ" pill directly below minimap canvas (zero overlap with arrow/joystick)
	if minimap_badge:
		minimap_badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
		minimap_badge.custom_minimum_size = Vector2(mm_sz, 22.0)
		minimap_badge.offset_left = l + tr_edge
		minimap_badge.offset_top = t + 60.0 + mm_sz + 5.0
		minimap_badge.offset_right = l + tr_edge + mm_sz
		minimap_badge.offset_bottom = t + 60.0 + mm_sz + 5.0 + 22.0

	# Telemetry pill placed beside compact minimap (zero overlap!)
	stats_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
	stats_pill.offset_left = l + tr_edge + mm_sz + 8.0
	stats_pill.offset_top = t + 60.0
	stats_pill.offset_right = l + tr_edge + mm_sz + 18.0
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
	var cb: Button = btn_crouch["btn"]
	var ib: Button = btn_interact["btn"]
	var mb: Button = btn_mode_cycle["btn"]
	_set_btn_radius_pad(btn_crouch, 44, 11)
	_set_btn_radius_pad(btn_interact, 58, 14)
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

		cb.offset_right = -(r + 160.0)
		cb.offset_left = -(r + 204.0)
		cb.offset_bottom = -(b + 34.0)
		cb.offset_top = -(b + 78.0)

		mb.offset_right = -(r + 12.0)
		mb.offset_left = -(r + 92.0)
		mb.offset_bottom = -(b + 102.0)
		mb.offset_top = -(b + 142.0)

		ib.offset_right = -(r + 106.0)
		ib.offset_left = -(r + 164.0)
		ib.offset_bottom = -(b + 104.0)
		ib.offset_top = -(b + 162.0)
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

		cb.offset_right = -(r + 166.0)
		cb.offset_left = -(r + 210.0)
		cb.offset_bottom = -(b + 24.0)
		cb.offset_top = -(b + 68.0)

		mb.offset_right = -(r + 14.0)
		mb.offset_left = -(r + 94.0)
		mb.offset_bottom = -(b + 102.0)
		mb.offset_top = -(b + 142.0)

		ib.offset_right = -(r + 108.0)
		ib.offset_left = -(r + 166.0)
		ib.offset_bottom = -(b + 108.0)
		ib.offset_top = -(b + 166.0)

	_layout_interact_chip(insets, vs)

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

	# World Map Fast Travel Overlay (landscape <=580x330dp, portrait <=384x540dp)
	_set_map_layout(landscape)
	var mcx := l + avail_w * 0.5
	var mcy := t + avail_h * 0.5
	map_modal.set_anchors_preset(Control.PRESET_TOP_LEFT)
	if landscape:
		var mw := minf(avail_w - 24.0, 580.0)
		var mh := minf(avail_h - 16.0, 330.0)
		var inner_h := maxf(180.0, mh - 75.0)
		minimap_expanded.custom_minimum_size = Vector2(clampf(mw * 0.46, 180.0, 268.0), inner_h - 6.0)
		map_modal.offset_left = mcx - mw * 0.5
		map_modal.offset_right = mcx + mw * 0.5
		map_modal.offset_top = maxf(t + 8.0, mcy - mh * 0.5)
		map_modal.offset_bottom = map_modal.offset_top + mh
	else:
		var mw := minf(avail_w - 28.0, 384.0)
		var mh := minf(avail_h - 48.0, 540.0)
		var avail_cols_h := maxf(240.0, mh - 81.0)
		var list_h := clampf(avail_cols_h - 190.0, 150.0, 252.0)
		map_zone_scroll.custom_minimum_size = Vector2(0, list_h)
		minimap_expanded.custom_minimum_size = Vector2(0, clampf(avail_cols_h - list_h - 17.0, 148.0, 210.0))
		map_modal.offset_left = mcx - mw * 0.5
		map_modal.offset_right = mcx + mw * 0.5
		map_modal.offset_top = maxf(t + 16.0, mcy - mh * 0.5)
		map_modal.offset_bottom = map_modal.offset_top + mh

	_layout_reader(insets, vs)


func sync_state(st: Dictionary) -> void:
	var p := ThemeTokens.palette(hud_theme)
	var vm: int = int(st.get("view_mode", 2))
	var collapsed: bool = bool(st.get("collapsed", false))
	var is_land: bool = bool(st.get("is_landscape", true))
	_in_play = (vm != 2)
	_collapsed = collapsed

	_interact_prompt_raw = str(st.get("interact_prompt", ""))
	_interact_kind = str(st.get("interact_kind", ""))
	_is_crouching = bool(st.get("is_crouching", false))
	_is_seated = bool(st.get("is_seated", false))
	_in_boat = bool(st.get("in_boat", false))
	if st.has("world_map_open"):
		world_map_open = bool(st.get("world_map_open", false))
	_active_zone_idx = int(st.get("active_zone_idx", -1))

	stats_pill.visible = bool(st.get("stats_visible", false)) and not collapsed

	var prompt_txt := _short_mobile_prompt(_interact_prompt_raw, _in_boat, _is_seated)
	if interact_chip_lbl.text != prompt_txt:
		interact_chip_lbl.text = prompt_txt
		_layout_interact_chip(_last_insets, _last_vs)
	if crosshair:
		crosshair.set_state(not prompt_txt.is_empty(), p["accent"])

	_refresh_layer_visibility()

	_style_entry(btn_jump, p, true)
	_tint_jump_visuals(p)
	_style_entry(btn_sprint, p, bool(st.get("touch_sprint", false)))
	_style_entry(btn_crouch, p, _is_crouching)
	_style_entry(btn_interact, p, true)
	_tint_interact_visuals(p)
	_tint_zone_btns(p)
	var m_txt := "1P" if vm == 0 else "3P"
	if (btn_mode_cycle["btn"] as Button).text != m_txt:
		(btn_mode_cycle["btn"] as Button).text = m_txt
	_style_entry(btn_mode_cycle, p, false)

	var pname := str(st.get("preset_name", ""))
	var sc_txt := pname if not pname.is_empty() else "Cổ trấn Huy Châu"
	if scene_lbl.text != sc_txt:
		scene_lbl.text = sc_txt
		_layout_scene_pill(_last_insets, _last_vs)

	var n: float = float(st.get("night", 0.08))
	if not sheet_time_sl.is_dragging():
		_last_night = n
		sheet_time_sl.set_value_no_signal(n)
		var nv_txt := "%d%%" % int(round(n * 100.0))
		if sheet_time_val.text != nv_txt:
			sheet_time_val.text = nv_txt
	_tint_sun_btn(p, _last_night)

	for m in tour_mode_btns:
		_style_entry(tour_mode_btns[m], p, int(m) == vm)
	_style_entry(btn_sheet_from_tour, p, false)
	_tint_tour_sheet_visuals(p)

	var pidx := int(st.get("preset_idx", 0))
	for i in range(preset_btns.size()):
		_style_entry(preset_btns[i], p, i == pidx)

	var hq := bool(st.get("high_quality", true))
	_style_entry(btn_gfx, p, hq)
	var gfx_txt := "Cao" if hq else "Nhẹ"
	if (btn_gfx["btn"] as Button).text != gfx_txt:
		(btn_gfx["btn"] as Button).text = gfx_txt

	var muted := bool(st.get("audio_muted", false))
	var aud_ic := _load_icon("volume_off" if muted else "volume_on")
	if (btn_audio["btn"] as Button).icon != aud_ic:
		(btn_audio["btn"] as Button).icon = aud_ic
	var aud_txt := "Tắt" if muted else "Bật"
	if (btn_audio["btn"] as Button).text != aud_txt:
		(btn_audio["btn"] as Button).text = aud_txt
	_style_entry(btn_audio, p, not muted)

	var auto_on := bool(st.get("auto_tour", false))
	if auto_icon_rect:
		var ai := _load_icon("pause" if auto_on else "play")
		if auto_icon_rect.texture != ai:
			auto_icon_rect.texture = ai
	if auto_lbl:
		var al_txt := "Dừng Tour" if auto_on else "Auto Tour"
		if auto_lbl.text != al_txt:
			auto_lbl.text = al_txt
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
	if panel_open:
		world_map_open = false
		_reader_open = false
	host.hud_request_sync()


func set_panel_open(open: bool) -> void:
	panel_open = open
	if open:
		world_map_open = false
		_reader_open = false
	host.hud_request_sync()
