extends Node3D

## Huizhou Ancient Water Town (Wunvzhou-inspired) Multi-Platform 3D Map — v2.2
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

# Platform profile & OS-native HUD state (Windows Fluent / Linux Adwaita / Android Material You)
var profile: OsProfile
var active_hud: RefCounted
var is_mobile_os: bool = false
var is_landscape_pref: bool = true
var force_mobile_ui: bool = false
var ui_profile_override: String = ""
var show_touch_controls: bool = false
var platform_label: String = "Desktop"
var render_scale: float = 1.0
var fps_cap: int = 60
var vsync_enabled: bool = true
var audio_volume: float = 0.75
var mouse_sens: float = 0.0046
var haptics_enabled: bool = true
var current_caption: String = ""
var current_preset_name: String = ""

# HUD refs (hud_root & joystick kept public for verification/tests)
var hud_layer: CanvasLayer
var hud_root: Control
var joystick: TouchJoystick
var stats_visible: bool = false
var hud_collapsed: bool = false

# HUD theme: 0 = Sakura sáng nhẹ (mặc định), 1 = Đêm tối (cổ điển)
const SETTINGS_PATH := "user://pctg_settings.cfg"
var hud_theme: int = 0
var hud_theme_forced: bool = false

# CLI Verification mode (debug builds only)
var verify_dir: String = ""
var shot_hud_path: String = ""
var shot_open_panel: bool = false
var shot_mode_arg: String = ""
var shot_hud_wait: int = 0
var verify_stage: int = 0
var verify_wait: int = 0
var verify_elapsed: float = 0.0
var verify_shots: Array = []


func _ready() -> void:
	_parse_user_args()
	_detect_platform()
	_apply_mobile_dp_scale()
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
	_apply_os_perf_settings()
	_build_hud()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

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
		if shot_mode_arg == "tour":
			_set_view_mode(ViewMode.TOUR)
		elif shot_mode_arg == "3p":
			_set_view_mode(ViewMode.THIRD_PERSON)
		else:
			_set_view_mode(ViewMode.FIRST_PERSON)
		apply_preset(3, true)
		if shot_open_panel and active_hud:
			active_hud.set_panel_open(true)
		_update_mode_ui()
		_apply_safe_area()


func _detect_platform() -> void:
	profile = OsProfile.detect(ui_profile_override, force_mobile_ui)
	is_mobile_os = profile.is_mobile_ui
	platform_label = profile.os_name
	show_touch_controls = is_mobile_os
	render_scale = profile.render_scale
	fps_cap = profile.max_fps_default
	vsync_enabled = profile.vsync_default
	mouse_sens = profile.mouse_sens_default
	haptics_enabled = profile.haptics_supported
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_keep_on(true)
	if OS.has_feature("android"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	if not is_mobile_os:
		DisplayServer.window_set_title("Cổ trấn Huy Châu v2.2 — %s" % platform_label)
		DisplayServer.window_set_min_size(Vector2i(640, 360))


func _apply_os_perf_settings() -> void:
	RenderingServer.directional_shadow_atlas_set_size(profile.shadow_size, true)
	Engine.max_fps = fps_cap
	if not is_mobile_os and not DisplayServer.get_name().to_lower().contains("headless"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	if is_inside_tree() and get_viewport():
		get_viewport().scaling_3d_scale = render_scale
	if audio_player:
		audio_player.volume_db = linear_to_db(maxf(0.001, audio_volume))
		audio_player.stream_paused = audio_muted


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android Back button: close sheet -> expand HUD -> exit 1P/3P to Tour -> quit cleanly
		if active_hud and bool(active_hud.panel_open) and not hud_collapsed:
			active_hud.set_panel_open(false)
		elif hud_collapsed:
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
		joy_vec = Vector2.ZERO
		if joystick:
			joystick._reset()
		_sync_hud()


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
		elif arg.begins_with("--ui-profile="):
			var ov := arg.trim_prefix("--ui-profile=").to_lower()
			if ov in ["windows", "win", "linux", "android", "mobile"]:
				ui_profile_override = ov
		elif arg == "--open-panel":
			shot_open_panel = true
		elif arg.begins_with("--shot-mode="):
			var sm := arg.trim_prefix("--shot-mode=").to_lower()
			if sm in ["tour", "1p", "3p"]:
				shot_mode_arg = sm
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
	var phys_sz := vs
	if OS.has_feature("android") or OS.has_feature("ios"):
		var ws := DisplayServer.window_get_size()
		if ws.x >= 16 and ws.y >= 16:
			phys_sz = Vector2(ws.x, ws.y)
		else:
			var win := get_window()
			if win and win.content_scale_factor > 1.0:
				phys_sz = vs * win.content_scale_factor
	var rw: int
	var rh: int
	var rs := profile.refl_scale if profile else 0.38
	var rc := profile.refl_cap if profile else 448
	if phys_sz.x >= phys_sz.y:
		rw = clampi(int(round(phys_sz.x * rs)), 180, rc)
		rh = clampi(int(round(float(rw) * (phys_sz.y / phys_sz.x))), 180, rc)
	else:
		rh = clampi(int(round(phys_sz.y * rs)), 180, rc)
		rw = clampi(int(round(float(rh) * (phys_sz.x / phys_sz.y))), 180, rc)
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
	fireflies.amount = profile.firefly_count if profile else 54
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
	petals.amount = profile.petal_count if profile else 28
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

	match profile.kind:
		OsProfile.Kind.WINDOWS:
			active_hud = HudWindows.new()
		OsProfile.Kind.ANDROID:
			active_hud = HudAndroid.new()
		_:
			active_hud = HudLinux.new()

	active_hud.build(self, hud_root, profile, presets)
	joystick = active_hud.joystick
	active_hud.apply_theme(hud_theme)
	_sync_hud()


func _sync_hud() -> void:
	if active_hud == null:
		return
	active_hud.sync_state({
		"view_mode": view_mode,
		"collapsed": hud_collapsed,
		"show_touch": show_touch_controls,
		"touch_sprint": touch_sprint_active,
		"preset_idx": active_preset_idx,
		"preset_name": current_preset_name,
		"caption": current_caption,
		"night": night_factor,
		"auto_tour": auto_tour,
		"high_quality": high_quality,
		"vsync": vsync_enabled,
		"audio_muted": audio_muted,
		"volume": audio_volume,
		"mouse_sens": mouse_sens,
		"render_scale": render_scale,
		"fps_cap": fps_cap,
		"haptics": haptics_enabled,
		"stats_visible": stats_visible,
		"mouse_captured": mouse_captured,
		"is_landscape": is_landscape_pref,
	})
	_apply_safe_area()


# Public HUD callbacks (called by HudWindows / HudLinux / HudAndroid)
func hud_set_mode(m: int) -> void:
	_set_view_mode(m)


func hud_cycle_mode() -> void:
	_set_view_mode((view_mode + 1) % 3)


func hud_select_preset(idx: int) -> void:
	auto_tour = false
	_set_view_mode(ViewMode.TOUR)
	apply_preset(idx, false)
	_sync_hud()


func hud_set_night(v: float) -> void:
	if not is_finite(v):
		return
	target_night = clampf(v, 0.0, 1.0)
	night_factor = target_night
	_apply_lighting_state()
	_sync_hud()


func hud_set_night_smooth(v: float) -> void:
	if not is_finite(v):
		return
	target_night = clampf(v, 0.0, 1.0)


func hud_toggle_day_night() -> void:
	target_night = 0.96 if target_night < 0.5 else 0.08


func hud_toggle_auto_tour() -> void:
	auto_tour = not auto_tour
	auto_tour_timer = 0.0
	if auto_tour:
		_set_view_mode(ViewMode.TOUR)
	_sync_hud()


func hud_toggle_quality() -> void:
	_toggle_quality()
	_save_settings()


func hud_toggle_audio() -> void:
	_toggle_audio()


func hud_set_volume(v: float) -> void:
	if not is_finite(v):
		return
	audio_volume = clampf(v, 0.0, 1.0)
	if audio_player:
		audio_player.volume_db = linear_to_db(maxf(0.001, audio_volume))
	if audio_volume <= 0.01 and not audio_muted:
		audio_muted = true
		if audio_player:
			audio_player.stream_paused = true
	elif audio_volume > 0.01 and audio_muted:
		audio_muted = false
		if audio_player:
			audio_player.stream_paused = false
	_save_settings()
	_sync_hud()


func hud_set_mouse_sens(v: float) -> void:
	if not is_finite(v):
		return
	mouse_sens = clampf(v, 0.002, 0.010)
	_save_settings()
	_sync_hud()


func hud_set_render_scale(v: float) -> void:
	if not is_finite(v):
		return
	render_scale = clampf(v, 0.65, 1.25)
	if is_inside_tree() and get_viewport():
		get_viewport().scaling_3d_scale = render_scale
	_save_settings()
	_sync_hud()


func hud_set_fps_cap(cap: int) -> void:
	if cap not in [0, 30, 60]:
		return
	fps_cap = cap
	Engine.max_fps = fps_cap
	_save_settings()
	_sync_hud()


func hud_toggle_vsync() -> void:
	vsync_enabled = not vsync_enabled
	if not is_mobile_os and not DisplayServer.get_name().to_lower().contains("headless"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	_save_settings()
	_sync_hud()


func hud_toggle_theme() -> void:
	_toggle_hud_theme()


func hud_toggle_touch() -> void:
	show_touch_controls = not show_touch_controls
	_sync_hud()


func hud_toggle_fullscreen() -> void:
	_toggle_fullscreen()


func hud_toggle_stats() -> void:
	stats_visible = not stats_visible
	_sync_hud()


func hud_toggle_collapse() -> void:
	_toggle_collapse()


func hud_toggle_haptics() -> void:
	haptics_enabled = not haptics_enabled
	_save_settings()
	_sync_hud()


func hud_toggle_orientation() -> void:
	is_landscape_pref = not is_landscape_pref
	if OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_orientation(
			DisplayServer.SCREEN_SENSOR_LANDSCAPE if is_landscape_pref else DisplayServer.SCREEN_SENSOR_PORTRAIT
		)
	_apply_mobile_dp_scale()
	_sync_hud()


func hud_haptic() -> void:
	if haptics_enabled and profile and profile.haptics_supported:
		Input.vibrate_handheld(16)


func hud_set_joy(v: Vector2) -> void:
	joy_vec = v


func hud_jump() -> void:
	if player and player.is_on_floor() and view_mode != ViewMode.TOUR:
		player.velocity.y = 4.8


func hud_toggle_sprint() -> void:
	touch_sprint_active = not touch_sprint_active
	_sync_hud()


func hud_request_sync() -> void:
	_sync_hud()


func _toggle_hud_theme() -> void:
	hud_theme = 1 - hud_theme
	if active_hud:
		active_hud.apply_theme(hud_theme)
	_sync_hud()
	_save_settings()


func _load_settings() -> void:
	if hud_theme_forced or force_mobile_ui or not ui_profile_override.is_empty() or not verify_dir.is_empty() or not shot_hud_path.is_empty():
		return
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	var raw_t: Variant = cf.get_value("ui", "theme", hud_theme)
	if typeof(raw_t) == TYPE_INT:
		hud_theme = clampi(int(raw_t), 0, 1)
	var raw_rs: Variant = cf.get_value("perf", "render_scale", render_scale)
	if typeof(raw_rs) == TYPE_FLOAT or typeof(raw_rs) == TYPE_INT:
		var rs := float(raw_rs)
		if is_finite(rs):
			render_scale = clampf(rs, 0.65, 1.25)
	var raw_fps: Variant = cf.get_value("perf", "fps_cap", fps_cap)
	if typeof(raw_fps) == TYPE_INT and int(raw_fps) in [0, 30, 60]:
		fps_cap = int(raw_fps)
	var raw_vs: Variant = cf.get_value("perf", "vsync", vsync_enabled)
	if typeof(raw_vs) == TYPE_BOOL:
		vsync_enabled = bool(raw_vs)
	var raw_vol: Variant = cf.get_value("audio", "volume", audio_volume)
	if typeof(raw_vol) == TYPE_FLOAT or typeof(raw_vol) == TYPE_INT:
		var vol := float(raw_vol)
		if is_finite(vol):
			audio_volume = clampf(vol, 0.0, 1.0)
	var raw_muted: Variant = cf.get_value("audio", "muted", audio_volume <= 0.01)
	if typeof(raw_muted) == TYPE_BOOL:
		audio_muted = bool(raw_muted) or (audio_volume <= 0.01)
	else:
		audio_muted = (audio_volume <= 0.01)
	var raw_ms: Variant = cf.get_value("input", "mouse_sens", mouse_sens)
	if typeof(raw_ms) == TYPE_FLOAT or typeof(raw_ms) == TYPE_INT:
		var ms := float(raw_ms)
		if is_finite(ms):
			mouse_sens = clampf(ms, 0.002, 0.010)
	var raw_hp: Variant = cf.get_value("input", "haptics", haptics_enabled)
	if typeof(raw_hp) == TYPE_BOOL:
		haptics_enabled = bool(raw_hp)


func _save_settings() -> void:
	if hud_theme_forced or force_mobile_ui or not ui_profile_override.is_empty() or not verify_dir.is_empty() or not shot_hud_path.is_empty():
		return
	var cf := ConfigFile.new()
	cf.set_value("ui", "theme", hud_theme)
	cf.set_value("perf", "render_scale", render_scale)
	cf.set_value("perf", "fps_cap", fps_cap)
	cf.set_value("perf", "vsync", vsync_enabled)
	cf.set_value("audio", "volume", audio_volume)
	cf.set_value("audio", "muted", audio_muted)
	cf.set_value("input", "mouse_sens", mouse_sens)
	cf.set_value("input", "haptics", haptics_enabled)
	var err := cf.save(SETTINGS_PATH)
	if err != OK:
		push_warning("Could not save HUD settings to %s (err=%d)" % [SETTINGS_PATH, err])


func _toggle_quality() -> void:
	high_quality = not high_quality
	_apply_quality_tier()


func _apply_quality_tier() -> void:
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
		var target_msaa := profile.msaa_default if profile else Viewport.MSAA_2X
		get_viewport().msaa_3d = target_msaa if high_quality else Viewport.MSAA_DISABLED
	_sync_hud()


func _set_view_mode(m: int) -> void:
	var prev_mode := view_mode
	view_mode = m
	if view_mode == ViewMode.TOUR:
		_release_mouse_capture()
		touch_sprint_active = false
	if view_mode != ViewMode.TOUR:
		auto_tour = false
		if prev_mode == ViewMode.TOUR:
			var cur := camera.global_position
			var sp: Array = meta.get("spawn_1p", [4.4, 0.1, 18.0])
			var safe_x := clampf(cur.x, -15.5, 7.2)
			var safe_z := clampf(cur.z, -23.5, 20.5)
			if absf(safe_x) < 2.25 or safe_z < -23.5 or cur.z < -23.5 or cur.y >= 3.0:
				safe_x = float(sp[0])
				safe_z = float(sp[2])
			else:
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
	_sync_hud()


func _update_sprint_btn() -> void:
	_sync_hud()


func _on_viewport_size_changed() -> void:
	_apply_mobile_dp_scale()
	_update_reflection_vp_size()
	_apply_safe_area()


func _apply_mobile_dp_scale() -> void:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return
	var ws := DisplayServer.window_get_size()
	if ws.x <= 0 or ws.y <= 0:
		return
	var win := get_window()
	if win == null:
		return
	var dp_factor := clampf(float(mini(ws.x, ws.y)) / 412.0, 1.0, 3.5)
	if win.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if win.content_scale_size != Vector2i(0, 0):
		win.content_scale_size = Vector2i(0, 0)
	if absf(win.content_scale_factor - dp_factor) > 0.001:
		win.content_scale_factor = dp_factor


func _apply_safe_area() -> void:
	if not hud_root or not is_inside_tree() or active_hud == null:
		return
	var insets := Vector4(12.0, 12.0, 12.0, 12.0)
	var vs := get_viewport().get_visible_rect().size
	if is_mobile_os:
		var sa := DisplayServer.get_display_safe_area()
		var wp := DisplayServer.window_get_position()
		var ws := DisplayServer.window_get_size()
		if sa.size.x > 0 and sa.size.y > 0 and ws.x > 0 and ws.y > 0 and vs.x > 0.0 and vs.y > 0.0:
			var sx := vs.x / float(ws.x)
			var sy := vs.y / float(ws.y)
			var rel_x := sa.position.x - wp.x
			var rel_y := sa.position.y - wp.y
			insets.x = maxf(12.0, float(maxf(0, rel_x)) * sx + 8.0)
			insets.y = maxf(12.0, float(maxf(0, rel_y)) * sy + 6.0)
			insets.z = maxf(12.0, float(maxf(0, ws.x - (rel_x + sa.size.x))) * sx + 8.0)
			insets.w = maxf(12.0, float(maxf(0, ws.y - (rel_y + sa.size.y))) * sy + 6.0)
	active_hud.apply_safe_area(insets, vs)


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
	_sync_hud()


func _release_mouse_capture() -> void:
	if mouse_captured:
		_set_mouse_capture(false)


func _update_auto_btn() -> void:
	_sync_hud()


func _toggle_audio() -> void:
	audio_muted = not audio_muted
	if audio_player:
		audio_player.stream_paused = audio_muted
	_save_settings()
	_sync_hud()


func _toggle_collapse() -> void:
	hud_collapsed = not hud_collapsed
	_sync_hud()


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
	else:
		tour_from_pos = camera.global_position
		tour_from_target = tour_target
		tour_from_fov = camera.fov
		tour_transition_t = 0.0

	current_caption = str(p.get("desc", ""))
	current_preset_name = str(p.get("name", ""))
	_sync_hud()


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
	var ri := profile.refl_interval if profile else 4
	if force_update or moved or (refl_frame_counter % ri == 0):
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
				tour_transition_t = 1.0
				auto_tour = false
				_update_auto_btn()
			elif view_mode == ViewMode.THIRD_PERSON:
				third_person_dist = clampf(third_person_dist - 0.5, 2.2, 9.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if view_mode == ViewMode.TOUR:
				orbit_dist = clampf(orbit_dist + 1.2, 2.5, 38.0)
				is_orbit_custom = true
				tour_transition_t = 1.0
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
					tour_transition_t = 1.0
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
			elif active_hud and bool(active_hud.panel_open) and not hud_collapsed:
				active_hud.set_panel_open(false)
			elif hud_collapsed:
				_toggle_collapse()
		elif k == KEY_F2:
			if active_hud:
				active_hud.toggle_panel()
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
	var sens := mouse_sens
	if view_mode == ViewMode.TOUR:
		orbit_yaw -= rel.x * sens
		orbit_pitch = clampf(orbit_pitch + rel.y * sens, -0.35, 1.15)
		is_orbit_custom = true
		tour_transition_t = 1.0
		auto_tour = false
		_update_auto_btn()
	else:
		cam_yaw -= rel.x * sens
		cam_pitch = clampf(cam_pitch - rel.y * sens, -1.1, 1.1)


func _physics_process(delta: float) -> void:
	elapsed_time += delta
	if absf(night_factor - target_night) > 0.002:
		night_factor = move_toward(night_factor, target_night, delta * 0.55)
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

	if stats_visible and active_hud:
		var fps := Engine.get_frames_per_second()
		var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
		active_hud.set_stats_text("FPS: %d | Tris: %d | Draws: %d | VRAM: %.1f MB | %s | %.0f%%" % [fps, tris, draws, vram, "Cao" if high_quality else "Nhẹ", render_scale * 100.0])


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
