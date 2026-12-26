class_name ThemeTokens
extends RefCounted

## Shared WCAG-checked Sakura (light) & Midnight (dark) palettes, plus distinct
## per-OS chrome geometry (Windows Fluent, Linux Adwaita, Android Material You).

const LOGO_PATH := "res://assets/icons/logo_emblem.png"
const SPLASH_PATH := "res://assets/icons/splash_logo.png"
const UI_ICON_DIR := "res://assets/icons/ui/"

static var _cached_logo: Texture2D
static var _cached_ui_icons: Dictionary = {}


static func get_logo() -> Texture2D:
	if _cached_logo == null and ResourceLoader.exists(LOGO_PATH):
		_cached_logo = load(LOGO_PATH) as Texture2D
	return _cached_logo


static func get_ui_icon(icon_name: String) -> Texture2D:
	if _cached_ui_icons.has(icon_name):
		return _cached_ui_icons[icon_name] as Texture2D
	var path := UI_ICON_DIR + icon_name + ".png"
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_cached_ui_icons[icon_name] = tex
		return tex
	_cached_ui_icons[icon_name] = null
	return null


static func palette(theme_id: int) -> Dictionary:
	if theme_id == 0:
		# Sakura light frosted glass (all text tokens WCAG AA >= 4.5:1)
		return {
			"panel_bg": Color(0.995, 0.968, 0.972, 0.88),
			"panel_alt": Color(0.980, 0.935, 0.948, 0.92),
			"panel_border": Color(0.86, 0.44, 0.59, 0.55),
			"hairline": Color(0.76, 0.36, 0.50, 0.24),
			"shadow": Color(0.32, 0.08, 0.18, 0.18),
			"btn_bg": Color(1.0, 1.0, 1.0, 0.90),
			"btn_hover": Color(0.99, 0.88, 0.92, 0.98),
			"btn_active": Color(0.70, 0.18, 0.36, 0.98),
			"btn_active_text": Color(1.0, 1.0, 1.0, 1.0),
			"btn_border": Color(0.80, 0.36, 0.52, 0.42),
			"text": Color(0.24, 0.10, 0.16, 1.0),
			"text_muted": Color(0.42, 0.22, 0.30, 1.0),
			"accent": Color(0.68, 0.18, 0.36, 1.0),
			"sun": Color(0.56, 0.24, 0.02, 1.0),
			"night": Color(0.28, 0.26, 0.62, 1.0),
			"pill_bg": Color(0.995, 0.965, 0.970, 0.86),
			"track": Color(0.80, 0.36, 0.52, 0.24),
			"fill": Color(0.84, 0.32, 0.51, 0.95),
			"knob": Color(1.0, 1.0, 1.0, 1.0),
			"knob_edge": Color(0.78, 0.28, 0.46, 1.0),
			"joy_fill": Color(1.0, 0.96, 0.97, 0.26),
			"joy_line": Color(0.92, 0.46, 0.64, 0.88),
			"joy_inner": Color(0.92, 0.46, 0.64, 0.34),
			"joy_knob": Color(0.98, 0.66, 0.78, 0.94),
			"joy_edge": Color(1.0, 1.0, 1.0, 0.96),
			"badge_bg": Color(0.82, 0.28, 0.47, 0.14),
			"overlay_dim": Color(0.14, 0.05, 0.10, 0.44),
			"accent_gold": Color(0.72, 0.44, 0.04, 1.0),
			"prompt_bg": Color(0.995, 0.968, 0.972, 0.94),
			"modal_bg": Color(0.995, 0.972, 0.976, 0.96),
			"card_item_bg": Color(1.0, 1.0, 1.0, 0.78),
			"card_item_border": Color(0.82, 0.38, 0.54, 0.32),
			"keycap_bg": Color(0.70, 0.18, 0.36, 0.14),
			"fade_col": Color(0.05, 0.03, 0.06, 1.0),
		}
	# Midnight indigo + amber gold (classic Huizhou night aesthetic)
	return {
		"panel_bg": Color(0.075, 0.082, 0.130, 0.88),
		"panel_alt": Color(0.105, 0.115, 0.175, 0.94),
		"panel_border": Color(0.95, 0.76, 0.42, 0.46),
		"hairline": Color(0.95, 0.76, 0.42, 0.20),
		"shadow": Color(0.0, 0.0, 0.0, 0.36),
		"btn_bg": Color(0.14, 0.15, 0.22, 0.84),
		"btn_hover": Color(0.24, 0.20, 0.18, 0.96),
		"btn_active": Color(0.93, 0.72, 0.34, 0.96),
		"btn_active_text": Color(0.11, 0.08, 0.05, 1.0),
		"btn_border": Color(0.95, 0.76, 0.42, 0.36),
		"text": Color(0.96, 0.93, 0.87, 1.0),
		"text_muted": Color(0.76, 0.73, 0.68, 1.0),
		"accent": Color(0.98, 0.81, 0.48, 1.0),
		"sun": Color(1.0, 0.74, 0.36, 1.0),
		"night": Color(0.68, 0.79, 1.0, 1.0),
		"pill_bg": Color(0.075, 0.082, 0.130, 0.84),
		"track": Color(1.0, 1.0, 1.0, 0.18),
		"fill": Color(0.95, 0.74, 0.36, 0.92),
		"knob": Color(1.0, 0.88, 0.60, 1.0),
		"knob_edge": Color(0.45, 0.28, 0.10, 1.0),
		"joy_fill": Color(0.07, 0.08, 0.12, 0.34),
		"joy_line": Color(0.95, 0.76, 0.42, 0.56),
		"joy_inner": Color(1.0, 0.86, 0.58, 0.20),
		"joy_knob": Color(0.96, 0.76, 0.38, 0.86),
		"joy_edge": Color(1.0, 0.95, 0.84, 0.90),
		"badge_bg": Color(0.95, 0.76, 0.42, 0.16),
		"overlay_dim": Color(0.02, 0.02, 0.05, 0.58),
		"accent_gold": Color(1.0, 0.78, 0.30, 1.0),
		"prompt_bg": Color(0.075, 0.082, 0.130, 0.94),
		"modal_bg": Color(0.072, 0.080, 0.128, 0.96),
		"card_item_bg": Color(0.12, 0.13, 0.20, 0.84),
		"card_item_border": Color(0.95, 0.76, 0.42, 0.30),
		"keycap_bg": Color(0.95, 0.76, 0.42, 0.18),
		"fade_col": Color(0.03, 0.03, 0.06, 1.0),
	}


static func make_box(bg: Color, border: Color, radius: int, border_w: int = 1, pad_x: int = 10, pad_y: int = 6, shadow_sz: int = 0, shadow_col: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if shadow_sz > 0 and shadow_col.a > 0.0:
		s.shadow_size = shadow_sz
		s.shadow_color = shadow_col
		s.shadow_offset = Vector2(0, 3)
	return s


static func make_btn(text: String, fsize: int, pad_x: int, pad_y: int, radius: int) -> Dictionary:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	var sn := make_box(Color.WHITE, Color.GRAY, radius, 1, pad_x, pad_y)
	var sh := make_box(Color.WHITE, Color.GRAY, radius, 1, pad_x, pad_y)
	b.add_theme_stylebox_override("normal", sn)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	return {"btn": b, "n": sn, "h": sh, "active": false, "radius": radius, "px": pad_x, "py": pad_y}


static func style_btn(entry: Dictionary, p: Dictionary, is_active: bool) -> void:
	entry["active"] = is_active
	var fg: Color = p["btn_active_text"] if is_active else p["text"]
	var bg: Color = p["btn_active"] if is_active else p["btn_bg"]
	var bd: Color = p["btn_active"] if is_active else p["btn_border"]
	var hv: Color = p["btn_active"] if is_active else p["btn_hover"]
	var hbd: Color = p["btn_active"] if is_active else p["panel_border"]
	var tint_ic := bool(entry.get("tint_icon", false))
	# Skip redundant StyleBox/theme mutations to avoid costly Godot font-fallback invalidation stalls
	if (
		entry.has("_s_act")
		and bool(entry["_s_act"]) == is_active
		and (entry["_s_fg"] as Color) == fg
		and (entry["_s_bg"] as Color) == bg
		and (entry["_s_bd"] as Color) == bd
	):
		return
	entry["_s_act"] = is_active
	entry["_s_fg"] = fg
	entry["_s_bg"] = bg
	entry["_s_bd"] = bd
	var b: Button = entry["btn"]
	var sn: StyleBoxFlat = entry["n"]
	var sh: StyleBoxFlat = entry["h"]
	sn.bg_color = bg
	sn.border_color = bd
	sh.bg_color = hv
	sh.border_color = hbd
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, fg)
	if tint_ic:
		for ck in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(ck, fg)


static func dot_tex(fill: Color, edge: Color, r: int = 8) -> ImageTexture:
	var sz := r * 2 + 4
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz, sz) * 0.5 - Vector2(0.5, 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(c)
			var a := clampf(float(r) + 0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := edge if d > float(r) - 1.8 else fill
			col.a *= a
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func style_slider(sl: HSlider, p: Dictionary) -> void:
	sl.focus_mode = Control.FOCUS_NONE
	var tr := StyleBoxFlat.new()
	tr.bg_color = p["track"]
	tr.set_corner_radius_all(4)
	tr.content_margin_top = 4
	tr.content_margin_bottom = 4
	var fi := StyleBoxFlat.new()
	fi.bg_color = p["fill"]
	fi.set_corner_radius_all(4)
	fi.content_margin_top = 4
	fi.content_margin_bottom = 4
	sl.add_theme_stylebox_override("slider", tr)
	sl.add_theme_stylebox_override("grabber_area", fi)
	sl.add_theme_stylebox_override("grabber_area_highlight", fi)
	var d := dot_tex(p["knob"], p["knob_edge"], 8)
	sl.add_theme_icon_override("grabber", d)
	sl.add_theme_icon_override("grabber_highlight", d)


static func style_touch_slider(sl: TouchSlider, p: Dictionary) -> void:
	if sl == null:
		return
	sl.apply_colors(p["track"], p["fill"], p["knob"], p["knob_edge"], p["accent"])


static func style_scrollbar(sc: ScrollContainer, p: Dictionary) -> void:
	if sc == null:
		return
	var vb := sc.get_v_scroll_bar()
	if vb == null:
		return
	vb.focus_mode = Control.FOCUS_NONE
	vb.custom_minimum_size.x = 6
	var track := StyleBoxFlat.new()
	track.bg_color = p["track"]
	track.set_corner_radius_all(3)
	track.content_margin_left = 1
	track.content_margin_right = 1
	var ac: Color = p["accent"]
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(ac.r, ac.g, ac.b, 0.48)
	grab.set_corner_radius_all(3)
	var grab_h := StyleBoxFlat.new()
	grab_h.bg_color = Color(ac.r, ac.g, ac.b, 0.78)
	grab_h.set_corner_radius_all(3)
	vb.add_theme_stylebox_override("scroll", track)
	vb.add_theme_stylebox_override("scroll_focus", track)
	vb.add_theme_stylebox_override("grabber", grab)
	vb.add_theme_stylebox_override("grabber_highlight", grab_h)
	vb.add_theme_stylebox_override("grabber_pressed", grab_h)


static func style_vscrollbar(sc: ScrollContainer, p: Dictionary) -> void:
	style_scrollbar(sc, p)


static func style_hscrollbar(sc: ScrollContainer, p: Dictionary) -> void:
	if sc == null:
		return
	var hb := sc.get_h_scroll_bar()
	if hb == null:
		return
	hb.focus_mode = Control.FOCUS_NONE
	hb.custom_minimum_size.y = 5
	var track := StyleBoxFlat.new()
	track.bg_color = p["track"]
	track.set_corner_radius_all(3)
	track.content_margin_top = 1
	track.content_margin_bottom = 1
	var ac: Color = p["accent"]
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(ac.r, ac.g, ac.b, 0.48)
	grab.set_corner_radius_all(3)
	var grab_h := StyleBoxFlat.new()
	grab_h.bg_color = Color(ac.r, ac.g, ac.b, 0.78)
	grab_h.set_corner_radius_all(3)
	hb.add_theme_stylebox_override("scroll", track)
	hb.add_theme_stylebox_override("scroll_focus", track)
	hb.add_theme_stylebox_override("grabber", grab)
	hb.add_theme_stylebox_override("grabber_highlight", grab_h)
	hb.add_theme_stylebox_override("grabber_pressed", grab_h)


static func make_logo_rect(sz: int) -> PanelContainer:
	var pad := 3
	var inner := maxi(14, sz - pad * 2)
	var badge := PanelContainer.new()
	var bx := make_box(Color(0.08, 0.09, 0.15, 1.0), Color(0.95, 0.76, 0.42, 0.45), int(ceil(float(sz) * 0.5)), 1, pad, pad)
	badge.add_theme_stylebox_override("panel", bx)
	badge.custom_minimum_size = Vector2(sz, sz)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.texture = get_logo()
	tr.custom_minimum_size = Vector2(inner, inner)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(tr)
	return badge
