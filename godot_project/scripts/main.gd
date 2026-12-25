extends Node3D

## Huizhou Ancient Water Town (Wunvzhou-inspired) Interactive Mobile 3D Map — v2.0
## Godot 4.8 GL Compatibility (GLES3)
## Features: Baked Vertex AO + Eave Glow Wall-Wash, Aspect-Matched Planar Water Reflection
##           (unoccluded & toggleable High/Low mobile tiers), 1P + 3P (SpringArm Raycast) +
##           Tour/Orbit (6 video presets), Smooth Sunset<->Dusk<->Blue-Hour, Petals & Fireflies, Audio.

enum ViewMode { FIRST_PERSON, THIRD_PERSON, TOUR }

const META_PATH := "res://assets/models/town_meta.json"
const GLB_PATH := "res://assets/models/huizhou_town.glb"
const AUDIO_PATH := "res://assets/audio/ambient_huizhou.ogg"

var meta: Dictionary = {}
var presets: Array = []
var view_mode: int = ViewMode.TOUR
var active_preset_idx: int = 3
var night_factor: float = 0.08
var target_night: float = 0.08
var auto_tour: bool = false
var auto_tour_timer: float = 0.0
var auto_tour_interval: float = 6.0
var high_quality: bool = true  # true = Planar mirror reflection; false = ultra-light analytic water

# Scene refs
var town_root: Node3D
var boat_root: Node3D
var boat_base_y: float = -0.55
var water_y: float = -0.55
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var water_mats: Array[ShaderMaterial] = []
var wall_mats: Array[ShaderMaterial] = []
var sway_mats: Array[ShaderMaterial] = []
var emissive_mats: Array[Dictionary] = []
var warm_lights: Array[Dictionary] = []
var fireflies: GPUParticles3D
var petals: GPUParticles3D
var audio_player: AudioStreamPlayer
var audio_muted: bool = false

# Planar Mirror Reflection SubViewport
var refl_vp: SubViewport
var refl_cam: Camera3D
var refl_frame_counter: int = 0
var last_refl_xf: Transform3D = Transform3D.IDENTITY

# Player / Camera
var player: CharacterBody3D
var player_visual: Node3D
var player_lantern_light: OmniLight3D
var camera: Camera3D
var cam_yaw: float = 0.0
var cam_pitch: float = -0.08
var third_person_dist: float = 4.2
var tour_pos: Vector3 = Vector3(0.35, 2.75, 11.4)
var tour_target: Vector3 = Vector3(-0.1, 2.05, -16.5)
var tour_fov: float = 56.0
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.14
var orbit_dist: float = 12.0
var orbit_pivot: Vector3 = Vector3(0.0, 2.5, -6.0)
var tour_transition_t: float = 1.0
var tour_from_pos: Vector3 = Vector3.ZERO
var tour_from_target: Vector3 = Vector3.ZERO
var tour_from_fov: float = 56.0
var tour_to_pos: Vector3 = Vector3.ZERO
var tour_to_target: Vector3 = Vector3.ZERO
var tour_to_fov: float = 56.0
var is_orbit_custom: bool = false

# Input state
var joy_vec: Vector2 = Vector2.ZERO
var drag_touch_idx: int = -1
var mouse_dragging: bool = false
var mouse_captured: bool = false
var touch_sprint_active: bool = false
var active_touches: Dictionary = {}
var last_pinch_dist: float = 0.0
var bob_time: float = 0.0
var elapsed_time: float = 0.0

# Platform-adaptive UI state (Android/iOS vs Windows/Linux Desktop)
var is_mobile_os: bool = false
var force_mobile_ui: bool = false
var show_touch_controls: bool = false
var platform_label: String = "Desktop"

# HUD refs
var hud_layer: CanvasLayer
var hud_root: Control
var top_panel: PanelContainer
var bottom_panel: PanelContainer
var joystick: TouchJoystick
var jump_btn: Button
var sprint_btn: Button
var touch_toggle_btn: Button
var fullscreen_btn: Button
var desktop_hint_label: Label
var crosshair_dot: ColorRect
var mode_buttons: Dictionary = {}
var preset_buttons: Array[Button] = []
var time_slider: HSlider
var time_label: Label
var stats_label: Label
var stats_visible: bool = false
var hud_collapsed: bool = false
var caption_label: Label
var audio_btn: Button
var gfx_btn: Button
var auto_btn: Button
var collapse_btn: Button

# HUD theme: 0 = Sakura sáng nhẹ (mặc định), 1 = Đêm tối (cổ điển)
const SETTINGS_PATH := "user://pctg_settings.cfg"
var hud_theme: int = 0
var hud_theme_forced: bool = false
var hud_glass: StyleBoxFlat
var hud_title: Label
var hud_sun_lbl: Label
var hud_night_lbl: Label
var theme_btn: Button
var hud_btns: Array[Dictionary] = []

# CLI Verification mode (debug builds only)
var verify_dir: String = ""
var shot_hud_path: String = ""
var shot_hud_wait: int = 0
var verify_stage: int = 0
var verify_wait: int = 0
var verify_elapsed: float = 0.0
var verify_shots: Array = []


func _ready() -> void:
	_parse_user_args()
	_detect_platform()
	_load_settings()
	_load_meta()
	_setup_environment()
	_setup_reflection_viewport()
	_load_and_patch_town()
	_build_colliders()
	_build_warm_lights()
	_build_ambient_particles()
	_build_player_and_camera()
	_setup_audio()
	_build_hud()
	get_viewport().size_changed.connect(_apply_safe_area)

	apply_preset(0, true)
	_update_mode_ui()
	_apply_quality_tier()
	_apply_lighting_state()
	_apply_safe_area()
	if not verify_dir.is_empty():
		_init_verify_shots()
		if hud_root:
			hud_root.visible = false
		if player_visual:
			player_visual.visible = false
	elif not shot_hud_path.is_empty():
		_set_view_mode(ViewMode.FIRST_PERSON)
		apply_preset(3, true)
		_update_mode_ui()
		_apply_safe_area()


func _detect_platform() -> void:
	is_mobile_os = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or force_mobile_ui
	show_touch_controls = is_mobile_os
	if OS.has_feature("android") or force_mobile_ui:
		platform_label = "Android"
	elif OS.has_feature("ios"):
		platform_label = "iOS"
	elif OS.has_feature("windows"):
		platform_label = "Windows"
	elif OS.has_feature("linux"):
		platform_label = "Linux"
	else:
		platform_label = OS.get_name()
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_keep_on(true)
	if not is_mobile_os:
		DisplayServer.window_set_title("Cổ trấn Huy Châu v2.0 — %s" % platform_label)
		DisplayServer.window_set_min_size(Vector2i(640, 360))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android Back button: expand HUD -> exit 1P/3P to Tour -> quit cleanly
		if hud_collapsed:
			_toggle_collapse()
		elif view_mode != ViewMode.TOUR:
			_set_view_mode(ViewMode.TOUR)
		else:
			get_tree().quit(0)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_mouse_capture()
		mouse_dragging = false
		drag_touch_idx = -1
		active_touches.clear()
		last_pinch_dist = 0.0
		touch_sprint_active = false
		_update_sprint_btn()
		joy_vec = Vector2.ZERO
		if joystick:
			joystick._reset()


func _parse_user_args() -> void:
	if not OS.is_debug_build():
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--verify-shots="):
			var raw_arg := arg.trim_prefix("--verify-shots=")
			if not raw_arg.is_empty() and not raw_arg.contains("..") and not raw_arg.contains("://"):
				verify_dir = raw_arg.simplify_path()
		elif arg.begins_with("--shot-hud="):
			var raw_hud := arg.trim_prefix("--shot-hud=")
			if not raw_hud.is_empty() and not raw_hud.contains("..") and not raw_hud.contains("://") and raw_hud.to_lower().ends_with(".png"):
				shot_hud_path = raw_hud.simplify_path()
		elif arg == "--simulate-mobile":
			force_mobile_ui = true
		elif arg == "--hud-theme=dark":
			hud_theme = 1
			hud_theme_forced = true
		elif arg == "--hud-theme=sakura":
			hud_theme = 0
			hud_theme_forced = true
		elif arg == "--quality=low" or arg == "--low-quality":
			high_quality = false


func _exit_tree() -> void:
	if audio_player:
		audio_player.stop()
		audio_player.stream = null


func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		push_error("Missing town_meta.json at " + META_PATH)
		return
	var txt := FileAccess.get_file_as_string(META_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		meta = parsed
		presets = meta.get("presets", [])
		water_y = float(meta.get("water_y", -0.55))


func _setup_environment() -> void:
	var sky_shader := load("res://shaders/sunset_night_sky.gdshader") as Shader
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = sky_shader

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02
	env.glow_enabled = true
	env.glow_intensity = 0.36
	env.glow_strength = 0.85
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.56, 0.26)
	env.fog_density = 0.0068
	env.fog_sky_affect = 0.20

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunMoonLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 52.0
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.2
	add_child(sun_light)


func _setup_reflection_viewport() -> void:
	# Aspect-matched lightweight mirrored camera SubViewport (throttled UPDATE_ONCE for mobile speed)
	refl_vp = SubViewport.new()
	refl_vp.name = "PlanarReflVP"
	refl_vp.size = Vector2i(365, 205)
	refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	refl_vp.msaa_3d = Viewport.MSAA_DISABLED
	refl_vp.transparent_bg = false
	refl_vp.use_hdr_2d = false
	add_child(refl_vp)
	_update_reflection_vp_size()

	refl_cam = Camera3D.new()
	refl_cam.name = "PlanarReflCam"
	refl_cam.cull_mask = 1  # excludes water & Town_Soil on layer 2 so nothing occludes from below!
	refl_cam.near = 0.15
	refl_cam.far = 140.0
	refl_vp.add_child(refl_cam)


func _update_reflection_vp_size() -> void:
	if not refl_vp or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vs := vp.get_visible_rect().size
	if vs.x < 16.0 or vs.y < 16.0:
		return
	var rw: int
	var rh: int
	if vs.x >= vs.y:
		rw = clampi(int(round(vs.x * 0.38)), 180, 448)
		rh = clampi(int(round(float(rw) * (vs.y / vs.x))), 180, 448)
	else:
		rh = clampi(int(round(vs.y * 0.38)), 180, 448)
		rw = clampi(int(round(float(rh) * (vs.x / vs.y))), 180, 448)
	var target_sz := Vector2i(rw, rh)
	if refl_vp.size != target_sz:
		refl_vp.size = target_sz
		if high_quality:
			refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _load_and_patch_town() -> void:
	var packed := load(GLB_PATH) as PackedScene
	if packed == null:
		push_error("Failed to load GLB: " + GLB_PATH)
		return
	town_root = packed.instantiate() as Node3D
	add_child(town_root)

	var water_sh := load("res://shaders/canal_water.gdshader") as Shader
	var wall_sh := load("res://shaders/huizhou_wall.gdshader") as Shader
	var pbr_ao_sh := load("res://shaders/huizhou_pbr_ao.gdshader") as Shader
	var sway_sh := load("res://shaders/foliage_sway.gdshader") as Shader

	var spots_raw: Array = meta.get("lights_purple_spots", [])
	var spots_vec2 := PackedVector2Array()
	for i in range(9):
		if i < spots_raw.size():
			spots_vec2.append(Vector2(float(spots_raw[i][0]), float(spots_raw[i][1])))
		else:
			spots_vec2.append(Vector2(0.0, 999.0))

	_traverse_patch(town_root, water_sh, wall_sh, pbr_ao_sh, sway_sh, spots_vec2)


func _load_tex(fname: String) -> Texture2D:
	return load("res://assets/textures/" + fname) as Texture2D


func _traverse_patch(node: Node, water_sh: Shader, wall_sh: Shader, pbr_ao_sh: Shader, sway_sh: Shader, spots_vec2: PackedVector2Array) -> void:
	if node.name == "Boat_Awning_Root":
		boat_root = node as Node3D
		boat_base_y = boat_root.position.y

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm := mi.name

		if nm == "Water_Canal" or nm == "Water_Pond":
			var wm := ShaderMaterial.new()
			wm.shader = water_sh
			wm.set_shader_parameter("is_pond", 1.0 if nm == "Water_Pond" else 0.0)
			wm.set_shader_parameter("wave_amp", 0.006 if nm == "Water_Pond" else 0.009)
			wm.set_shader_parameter("ripple_scale", 0.95 if nm == "Water_Pond" else 1.35)
			wm.set_shader_parameter("purple_spots", spots_vec2)
			wm.set_shader_parameter("use_planar", 1.0 if high_quality else 0.0)
			wm.set_shader_parameter("reflection_tex", refl_vp.get_texture())
			mi.material_override = wm
			mi.layers = 2  # hidden from planar reflection camera!
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water_mats.append(wm)

		elif nm == "Town_Plaster" or nm == "Town_PlasterAged":
			var sm := ShaderMaterial.new()
			sm.shader = wall_sh
			var aged := (nm == "Town_PlasterAged")
			sm.set_shader_parameter("albedo_tex", _load_tex("plaster_aged_albedo.jpg" if aged else "plaster_huizhou_albedo.jpg"))
			sm.set_shader_parameter("normal_tex", _load_tex("plaster_huizhou_nor.jpg"))
			sm.set_shader_parameter("arm_tex", _load_tex("plaster_huizhou_arm.jpg"))
			sm.set_shader_parameter("is_aged", 1.0 if aged else 0.0)
			mi.material_override = sm
			wall_mats.append(sm)

		elif nm in ["Town_Roof", "Town_Paving", "Town_Stone", "Town_WoodDark", "Town_WoodWarm", "Town_Bark", "Boat_Hull"]:
			var pm := ShaderMaterial.new()
			pm.shader = pbr_ao_sh
			var is_roof := 0.0
			if nm == "Town_Roof":
				pm.set_shader_parameter("albedo_tex", _load_tex("roof_tile_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("roof_tile_nor.jpg"))
				pm.set_shader_parameter("arm_tex", _load_tex("roof_tile_arm.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 1.0)
				is_roof = 1.0
			elif nm == "Town_Paving":
				pm.set_shader_parameter("albedo_tex", _load_tex("paving_bluestone_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("paving_bluestone_nor.jpg"))
				pm.set_shader_parameter("arm_tex", _load_tex("paving_bluestone_arm.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 1.0)
			elif nm == "Town_Stone":
				pm.set_shader_parameter("albedo_tex", _load_tex("stone_moss_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("stone_moss_nor.jpg"))
				pm.set_shader_parameter("arm_tex", _load_tex("stone_moss_arm.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 1.0)
			elif nm == "Town_WoodDark" or nm == "Boat_Hull":
				pm.set_shader_parameter("albedo_tex", _load_tex("wood_dark_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("wood_dark_nor.jpg"))
				pm.set_shader_parameter("arm_tex", _load_tex("wood_dark_arm.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 1.0)
				pm.set_shader_parameter("normal_scale", 0.55)
			elif nm == "Town_WoodWarm":
				pm.set_shader_parameter("albedo_tex", _load_tex("wood_warm_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("wood_dark_nor.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 0.0)
				pm.set_shader_parameter("base_rough", 0.62)
				pm.set_shader_parameter("normal_scale", 0.50)
			elif nm == "Town_Bark":
				pm.set_shader_parameter("albedo_tex", _load_tex("wood_bark_albedo.jpg"))
				pm.set_shader_parameter("normal_tex", _load_tex("wood_bark_nor.jpg"))
				pm.set_shader_parameter("has_normal", 1.0)
				pm.set_shader_parameter("has_arm", 0.0)
				pm.set_shader_parameter("base_rough", 0.92)
			pm.set_shader_parameter("is_roof", is_roof)
			mi.material_override = pm
			wall_mats.append(pm)

		elif nm in ["Foliage_Willow", "Foliage_Leaves", "Foliage_FlowersRed", "Foliage_LotusLeaves", "Foliage_Ivy"]:
			var tex_file := "leaf_cluster.png"
			var sway_amp := 0.045
			var has_sway := 1.0
			if nm == "Foliage_Willow":
				tex_file = "willow_frond.png"
				sway_amp = 0.14
			elif nm == "Foliage_FlowersRed":
				tex_file = "flower_cluster_red.png"
				sway_amp = 0.038
			elif nm == "Foliage_LotusLeaves":
				tex_file = "lotus_leaf.png"
				sway_amp = 0.025
			elif nm == "Foliage_Ivy":
				tex_file = "ivy_vine.png"
				sway_amp = 0.0
				has_sway = 0.0
			var sm := ShaderMaterial.new()
			sm.shader = sway_sh
			sm.set_shader_parameter("albedo_tex", _load_tex(tex_file))
			sm.set_shader_parameter("sway_amp", sway_amp)
			sm.set_shader_parameter("has_sway", has_sway)
			sm.set_shader_parameter("sway_speed", 1.15 if nm == "Foliage_Willow" else 0.85)
			mi.material_override = sm
			sway_mats.append(sm)

		elif nm == "Foliage_LotusBlooms":
			var lbm := StandardMaterial3D.new()
			lbm.albedo_texture = _load_tex("lotus_bloom.png")
			lbm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			lbm.alpha_scissor_threshold = 0.42
			lbm.cull_mode = BaseMaterial3D.CULL_DISABLED
			lbm.roughness = 0.58
			lbm.vertex_color_use_as_albedo = false
			mi.material_override = lbm

		else:
			var mat := mi.get_active_material(0)
			if mat is BaseMaterial3D:
				var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				bm.vertex_color_use_as_albedo = false
				mi.material_override = bm
				if nm == "Town_Soil":
					mi.layers = 2  # keep sub-water bed out of refl_cam (cull_mask=1) so reflections are unoccluded!
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Env_DistantTown":
					mi.layers = 1
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Env_DistantHills":
					mi.layers = 1
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					bm.roughness = 1.0
				elif nm == "Town_Frieze":
					bm.albedo_texture = _load_tex("huizhou_frieze.png")
					bm.albedo_color = Color.WHITE
					bm.roughness = 0.88
				elif nm == "Town_Chalkboard":
					bm.albedo_texture = _load_tex("chalkboard_menu.png")
					bm.albedo_color = Color.WHITE
					bm.roughness = 0.85
				elif nm == "Town_BrickLattice":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.45
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				elif nm == "Town_PoemPendant":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.45
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.emission_enabled = true
					emissive_mats.append({"mat": bm, "base": 0.65, "name": nm})
				elif nm == "Town_Umbrella" or nm == "Banner_RuYi":
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				elif nm == "Town_Ceramic":
					bm.roughness = 0.12
					bm.metallic = 0.12
				elif nm == "Town_LED_Amber" or nm == "Town_LED_White" or nm == "Town_WindowGlow" \
						or nm == "Town_LanternRed" or nm == "Town_LanternAmber" or nm == "Town_CarpLantern" \
						or nm == "Town_PondUplight" or nm.begins_with("Sign_") or nm == "Town_Persimmons" \
						or nm == "Boat_Lantern":
					bm.emission_enabled = true
					var base_e := 1.25
					if nm == "Town_LED_Amber":
						base_e = 1.45
					elif nm == "Town_LED_White":
						base_e = 1.45
					elif nm == "Town_WindowGlow":
						base_e = 1.20
					elif nm == "Town_PondUplight":
						base_e = 2.0
					elif nm == "Town_Persimmons":
						base_e = 0.16
					elif nm == "Town_CarpLantern":
						base_e = 1.35
					elif nm.begins_with("Sign_"):
						base_e = 1.30
					emissive_mats.append({"mat": bm, "base": base_e, "name": nm})

	for child in node.get_children():
		_traverse_patch(child, water_sh, wall_sh, pbr_ao_sh, sway_sh, spots_vec2)


func _build_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "WorldColliders"
	add_child(body)
	_add_box_col(body, Vector3(-2.0, -0.5, -10.0), Vector3(110.0, 1.0, 110.0))
	for c in meta.get("colliders", []):
		var cv: Array = c.get("c", [0, 0, 0])
		var sv: Array = c.get("s", [1, 1, 1])
		_add_box_col(body, Vector3(cv[0], cv[1], cv[2]), Vector3(sv[0], sv[1], sv[2]))
	_add_box_col(body, Vector3(0.0, 3.0, 26.0), Vector3(52.0, 6.0, 1.0))
	_add_box_col(body, Vector3(0.0, 3.0, -45.5), Vector3(52.0, 6.0, 1.0))
	_add_box_col(body, Vector3(-25.0, 3.0, -10.0), Vector3(1.0, 6.0, 74.0))
	_add_box_col(body, Vector3(18.0, 3.0, -10.0), Vector3(1.0, 6.0, 74.0))


func _add_box_col(parent: StaticBody3D, pos: Vector3, sz: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	cs.position = pos
	parent.add_child(cs)


func _build_warm_lights() -> void:
	var list: Array = meta.get("lights_warm", [])
	var count := mini(list.size(), 7)
	for i in range(count):
		var d: Dictionary = list[i]
		var p: Array = d.get("p", [0, 2, 0])
		var c: Array = d.get("c", [1.0, 0.7, 0.3])
		var l := OmniLight3D.new()
		l.position = Vector3(p[0], p[1], p[2])
		l.light_color = Color(c[0], c[1], c[2])
		l.light_energy = float(d.get("e", 1.5))
		l.omni_range = float(d.get("r", 7.0))
		l.omni_attenuation = 1.35
		l.shadow_enabled = false
		add_child(l)
		warm_lights.append({
			"node": l,
			"base": float(d.get("e", 1.5)),
			"boost": float(d.get("night_boost", 1.5)),
		})


func _build_ambient_particles() -> void:
	# 1) Golden drifting fireflies / dusk motes
	fireflies = GPUParticles3D.new()
	fireflies.name = "FireflyMotes"
	fireflies.amount = 54
	fireflies.lifetime = 5.0
	fireflies.preprocess = 2.0
	fireflies.position = Vector3(-2.0, 2.2, -4.0)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(14.0, 3.0, 22.0)
	pmat.spread = 180.0
	pmat.initial_velocity_min = 0.08
	pmat.initial_velocity_max = 0.24
	pmat.gravity = Vector3(0.0, 0.025, 0.0)
	pmat.scale_min = 0.03
	pmat.scale_max = 0.075
	fireflies.process_material = pmat
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 0.84, 0.42)
	dm.emission_enabled = true
	dm.emission = Color(1.0, 0.72, 0.22)
	dm.emission_energy_multiplier = 2.0
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.065, 0.065)
	q.material = dm
	fireflies.draw_pass_1 = q
	add_child(fireflies)

	# 2) Subtle drifting red/rose flower petals localized cleanly in the persimmon courtyard
	petals = GPUParticles3D.new()
	petals.name = "FallingPetals"
	petals.amount = 28
	petals.lifetime = 7.5
	petals.preprocess = 3.0
	petals.position = Vector3(-10.5, 5.8, 9.6)
	var pm2 := ParticleProcessMaterial.new()
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm2.emission_box_extents = Vector3(3.8, 0.8, 4.2)
	pm2.direction = Vector3(0.35, -0.8, 0.15)
	pm2.spread = 45.0
	pm2.initial_velocity_min = 0.22
	pm2.initial_velocity_max = 0.48
	pm2.gravity = Vector3(0.04, -0.07, 0.02)
	pm2.angular_velocity_min = -1.2
	pm2.angular_velocity_max = 1.2
	petals.process_material = pm2
	var dm2 := StandardMaterial3D.new()
	dm2.albedo_color = Color(0.95, 0.34, 0.40)
	dm2.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm2.roughness = 0.7
	var pq := QuadMesh.new()
	pq.size = Vector2(0.048, 0.030)
	pq.material = dm2
	petals.draw_pass_1 = pq
	add_child(petals)


func _build_player_and_camera() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	var sp: Array = meta.get("spawn_1p", [4.4, 0.1, 18.0])
	player.position = Vector3(sp[0], 0.05, sp[2])
	cam_yaw = deg_to_rad(float(meta.get("spawn_yaw_deg", 22.0)))

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.65
	col.shape = cap
	col.position = Vector3(0, 0.85, 0)
	player.add_child(col)

	player_visual = Node3D.new()
	player_visual.name = "TravelerAvatar"
	var robe_mat := StandardMaterial3D.new()
	robe_mat.albedo_color = Color(0.16, 0.22, 0.34)
	robe_mat.roughness = 0.88
	var sash_mat := StandardMaterial3D.new()
	sash_mat.albedo_color = Color(0.84, 0.28, 0.22)
	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.76, 0.62, 0.36)
	hat_mat.roughness = 0.85
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.86, 0.72, 0.60)
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(1.0, 0.74, 0.30)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.56, 0.14)
	lantern_mat.emission_energy_multiplier = 2.4

	var body_m := MeshInstance3D.new()
	var body_c := CylinderMesh.new()
	body_c.top_radius = 0.19
	body_c.bottom_radius = 0.30
	body_c.height = 1.15
	body_c.radial_segments = 14
	body_c.material = robe_mat
	body_m.mesh = body_c
	body_m.position = Vector3(0, 0.62, 0)
	player_visual.add_child(body_m)

	var sash_m := MeshInstance3D.new()
	var sash_c := CylinderMesh.new()
	sash_c.top_radius = 0.23
	sash_c.bottom_radius = 0.24
	sash_c.height = 0.14
	sash_c.material = sash_mat
	sash_m.mesh = sash_c
	sash_m.position = Vector3(0, 0.82, 0)
	player_visual.add_child(sash_m)

	var head_m := MeshInstance3D.new()
	var head_s := SphereMesh.new()
	head_s.radius = 0.15
	head_s.height = 0.30
	head_s.material = skin_mat
	head_m.mesh = head_s
	head_m.position = Vector3(0, 1.36, 0)
	player_visual.add_child(head_m)

	var hat_m := MeshInstance3D.new()
	var hat_c := CylinderMesh.new()
	hat_c.top_radius = 0.03
	hat_c.bottom_radius = 0.42
	hat_c.height = 0.18
	hat_c.radial_segments = 18
	hat_c.material = hat_mat
	hat_m.mesh = hat_c
	hat_m.position = Vector3(0, 1.54, 0)
	player_visual.add_child(hat_m)

	var lamp_m := MeshInstance3D.new()
	var lamp_s := SphereMesh.new()
	lamp_s.radius = 0.10
	lamp_s.height = 0.22
	lamp_s.material = lantern_mat
	lamp_m.mesh = lamp_s
	lamp_m.position = Vector3(0.42, 0.96, -0.34)
	player_visual.add_child(lamp_m)

	player_lantern_light = OmniLight3D.new()
	player_lantern_light.position = Vector3(0.42, 1.0, -0.34)
	player_lantern_light.light_color = Color(1.0, 0.66, 0.26)
	player_lantern_light.light_energy = 1.0
	player_lantern_light.omni_range = 5.5
	player_lantern_light.shadow_enabled = false
	player_visual.add_child(player_lantern_light)

	player.add_child(player_visual)
	add_child(player)

	camera = Camera3D.new()
	camera.fov = 56.0
	camera.near = 0.12
	camera.far = 180.0
	add_child(camera)


func _setup_audio() -> void:
	if not ResourceLoader.exists(AUDIO_PATH):
		return
	var stream := load(AUDIO_PATH) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	audio_player = AudioStreamPlayer.new()
	audio_player.stream = stream
	audio_player.volume_db = -10.0
	audio_player.autoplay = verify_dir.is_empty()
	add_child(audio_player)


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)

	var glass := StyleBoxFlat.new()
	hud_glass = glass
	glass.set_border_width_all(1)
	glass.set_corner_radius_all(12)
	glass.content_margin_left = 10
	glass.content_margin_right = 10
	glass.content_margin_top = 6
	glass.content_margin_bottom = 6

	top_panel = PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", glass)
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 12
	top_panel.offset_right = -12
	top_panel.offset_top = 12
	top_panel.offset_bottom = 58
	hud_root.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 6)
	top_panel.add_child(top_hbox)

	var title := Label.new()
	title.text = "Cổ trấn Huy Châu v2.0"
	title.add_theme_font_size_override("font_size", 14)
	hud_title = title
	top_hbox.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer)

	for pair in [["1P", ViewMode.FIRST_PERSON], ["3P", ViewMode.THIRD_PERSON], ["Tour", ViewMode.TOUR]]:
		var b := _make_pill_btn(pair[0], 12)
		var m_val: int = pair[1]
		b.pressed.connect(func(): _set_view_mode(m_val))
		top_hbox.add_child(b)
		mode_buttons[m_val] = b

	var fsize_bar := 12 if is_mobile_os else 11
	gfx_btn = _make_pill_btn("Đồ họa: Cao", fsize_bar)
	gfx_btn.pressed.connect(_toggle_quality)
	top_hbox.add_child(gfx_btn)

	audio_btn = _make_pill_btn("Âm: Bật", fsize_bar)
	audio_btn.pressed.connect(_toggle_audio)
	top_hbox.add_child(audio_btn)

	if not is_mobile_os:
		touch_toggle_btn = _make_pill_btn("Cảm ứng", fsize_bar)
		touch_toggle_btn.pressed.connect(func():
			show_touch_controls = not show_touch_controls
			_update_mode_ui()
		)
		top_hbox.add_child(touch_toggle_btn)

		fullscreen_btn = _make_pill_btn("F11", fsize_bar)
		fullscreen_btn.pressed.connect(_toggle_fullscreen)
		top_hbox.add_child(fullscreen_btn)

	theme_btn = _make_pill_btn("UI: Sakura", fsize_bar)
	theme_btn.pressed.connect(_toggle_hud_theme)
	top_hbox.add_child(theme_btn)

	var stat_btn := _make_pill_btn("FPS", fsize_bar)
	stat_btn.pressed.connect(func():
		stats_visible = not stats_visible
		stats_label.visible = stats_visible
	)
	top_hbox.add_child(stat_btn)

	collapse_btn = _make_pill_btn("Thu gọn", fsize_bar)
	collapse_btn.pressed.connect(_toggle_collapse)
	top_hbox.add_child(collapse_btn)

	stats_label = Label.new()
	stats_label.visible = false
	stats_label.position = Vector2(18, 66)
	stats_label.add_theme_font_size_override("font_size", 12)
	stats_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.74))
	stats_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	stats_label.add_theme_constant_override("outline_size", 3)
	stats_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hud_root.add_child(stats_label)

	caption_label = Label.new()
	caption_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	caption_label.offset_left = 20
	caption_label.offset_right = -20
	caption_label.offset_top = -126
	caption_label.offset_bottom = -102
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.add_theme_font_size_override("font_size", 12)
	caption_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82, 0.98))
	caption_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	caption_label.add_theme_constant_override("outline_size", 3)
	caption_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hud_root.add_child(caption_label)

	bottom_panel = PanelContainer.new()
	bottom_panel.add_theme_stylebox_override("panel", glass)
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.offset_left = 12
	bottom_panel.offset_right = -12
	bottom_panel.offset_top = -98
	bottom_panel.offset_bottom = -12
	hud_root.add_child(bottom_panel)

	var bot_vbox := VBoxContainer.new()
	bot_vbox.add_theme_constant_override("separation", 6)
	bottom_panel.add_child(bot_vbox)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 34)
	bot_vbox.add_child(scroll)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	scroll.add_child(preset_row)

	for i in range(presets.size()):
		var p: Dictionary = presets[i]
		var pb := _make_pill_btn(str(p.get("name", "Preset " + str(i + 1))), 12)
		var idx := i
		pb.pressed.connect(func():
			auto_tour = false
			_update_auto_btn()
			_set_view_mode(ViewMode.TOUR)
			apply_preset(idx, false)
		)
		preset_row.add_child(pb)
		preset_buttons.append(pb)

	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 10)
	bot_vbox.add_child(time_row)

	var sun_lbl := Label.new()
	sun_lbl.text = "Hoàng hôn"
	sun_lbl.add_theme_font_size_override("font_size", 12)
	hud_sun_lbl = sun_lbl
	time_row.add_child(sun_lbl)

	time_slider = HSlider.new()
	time_slider.focus_mode = Control.FOCUS_NONE
	time_slider.min_value = 0.0
	time_slider.max_value = 1.0
	time_slider.step = 0.01
	time_slider.value = night_factor
	time_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_slider.value_changed.connect(func(v: float):
		target_night = v
		night_factor = v
		_apply_lighting_state()
	)
	time_row.add_child(time_slider)

	var night_lbl := Label.new()
	night_lbl.text = "Đêm"
	night_lbl.add_theme_font_size_override("font_size", 12)
	hud_night_lbl = night_lbl
	time_row.add_child(night_lbl)

	time_label = Label.new()
	time_label.text = "8%"
	time_label.custom_minimum_size = Vector2(36, 0)
	time_label.add_theme_font_size_override("font_size", 12)
	time_row.add_child(time_label)

	var day_night_btn := _make_pill_btn("Đổi sáng/đêm", 11)
	day_night_btn.pressed.connect(func(): target_night = 0.96 if target_night < 0.5 else 0.08)
	time_row.add_child(day_night_btn)

	auto_btn = _make_pill_btn("Auto Tour", 11)
	auto_btn.pressed.connect(func():
		auto_tour = not auto_tour
		auto_tour_timer = 0.0
		if auto_tour:
			_set_view_mode(ViewMode.TOUR)
		_update_auto_btn()
	)
	time_row.add_child(auto_btn)

	# Subtle centered crosshair dot shown only during desktop FPS pointer-lock
	crosshair_dot = ColorRect.new()
	crosshair_dot.color = Color(1.0, 0.90, 0.65, 0.80)
	crosshair_dot.size = Vector2(4, 4)
	crosshair_dot.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_dot.offset_left = -2
	crosshair_dot.offset_top = -2
	crosshair_dot.offset_right = 2
	crosshair_dot.offset_bottom = 2
	crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_dot.visible = false
	hud_root.add_child(crosshair_dot)

	# Desktop hotkey hint strip (hidden on mobile OS)
	desktop_hint_label = Label.new()
	desktop_hint_label.visible = not is_mobile_os
	desktop_hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	desktop_hint_label.offset_left = 20
	desktop_hint_label.offset_right = -20
	desktop_hint_label.offset_top = -144
	desktop_hint_label.offset_bottom = -124
	desktop_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desktop_hint_label.add_theme_font_size_override("font_size", 11)
	desktop_hint_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84, 0.92))
	desktop_hint_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	desktop_hint_label.add_theme_constant_override("outline_size", 3)
	desktop_hint_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	desktop_hint_label.text = "%s · Click khóa / Esc·Tab thả · WASD đi · Shift chạy · Space nhảy · 1-6 · N · G · M · T giao diện · F11 · H" % platform_label
	hud_root.add_child(desktop_hint_label)

	var joy_sz := 156 if is_mobile_os else 140
	joystick = TouchJoystick.new()
	joystick.custom_minimum_size = Vector2(joy_sz, joy_sz)
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.offset_left = 24
	joystick.offset_right = 24 + joy_sz
	joystick.offset_top = -(116 + joy_sz)
	joystick.offset_bottom = -116
	joystick.value_changed.connect(func(v: Vector2): joy_vec = v)
	hud_root.add_child(joystick)

	var btn_h := 56 if is_mobile_os else 48
	jump_btn = _make_pill_btn("Nhảy", 14 if is_mobile_os else 13)
	jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.offset_left = -108
	jump_btn.offset_right = -24
	jump_btn.offset_top = -(124 + btn_h)
	jump_btn.offset_bottom = -124
	jump_btn.pressed.connect(func():
		if player.is_on_floor() and view_mode != ViewMode.TOUR:
			player.velocity.y = 4.8
	)
	hud_root.add_child(jump_btn)

	sprint_btn = _make_pill_btn("Chạy", 14 if is_mobile_os else 12)
	sprint_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sprint_btn.offset_left = -108
	sprint_btn.offset_right = -24
	sprint_btn.offset_top = -(134 + btn_h * 2)
	sprint_btn.offset_bottom = -(134 + btn_h)
	sprint_btn.pressed.connect(func():
		touch_sprint_active = not touch_sprint_active
		_update_sprint_btn()
	)
	hud_root.add_child(sprint_btn)

	_apply_hud_theme()


func _make_pill_btn(label_txt: String, fsize: int) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	var st := StyleBoxFlat.new()
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	var pad_x := 12 if is_mobile_os else 8
	var pad_y := 7 if is_mobile_os else 4
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	b.add_theme_stylebox_override("normal", st)
	var st_h := st.duplicate() as StyleBoxFlat
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)
	hud_btns.append({"btn": b, "n": st, "h": st_h})
	return b


func _pal() -> Dictionary:
	if hud_theme == 0:
		return {
			"panel_bg": Color(1.0, 0.965, 0.965, 0.86), "panel_border": Color(0.94, 0.56, 0.69, 0.60), "shadow": Color(0.45, 0.12, 0.25, 0.18),
			"btn_bg": Color(1.0, 1.0, 1.0, 0.78), "btn_hover": Color(1.0, 0.86, 0.91, 0.98), "btn_border": Color(0.86, 0.38, 0.55, 0.50),
			"btn_text": Color(0.30, 0.13, 0.20), "title": Color(0.58, 0.14, 0.32), "sun": Color(0.56, 0.24, 0.02), "night": Color(0.33, 0.31, 0.66),
			"label": Color(0.30, 0.13, 0.20), "on": Color(1.0, 0.68, 0.80), "off": Color(1, 1, 1, 1),
			"track": Color(0.86, 0.38, 0.55, 0.24), "fill": Color(0.92, 0.46, 0.64, 0.95), "knob": Color(1, 1, 1, 1), "knob_edge": Color(0.86, 0.38, 0.55, 1),
			"joy_fill": Color(1, 1, 1, 0.30), "joy_line": Color(0.92, 0.46, 0.64, 0.85), "joy_inner": Color(0.92, 0.46, 0.64, 0.35),
			"joy_knob": Color(1.0, 0.70, 0.82, 0.92), "joy_edge": Color(1, 1, 1, 0.95),
		}
	return {
		"panel_bg": Color(0.06, 0.07, 0.11, 0.84), "panel_border": Color(0.95, 0.72, 0.34, 0.48), "shadow": Color(0, 0, 0, 0.0),
		"btn_bg": Color(0.14, 0.14, 0.19, 0.84), "btn_hover": Color(0.32, 0.24, 0.16, 0.92), "btn_border": Color(0.95, 0.72, 0.34, 0.50),
		"btn_text": Color(0.98, 0.93, 0.84), "title": Color(1.0, 0.86, 0.56), "sun": Color(1.0, 0.72, 0.34), "night": Color(0.68, 0.78, 1.0),
		"label": Color(0.98, 0.93, 0.84), "on": Color(1.0, 0.84, 0.42), "off": Color(1, 1, 1, 0.80),
		"track": Color(1, 1, 1, 0.16), "fill": Color(0.95, 0.72, 0.34, 0.85), "knob": Color(1.0, 0.86, 0.56, 1), "knob_edge": Color(0.55, 0.34, 0.12, 1),
		"joy_fill": Color(0.08, 0.08, 0.11, 0.36), "joy_line": Color(0.95, 0.72, 0.34, 0.45), "joy_inner": Color(1.0, 0.85, 0.58, 0.18),
		"joy_knob": Color(0.98, 0.74, 0.34, 0.78), "joy_edge": Color(1.0, 0.94, 0.82, 0.85),
	}


func _on_col() -> Color:
	return _pal()["on"]


func _off_col() -> Color:
	return _pal()["off"]


func _dot_tex(fill: Color, edge: Color, r: int) -> ImageTexture:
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


func _apply_hud_theme() -> void:
	var p := _pal()
	if hud_glass:
		hud_glass.bg_color = p["panel_bg"]
		hud_glass.border_color = p["panel_border"]
		hud_glass.shadow_color = p["shadow"]
		hud_glass.shadow_size = 8
		hud_glass.shadow_offset = Vector2(0, 2)
	for d in hud_btns:
		var b: Button = d["btn"]
		var sn: StyleBoxFlat = d["n"]
		var sh: StyleBoxFlat = d["h"]
		sn.bg_color = p["btn_bg"]
		sn.border_color = p["btn_border"]
		sh.bg_color = p["btn_hover"]
		sh.border_color = p["btn_border"]
		for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(cname, p["btn_text"])
	if hud_title:
		hud_title.add_theme_color_override("font_color", p["title"])
	if hud_sun_lbl:
		hud_sun_lbl.add_theme_color_override("font_color", p["sun"])
	if hud_night_lbl:
		hud_night_lbl.add_theme_color_override("font_color", p["night"])
	if time_label:
		time_label.add_theme_color_override("font_color", p["label"])
	if time_slider:
		var track := StyleBoxFlat.new()
		track.bg_color = p["track"]
		track.set_corner_radius_all(4)
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		var fill := StyleBoxFlat.new()
		fill.bg_color = p["fill"]
		fill.set_corner_radius_all(4)
		fill.content_margin_top = 4
		fill.content_margin_bottom = 4
		time_slider.add_theme_stylebox_override("slider", track)
		time_slider.add_theme_stylebox_override("grabber_area", fill)
		time_slider.add_theme_stylebox_override("grabber_area_highlight", fill)
		var dot := _dot_tex(p["knob"], p["knob_edge"], 9)
		time_slider.add_theme_icon_override("grabber", dot)
		time_slider.add_theme_icon_override("grabber_highlight", dot)
	if joystick:
		joystick.apply_colors(p["joy_fill"], p["joy_line"], p["joy_inner"], p["joy_knob"], p["joy_edge"])
	if theme_btn:
		theme_btn.text = "UI: Sakura" if hud_theme == 0 else "UI: Tối"
	_update_mode_ui()
	_update_sprint_btn()
	_update_auto_btn()
	_refresh_preset_buttons()


func _refresh_preset_buttons() -> void:
	for i in range(preset_buttons.size()):
		preset_buttons[i].modulate = _on_col() if i == active_preset_idx else _off_col()


func _toggle_hud_theme() -> void:
	hud_theme = 1 - hud_theme
	_apply_hud_theme()
	_save_settings()


func _load_settings() -> void:
	if hud_theme_forced or not verify_dir.is_empty() or not shot_hud_path.is_empty():
		return
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		var raw: Variant = cf.get_value("ui", "theme", 0)
		if typeof(raw) == TYPE_INT:
			hud_theme = clampi(int(raw), 0, 1)


func _save_settings() -> void:
	if hud_theme_forced or not verify_dir.is_empty() or not shot_hud_path.is_empty():
		return
	var cf := ConfigFile.new()
	cf.set_value("ui", "theme", hud_theme)
	var err := cf.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Could not save HUD settings to %s (err=%d)" % [SETTINGS_PATH, err])


func _toggle_quality() -> void:
	high_quality = not high_quality
	_apply_quality_tier()


func _apply_quality_tier() -> void:
	if gfx_btn:
		gfx_btn.text = "Đồ họa: Cao" if high_quality else "Đồ họa: Nhẹ"
	if refl_vp:
		if high_quality:
			_sync_reflection_camera(true)
		else:
			refl_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for wm in water_mats:
		wm.set_shader_parameter("use_planar", 1.0 if high_quality else 0.0)
	if sun_light:
		sun_light.shadow_enabled = high_quality
	for w in warm_lights:
		var l: OmniLight3D = w["node"]
		l.visible = high_quality
	if player_lantern_light:
		player_lantern_light.visible = (view_mode == ViewMode.THIRD_PERSON)
	if world_env and world_env.environment:
		world_env.environment.glow_enabled = high_quality
	if fireflies:
		fireflies.visible = high_quality
	if petals:
		petals.visible = high_quality
	if is_inside_tree() and get_viewport():
		get_viewport().msaa_3d = Viewport.MSAA_2X if high_quality else Viewport.MSAA_DISABLED


func _set_view_mode(m: int) -> void:
	var prev_mode := view_mode
	view_mode = m
	if view_mode == ViewMode.TOUR:
		_release_mouse_capture()
		touch_sprint_active = false
	if view_mode != ViewMode.TOUR:
		auto_tour = false
		_update_auto_btn()
		if prev_mode == ViewMode.TOUR:
			var cur := camera.global_position
			var sp: Array = meta.get("spawn_1p", [4.4, 0.1, 18.0])
			var safe_x := clampf(cur.x, -15.5, 7.2)
			var safe_z := clampf(cur.z, -23.5, 20.5)
			if absf(safe_x) < 2.25 or safe_z < -23.5 or cur.z < -23.5 or cur.y >= 3.0:
				safe_x = float(sp[0])
				safe_z = float(sp[2])
			else:
				# Capsule physics overlap check matching Player's CapsuleShape3D (radius=0.35, height=1.65)
				var candidate := Vector3(safe_x, 0.95, safe_z)
				var cap := CapsuleShape3D.new()
				cap.radius = 0.35
				cap.height = 1.65
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = cap
				sq.transform = Transform3D(Basis.IDENTITY, candidate)
				sq.exclude = [player.get_rid()]
				if not get_world_3d().direct_space_state.intersect_shape(sq, 1).is_empty():
					safe_x = float(sp[0])
					safe_z = float(sp[2])
			player.position = Vector3(safe_x, float(sp[1]), safe_z)
			player.velocity = Vector3.ZERO
	_update_mode_ui()


func _update_mode_ui() -> void:
	if player_visual:
		player_visual.visible = (view_mode == ViewMode.THIRD_PERSON)
	if player_lantern_light:
		player_lantern_light.visible = (view_mode == ViewMode.THIRD_PERSON)
	var touch_vis := show_touch_controls and (view_mode != ViewMode.TOUR) and not hud_collapsed
	if joystick:
		joystick.visible = touch_vis
	if jump_btn:
		jump_btn.visible = touch_vis
	if sprint_btn:
		sprint_btn.visible = touch_vis
		_update_sprint_btn()
	if touch_toggle_btn:
		touch_toggle_btn.modulate = _on_col() if show_touch_controls else _off_col()
	if crosshair_dot:
		crosshair_dot.visible = mouse_captured and (view_mode == ViewMode.FIRST_PERSON)
	if desktop_hint_label:
		desktop_hint_label.visible = (not is_mobile_os) and (not hud_collapsed)
	for m in mode_buttons:
		var b: Button = mode_buttons[m]
		b.modulate = _on_col() if int(m) == view_mode else _off_col()


func _update_sprint_btn() -> void:
	if sprint_btn:
		sprint_btn.text = "Chạy: Bật" if touch_sprint_active else "Chạy"
		sprint_btn.modulate = _on_col() if touch_sprint_active else _off_col()


func _apply_safe_area() -> void:
	if not hud_root or not is_inside_tree():
		return
	var left_in := 12.0
	var right_in := 12.0
	var top_in := 12.0
	var bot_in := 12.0
	if is_mobile_os:
		var sa := DisplayServer.get_display_safe_area()
		var wp := DisplayServer.window_get_position()
		var ws := DisplayServer.window_get_size()
		var vs := get_viewport().get_visible_rect().size
		if sa.size.x > 0 and sa.size.y > 0 and ws.x > 0 and ws.y > 0 and vs.x > 0.0 and vs.y > 0.0:
			var sx := vs.x / float(ws.x)
			var sy := vs.y / float(ws.y)
			var rel_x := sa.position.x - wp.x
			var rel_y := sa.position.y - wp.y
			left_in = maxf(12.0, float(maxf(0, rel_x)) * sx + 8.0)
			top_in = maxf(12.0, float(maxf(0, rel_y)) * sy + 6.0)
			right_in = maxf(12.0, float(maxf(0, ws.x - (rel_x + sa.size.x))) * sx + 8.0)
			bot_in = maxf(12.0, float(maxf(0, ws.y - (rel_y + sa.size.y))) * sy + 6.0)
	if top_panel:
		top_panel.offset_left = left_in
		top_panel.offset_right = -right_in
		top_panel.offset_top = top_in
		top_panel.offset_bottom = top_in + (50.0 if is_mobile_os else 46.0)
	if bottom_panel:
		var bh := 96.0 if is_mobile_os else 86.0
		bottom_panel.offset_left = left_in
		bottom_panel.offset_right = -right_in
		bottom_panel.offset_bottom = -bot_in
		bottom_panel.offset_top = -(bot_in + bh)
	if caption_label:
		var base_b := bot_in + (96.0 if is_mobile_os else 86.0) + 6.0
		caption_label.offset_left = left_in + 8.0
		caption_label.offset_right = -(right_in + 8.0)
		caption_label.offset_bottom = -base_b
		caption_label.offset_top = -(base_b + 22.0)
	if desktop_hint_label:
		var hb := bot_in + 118.0
		desktop_hint_label.offset_bottom = -hb
		desktop_hint_label.offset_top = -(hb + 20.0)
	if stats_label:
		stats_label.position = Vector2(left_in + 6.0, top_in + (56.0 if is_mobile_os else 52.0))
	if joystick:
		var joy_sz := 156.0 if is_mobile_os else 140.0
		var jbot := bot_in + (108.0 if is_mobile_os else 102.0)
		joystick.offset_left = left_in + 10.0
		joystick.offset_right = left_in + 10.0 + joy_sz
		joystick.offset_bottom = -jbot
		joystick.offset_top = -(jbot + joy_sz)
	var btn_h := 56.0 if is_mobile_os else 48.0
	var bbot := bot_in + (112.0 if is_mobile_os else 106.0)
	if jump_btn:
		jump_btn.offset_right = -(right_in + 10.0)
		jump_btn.offset_left = -(right_in + 98.0)
		jump_btn.offset_bottom = -bbot
		jump_btn.offset_top = -(bbot + btn_h)
	if sprint_btn:
		sprint_btn.offset_right = -(right_in + 10.0)
		sprint_btn.offset_left = -(right_in + 98.0)
		sprint_btn.offset_bottom = -(bbot + btn_h + 10.0)
		sprint_btn.offset_top = -(bbot + btn_h * 2.0 + 10.0)


func _toggle_fullscreen() -> void:
	if is_mobile_os:
		return
	var cur := DisplayServer.window_get_mode()
	if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _set_mouse_capture(active: bool) -> void:
	if is_mobile_os:
		return
	mouse_captured = active
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if active else Input.MOUSE_MODE_VISIBLE
	if crosshair_dot:
		crosshair_dot.visible = mouse_captured and (view_mode == ViewMode.FIRST_PERSON)


func _release_mouse_capture() -> void:
	if mouse_captured:
		_set_mouse_capture(false)


func _update_auto_btn() -> void:
	if auto_btn:
		auto_btn.text = "Dừng Tour" if auto_tour else "Auto Tour"
		auto_btn.modulate = _on_col() if auto_tour else _off_col()


func _toggle_audio() -> void:
	audio_muted = not audio_muted
	if audio_player:
		audio_player.stream_paused = audio_muted
	if audio_btn:
		audio_btn.text = "Âm: Tắt" if audio_muted else "Âm: Bật"


func _toggle_collapse() -> void:
	hud_collapsed = not hud_collapsed
	bottom_panel.visible = not hud_collapsed
	caption_label.visible = not hud_collapsed
	collapse_btn.text = "Mở HUD" if hud_collapsed else "Thu gọn"
	_update_mode_ui()


func apply_preset(idx: int, instant: bool = false) -> void:
	if presets.is_empty():
		return
	active_preset_idx = posmod(idx, presets.size())
	var p: Dictionary = presets[active_preset_idx]
	var pa: Array = p.get("pos", [0, 2, 10])
	var ta: Array = p.get("target", [0, 2, 0])
	tour_to_pos = Vector3(pa[0], pa[1], pa[2])
	tour_to_target = Vector3(ta[0], ta[1], ta[2])
	tour_to_fov = float(p.get("fov", 56.0))
	target_night = float(p.get("night", 0.1))
	is_orbit_custom = false

	var off := tour_to_pos - tour_to_target
	orbit_pivot = tour_to_target
	orbit_dist = maxf(2.0, off.length())
	orbit_yaw = atan2(off.x, off.z)
	orbit_pitch = clampf(asin(clampf(off.y / orbit_dist, -0.95, 0.95)), -0.35, 1.15)

	if instant:
		tour_pos = tour_to_pos
		tour_target = tour_to_target
		tour_fov = tour_to_fov
		tour_transition_t = 1.0
		night_factor = target_night
		camera.global_position = tour_pos
		camera.fov = tour_fov
		camera.look_at(tour_target, Vector3.UP)
		_sync_reflection_camera(true)
		_apply_lighting_state()
		if time_slider:
			time_slider.set_value_no_signal(night_factor)
	else:
		tour_from_pos = camera.global_position
		tour_from_target = tour_target
		tour_from_fov = camera.fov
		tour_transition_t = 0.0

	if caption_label:
		caption_label.text = str(p.get("desc", ""))
	_refresh_preset_buttons()


func _sync_reflection_camera(force_update: bool = false) -> void:
	if not high_quality or not refl_cam or not camera or not refl_vp:
		return
	_update_reflection_vp_size()
	refl_frame_counter += 1
	var cp := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var r_pos := Vector3(cp.x, 2.0 * water_y - cp.y, cp.z)
	var r_fwd := Vector3(fwd.x, -fwd.y, fwd.z).normalized()
	refl_cam.fov = camera.fov
	refl_cam.global_position = r_pos
	refl_cam.look_at(r_pos + r_fwd * 10.0, Vector3.UP)
	# Only re-render planar mirror when camera moves or every 4th frame (huge mobile speedup!)
	var moved := refl_cam.global_transform.origin.distance_squared_to(last_refl_xf.origin) > 0.002 \
		or refl_cam.global_transform.basis.z.dot(last_refl_xf.basis.z) < 0.9995
	if force_update or moved or (refl_frame_counter % 4 == 0):
		last_refl_xf = refl_cam.global_transform
		refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _apply_lighting_state() -> void:
	var n := clampf(night_factor, 0.0, 1.0)
	var sun_dir := Vector3(-0.22, lerpf(0.16, -0.18, n), -0.96).normalized()
	if sky_mat:
		sky_mat.set_shader_parameter("night_factor", n)
		sky_mat.set_shader_parameter("sun_dir", sun_dir)

	if sun_light:
		var elev_deg := lerpf(18.0, 42.0, n)
		var yaw_deg := lerpf(166.0, 212.0, smoothstep(0.35, 0.85, n))
		sun_light.rotation_degrees = Vector3(-elev_deg, yaw_deg, 0.0)
		sun_light.light_color = Color(1.0, 0.66, 0.30).lerp(Color(0.54, 0.66, 0.94), n)
		sun_light.light_energy = lerpf(1.28, 0.56, n)

	if world_env and world_env.environment:
		var env := world_env.environment
		env.ambient_light_energy = lerpf(0.58, 0.48, n)
		env.fog_light_color = Color(0.92, 0.56, 0.24).lerp(Color(0.12, 0.17, 0.28), n)
		env.fog_density = lerpf(0.0062, 0.0080, n)
		env.tonemap_exposure = lerpf(0.96, 1.14, n)
		env.glow_intensity = lerpf(0.24, 0.42, n)
		env.glow_hdr_threshold = 1.28

	for wm in water_mats:
		wm.set_shader_parameter("night_factor", n)
	for wlm in wall_mats:
		wlm.set_shader_parameter("night_factor", n)
	for sm in sway_mats:
		sm.set_shader_parameter("night_factor", n)

	var em_scale := lerpf(0.65, 1.26, smoothstep(0.05, 0.9, n))
	for item in emissive_mats:
		var bm: BaseMaterial3D = item["mat"]
		var base_e: float = item["base"]
		var nm: String = item["name"]
		if nm == "Town_Persimmons":
			bm.emission_energy_multiplier = lerpf(0.24, 0.06, n)
		elif nm == "Town_PoemPendant":
			bm.emission_energy_multiplier = lerpf(0.48, 0.82, smoothstep(0.05, 0.9, n))
		elif nm == "Town_PondUplight":
			bm.emission_energy_multiplier = base_e * lerpf(0.8, 1.35, n)
		else:
			bm.emission_energy_multiplier = base_e * em_scale

	for w in warm_lights:
		var l: OmniLight3D = w["node"]
		l.light_energy = float(w["base"]) * lerpf(0.45, float(w["boost"]), smoothstep(0.05, 0.9, n))

	if player_lantern_light:
		player_lantern_light.light_energy = lerpf(0.4, 1.4, n)
	if high_quality and refl_vp:
		refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if time_label:
		time_label.text = "%d%%" % int(round(n * 100.0))


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT) and not mb.pressed:
			mouse_dragging = false
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed:
			active_touches.erase(st.index)
			if active_touches.size() < 2:
				last_pinch_dist = 0.0
			if st.index == drag_touch_idx:
				if active_touches.size() == 1:
					drag_touch_idx = int(active_touches.keys()[0])
				else:
					drag_touch_idx = -1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and (not is_mobile_os) and view_mode != ViewMode.TOUR and not show_touch_controls:
			_set_mouse_capture(true)
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			mouse_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if view_mode == ViewMode.TOUR:
				orbit_dist = clampf(orbit_dist - 1.2, 2.5, 38.0)
				is_orbit_custom = true
				auto_tour = false
				_update_auto_btn()
			elif view_mode == ViewMode.THIRD_PERSON:
				third_person_dist = clampf(third_person_dist - 0.5, 2.2, 9.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if view_mode == ViewMode.TOUR:
				orbit_dist = clampf(orbit_dist + 1.2, 2.5, 38.0)
				is_orbit_custom = true
				auto_tour = false
				_update_auto_btn()
			elif view_mode == ViewMode.THIRD_PERSON:
				third_person_dist = clampf(third_person_dist + 0.5, 2.2, 9.0)
	elif event is InputEventMouseMotion and (mouse_dragging or mouse_captured):
		_apply_look_delta((event as InputEventMouseMotion).relative)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			active_touches[st.index] = st.position
			if active_touches.size() == 2:
				var pts := active_touches.values()
				last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			elif drag_touch_idx == -1:
				drag_touch_idx = st.index
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not active_touches.has(sd.index):
			return
		active_touches[sd.index] = sd.position
		if active_touches.size() >= 2:
			var pts := active_touches.values()
			var d := (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if last_pinch_dist > 10.0:
				var diff := d - last_pinch_dist
				if view_mode == ViewMode.TOUR:
					orbit_dist = clampf(orbit_dist - diff * 0.04, 2.5, 38.0)
					is_orbit_custom = true
					auto_tour = false
					_update_auto_btn()
				elif view_mode == ViewMode.THIRD_PERSON:
					third_person_dist = clampf(third_person_dist - diff * 0.015, 2.2, 9.0)
			last_pinch_dist = d
		elif sd.index == drag_touch_idx:
			_apply_look_delta(sd.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var k := ke.keycode
		if k == KEY_ESCAPE:
			if mouse_captured:
				_release_mouse_capture()
			elif hud_collapsed:
				_toggle_collapse()
		elif k == KEY_F11 or (k == KEY_ENTER and ke.alt_pressed):
			_toggle_fullscreen()
		elif k == KEY_H:
			_toggle_collapse()
		elif k == KEY_M:
			_toggle_audio()
		elif k == KEY_G:
			_toggle_quality()
		elif k >= KEY_1 and k <= KEY_6:
			auto_tour = false
			_update_auto_btn()
			_set_view_mode(ViewMode.TOUR)
			apply_preset(k - KEY_1, false)
		elif k == KEY_N:
			target_night = 0.96 if target_night < 0.5 else 0.08
		elif k == KEY_T:
			_toggle_hud_theme()
		elif k == KEY_TAB:
			_release_mouse_capture()
			_set_view_mode((view_mode + 1) % 3)


func _apply_look_delta(rel: Vector2) -> void:
	var sens := 0.0055
	if view_mode == ViewMode.TOUR:
		orbit_yaw -= rel.x * sens
		orbit_pitch = clampf(orbit_pitch + rel.y * sens, -0.35, 1.15)
		is_orbit_custom = true
		auto_tour = false
		_update_auto_btn()
	else:
		cam_yaw -= rel.x * sens
		cam_pitch = clampf(cam_pitch - rel.y * sens, -1.1, 1.1)


func _physics_process(delta: float) -> void:
	elapsed_time += delta
	if absf(night_factor - target_night) > 0.002:
		night_factor = move_toward(night_factor, target_night, delta * 0.55)
		if time_slider:
			time_slider.set_value_no_signal(night_factor)
		_apply_lighting_state()

	if boat_root:
		boat_root.position.y = boat_base_y + sin(elapsed_time * 1.1) * 0.045
		boat_root.rotation.z = sin(elapsed_time * 0.85 + 0.6) * 0.030
		boat_root.rotation.x = cos(elapsed_time * 0.65) * 0.016

	if not verify_dir.is_empty():
		_step_verify_shots(delta)
		_sync_reflection_camera()
		return

	if not shot_hud_path.is_empty():
		shot_hud_wait += 1
		_sync_reflection_camera()
		if shot_hud_wait >= 24:
			var img := get_viewport().get_texture().get_image()
			if img:
				img.save_png(shot_hud_path)
				print("SAVED_HUD_SHOT ", shot_hud_path)
			get_tree().quit(0)
		return

	if view_mode == ViewMode.TOUR:
		_update_tour_camera(delta)
	else:
		_update_player_movement(delta)

	_sync_reflection_camera()

	if stats_visible and stats_label:
		var fps := Engine.get_frames_per_second()
		var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
		stats_label.text = "FPS: %d | Tris: %d | Draws: %d | VRAM: %.1f MB | %s" % [fps, tris, draws, vram, "Cao" if high_quality else "Nhẹ"]


func _update_tour_camera(delta: float) -> void:
	if auto_tour:
		auto_tour_timer += delta
		if auto_tour_timer >= auto_tour_interval:
			auto_tour_timer = 0.0
			apply_preset(active_preset_idx + 1, false)
	if tour_transition_t < 1.0:
		tour_transition_t = minf(1.0, tour_transition_t + delta * 0.85)
		var e := tour_transition_t * tour_transition_t * (3.0 - 2.0 * tour_transition_t)
		tour_pos = tour_from_pos.lerp(tour_to_pos, e)
		tour_target = tour_from_target.lerp(tour_to_target, e)
		tour_fov = lerpf(tour_from_fov, tour_to_fov, e)
		camera.global_position = tour_pos
		camera.fov = tour_fov
		camera.look_at(tour_target, Vector3.UP)
	elif is_orbit_custom:
		var cp := cos(orbit_pitch)
		var offset := Vector3(sin(orbit_yaw) * cp, sin(orbit_pitch), cos(orbit_yaw) * cp) * orbit_dist
		camera.global_position = orbit_pivot + offset
		camera.look_at(orbit_pivot, Vector3.UP)
	else:
		var drift := Vector3(sin(elapsed_time * 0.42) * 0.14, cos(elapsed_time * 0.31) * 0.06, 0.0)
		camera.global_position = tour_to_pos + drift
		camera.fov = tour_to_fov
		camera.look_at(tour_to_target, Vector3.UP)


func _update_player_movement(delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right") + joy_vec.x
	input_dir.y = Input.get_axis("move_forward", "move_back") + joy_vec.y
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var spd := 6.8 if (Input.is_action_pressed("sprint") or touch_sprint_active) else 4.2
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var wish := (right * input_dir.x - fwd * input_dir.y) * spd
	player.velocity.x = lerpf(player.velocity.x, wish.x, minf(1.0, delta * 12.0))
	player.velocity.z = lerpf(player.velocity.z, wish.z, minf(1.0, delta * 12.0))
	if not player.is_on_floor():
		player.velocity.y -= 12.5 * delta
	elif Input.is_action_just_pressed("jump"):
		player.velocity.y = 4.8
	player.move_and_slide()

	var h_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if h_speed > 0.2:
		bob_time += delta * (7.5 if spd > 5.0 else 5.2)

	if view_mode == ViewMode.FIRST_PERSON:
		var bob_y := sin(bob_time) * 0.038 if h_speed > 0.2 and player.is_on_floor() else 0.0
		camera.global_position = player.global_position + Vector3(0.0, 1.62 + bob_y, 0.0)
		camera.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
		camera.fov = 62.0
	else:
		player_visual.rotation.y = cam_yaw
		player_visual.position.y = absf(sin(bob_time)) * 0.045 if h_speed > 0.2 else 0.0
		var pivot := player.global_position + Vector3(0.0, 1.45, 0.0)
		var cp := cos(clampf(cam_pitch, -0.85, 0.35))
		var back := Vector3(sin(cam_yaw) * cp, -sin(clampf(cam_pitch, -0.85, 0.35)), cos(cam_yaw) * cp)
		var desired := pivot + back * third_person_dist
		var q := PhysicsRayQueryParameters3D.create(pivot, desired)
		q.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		camera.global_position = desired if hit.is_empty() else (hit["position"] as Vector3) - back * 0.28
		camera.look_at(pivot, Vector3.UP)
		camera.fov = 58.0


func _init_verify_shots() -> void:
	var err := DirAccess.make_dir_recursive_absolute(verify_dir)
	if err != OK:
		push_error("Cannot create verify_dir (%s): error %d" % [verify_dir, err])
		verify_dir = ""
		return
	verify_shots = []
	for i in range(presets.size()):
		var p: Dictionary = presets[i]
		var pid := str(p.get("id", "preset_" + str(i + 1)))
		var cal_night := float(p.get("night", 0.1))
		var sunset_n := 0.14 if cal_night > 0.6 else cal_night
		verify_shots.append({
			"file": "%02d_%s_sunset.png" % [i + 1, pid],
			"mode": "preset_night",
			"idx": i,
			"night": sunset_n,
		})
	for i in range(presets.size()):
		var p: Dictionary = presets[i]
		var pid := str(p.get("id", "preset_" + str(i + 1)))
		var cal_night := float(p.get("night", 0.1))
		var night_n := maxf(0.94, cal_night)
		verify_shots.append({
			"file": "%02d_%s_night.png" % [i + 1, pid],
			"mode": "preset_night",
			"idx": i,
			"night": night_n,
		})
	verify_shots.append({
		"file": "08_overview_night.png",
		"mode": "custom",
		"pos": [22.0, 22.0, 24.0],
		"target": [-3.0, 2.0, -14.0],
		"fov": 54.0,
		"night": 0.90,
	})
	verify_shots.append({"file": "09_hud_preview.png", "mode": "hud", "idx": 3})
	verify_shots.append({"file": "", "mode": "perf", "idx": 3})
	verify_stage = 0
	verify_wait = 0
	verify_elapsed = 0.0


func _step_verify_shots(delta: float) -> void:
	if verify_stage >= verify_shots.size():
		return

	var shot: Dictionary = verify_shots[verify_stage]
	var mode := str(shot["mode"])
	if verify_wait == 0:
		if hud_root:
			hud_root.visible = (mode == "hud" or mode == "perf")
		if player_visual:
			player_visual.visible = false
		if player_lantern_light:
			player_lantern_light.visible = false
		if mode == "preset" or mode == "hud" or mode == "perf":
			apply_preset(int(shot["idx"]), true)
		elif mode == "preset_night":
			apply_preset(int(shot["idx"]), true)
			night_factor = float(shot["night"])
			target_night = night_factor
			_apply_lighting_state()
			if time_slider:
				time_slider.set_value_no_signal(night_factor)
			_sync_reflection_camera(true)
		else:
			var pa: Array = shot["pos"]
			var ta: Array = shot["target"]
			camera.global_position = Vector3(pa[0], pa[1], pa[2])
			camera.fov = float(shot["fov"])
			camera.look_at(Vector3(ta[0], ta[1], ta[2]), Vector3.UP)
			night_factor = float(shot["night"])
			target_night = night_factor
			_apply_lighting_state()
			_sync_reflection_camera(true)
		verify_wait = 1
		verify_elapsed = 0.0
		return

	verify_wait += 1
	verify_elapsed += delta

	if mode == "perf":
		if verify_wait >= 36 and verify_elapsed >= 1.1:
			var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			var perf := {
				"fps": Engine.get_frames_per_second(),
				"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"primitives": prims,
				"triangles": prims,
				"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0), 0.01),
				"quality_tier": "high" if high_quality else "low",
				"quality_label": "Đồ họa: Cao" if high_quality else "Đồ họa: Nhẹ",
				"refl_vp_size": [refl_vp.size.x, refl_vp.size.y] if refl_vp else [0, 0],
			}
			var f := FileAccess.open(verify_dir.path_join("perf_stats.json"), FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(perf, "  "))
				f.close()
			print("VERIFY_COMPLETE ", JSON.stringify(perf))
			verify_stage += 1
			get_tree().quit(0)
		return

	var needed := 24 if verify_stage == 0 else 12
	if verify_wait >= needed:
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png(verify_dir.path_join(str(shot["file"])))
			print("SAVED_SHOT ", shot["file"])
		verify_stage += 1
		verify_wait = 0
