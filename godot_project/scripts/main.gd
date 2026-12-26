extends Node3D

## Huizhou Ancient Water Town (Wunvzhou-inspired) Multi-Platform 3D Map — v4.1
## Godot 4.8 GL Compatibility (GLES3)
## Features: Baked Vertex AO + Eave Glow Wall-Wash, Layer-Culled Planar Water Reflection
##           (water tiers 0/1/2 + live boat wake), True Sloped Walk Decks, Bridges & 2F Balcony,
##           6 AnimatableBody3D Hinged Doors, Hollow Teahouse/Courtyard/SweetShop Interiors,
##           Interactables (Seat/Lantern/Board/Wind Chime/Rideable Boat), Crouch & Dynamic FOV,
##           Anti-Tunneling Sub-Stepped Movement, Procedural Surface SFX, Vector Minimap &
##           Fast Travel, 1P + 3P (Swept Sphere SpringArm3D) + Tour/Orbit.

enum ViewMode { FIRST_PERSON, THIRD_PERSON, TOUR }

const META_PATH := "res://assets/models/town_meta.json"
const GLB_PATH := "res://assets/models/huizhou_town.glb"
const AUDIO_PATH := "res://assets/audio/ambient_huizhou.ogg"

const STAND_HEIGHT := 1.68
const CROUCH_HEIGHT := 1.06
const PLAYER_RADIUS := 0.42
const STAND_COL_Y := 0.86
const CROUCH_COL_Y := 0.55
const STAND_EYE_Y := 1.62
const CROUCH_EYE_Y := 1.02
const WALK_SPEED := 4.2
const SPRINT_SPEED := 6.8
const CROUCH_SPEED := 2.4
const MAX_STEP_DISP := 0.12
const DOOR_COL_MIN_THICK := 0.22
const CAM_SPHERE_RADIUS := 0.24
const CAM_SPHERE_MARGIN := 0.06
const BOAT_MIN_X := -22.0
const BOAT_MAX_X := 9.0
const BOAT_MIN_Z := -39.8
const BOAT_MAX_Z := -26.5

var meta: Dictionary = {}
var presets: Array = []
var zones: Array = []
var view_mode: int = ViewMode.TOUR
var active_preset_idx: int = 3
var night_factor: float = 0.08
var target_night: float = 0.08
var auto_tour: bool = false
var auto_tour_timer: float = 0.0
var auto_tour_interval: float = 6.0
var high_quality: bool = true  # true = Planar mirror reflection; false = ultra-light analytic water

# Scene refs (kept public for verification/regression tests)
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
var sfx_bank: SfxBank
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_cursor: int = 0

# Planar Mirror Reflection SubViewport
var refl_vp: SubViewport
var refl_cam: Camera3D
var refl_frame_counter: int = 0
var _refl_skip_counter: int = 0
var last_refl_xf: Transform3D = Transform3D.IDENTITY
var _refl_dirty: bool = false
var _last_night_drag_refl_ms: int = 0
var _tex_cache: Dictionary = {}
var _last_boat_xz: Vector2 = Vector2(9999.0, 9999.0)
var _doors_state_cache: Array = []
var _ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _shape_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _wall_normals_buf: Array[Vector3] = []
var _stats_accum: float = 0.0
var _sig_prompt: String = ""
var _sig_kind: String = ""
var _sig_preset: String = ""
var _sig_flags: int = -1
var _sig_zone: int = -99

# Player / Avatar / Camera
var player: CharacterBody3D
var player_col: CollisionShape3D
var player_cap: CapsuleShape3D
var player_visual: Node3D
var player_lantern_light: OmniLight3D
var avatar_arm_l: Node3D
var avatar_arm_r: Node3D
var avatar_leg_l: Node3D
var avatar_leg_r: Node3D
var avatar_lantern_pivot: Node3D
var avatar_tassel: Node3D
var camera: Camera3D
var spring_arm: SpringArm3D
var cam_sweep_sphere: SphereShape3D
var cam_yaw: float = 0.0
var cam_pitch: float = -0.08
var eye_y_cur: float = STAND_EYE_Y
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

# v3.0 Gameplay: Crouch, Footsteps, Doors, Interactables, Boat, Map, Reader, Fade
var is_crouching: bool = false
var is_seated: bool = false
var seat_pos_pre: Vector3 = Vector3.ZERO
var in_boat: bool = false
var boat_yaw: float = 0.0
var boat_speed: float = 0.0
var boat_vel: Vector3 = Vector3.ZERO
var boat_oar_timer: float = 0.0
var boat_interact_body: StaticBody3D
var boat_interact_idx: int = -1
var current_surface: String = "stone"
var last_step_phase: int = 0
var doors: Array[Dictionary] = []
var interactables: Array[Dictionary] = []
var focused_interact_idx: int = -1
var interact_prompt: String = ""
var interact_kind: String = ""
var chime_node: Node3D
var chime_angle: float = 0.0
var chime_vel: float = 0.0
var world_map_open: bool = false
var reader_open: bool = false
var active_zone_idx: int = -1
var fade_alpha: float = 0.0
var last_synced_state_sig: String = ""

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
	_setup_doors_and_interactables()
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
	_update_water_boat_pos()
	_update_active_zone()
	_update_minimap_ui()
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
			apply_preset(3, true)
		elif shot_mode_arg == "3p":
			_set_view_mode(ViewMode.THIRD_PERSON)
			_prepare_shot_player_pose()
		else:
			_set_view_mode(ViewMode.FIRST_PERSON)
			_prepare_shot_player_pose()
		if shot_open_panel and active_hud:
			active_hud.set_panel_open(true)
		_update_mode_ui()
		_update_interact_focus()
		_update_minimap_ui()
		_sync_hud()
		_apply_safe_area()


func _prepare_shot_player_pose() -> void:
	var sp: Array = meta.get("spawn_1p", [4.4, 0.05, 18.0])
	player.position = Vector3(float(sp[0]), maxf(float(sp[1]), 0.05), float(sp[2]))
	player.velocity = Vector3.ZERO
	if player_col and not in_boat and not is_seated:
		player_col.disabled = false
	cam_yaw = deg_to_rad(float(meta.get("spawn_yaw_deg", 22.0)))
	cam_pitch = -0.04
	night_factor = 0.16
	target_night = 0.16
	_apply_lighting_state(true)
	_update_active_zone()
	_sync_zone_caption()
	_update_player_camera(0.0, 0.0)
	_reset_actor_interpolation(false)
	_sync_reflection_camera(true)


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
		DisplayServer.window_set_title("Cổ trấn Huy Châu v4.1 — %s" % platform_label)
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
		if reader_open:
			hud_close_reader()
		elif world_map_open:
			hud_toggle_world_map()
		elif active_hud and bool(active_hud.panel_open) and not hud_collapsed:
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
	for sp in sfx_players:
		sp.stop()
		sp.stream = null


func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		push_error("Missing town_meta.json at " + META_PATH)
		return
	var txt := FileAccess.get_file_as_string(META_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		meta = parsed
		presets = meta.get("presets", [])
		zones = meta.get("zones", [])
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
	env.glow_hdr_threshold = 1.32
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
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
	sun_light.directional_shadow_max_distance = 40.0
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 2.0
	sun_light.shadow_blur = 1.4
	add_child(sun_light)


func _setup_reflection_viewport() -> void:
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
	refl_cam.cull_mask = 1  # excludes water/soil (layer 2) and small detail props (layer 4)
	refl_cam.near = 0.15
	refl_cam.far = 140.0
	refl_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	if _tex_cache.has(fname):
		return _tex_cache[fname] as Texture2D
	var tex := load("res://assets/textures/" + fname) as Texture2D
	_tex_cache[fname] = tex
	return tex


func _get_current_water_tier() -> float:
	if not high_quality:
		return 0.0
	return float(profile.water_tier) if profile else 2.0


func _get_initial_boat_pos() -> Vector3:
	if boat_root:
		return boat_root.global_position
	var bo: Array = meta.get("boat_origin", [-2.8, water_y, -31.2])
	return Vector3(float(bo[0]), float(bo[1]), float(bo[2]))


func _update_water_boat_pos(force: bool = false) -> void:
	if water_mats.is_empty():
		return
	var bp := _get_initial_boat_pos()
	var xz := Vector2(bp.x, bp.z)
	if not force and xz.distance_squared_to(_last_boat_xz) < 1e-6:
		return
	_last_boat_xz = xz
	for wm in water_mats:
		wm.set_shader_parameter("boat_pos", bp)


func _make_pbr_ao_mat(pbr_ao_sh: Shader, kind: String) -> ShaderMaterial:
	var pm := ShaderMaterial.new()
	pm.shader = pbr_ao_sh
	var is_roof := 0.0
	var is_paving := 0.0
	if kind == "roof":
		pm.set_shader_parameter("albedo_tex", _load_tex("roof_tile_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("roof_tile_nor.jpg"))
		pm.set_shader_parameter("arm_tex", _load_tex("roof_tile_arm.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 1.0)
		is_roof = 1.0
	elif kind == "paving":
		pm.set_shader_parameter("albedo_tex", _load_tex("paving_bluestone_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("paving_bluestone_nor.jpg"))
		pm.set_shader_parameter("arm_tex", _load_tex("paving_bluestone_arm.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 1.0)
		is_paving = 1.0
	elif kind == "stone":
		pm.set_shader_parameter("albedo_tex", _load_tex("stone_moss_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("stone_moss_nor.jpg"))
		pm.set_shader_parameter("arm_tex", _load_tex("stone_moss_arm.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 1.0)
	elif kind == "stone_carved":
		pm.set_shader_parameter("albedo_tex", _load_tex("stone_moss_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("stone_moss_nor.jpg"))
		pm.set_shader_parameter("arm_tex", _load_tex("stone_moss_arm.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 1.0)
		pm.set_shader_parameter("normal_scale", 0.68)
		pm.set_shader_parameter("albedo_tint", Color(1.42, 1.38, 1.32))
	elif kind == "wood_dark":
		pm.set_shader_parameter("albedo_tex", _load_tex("wood_dark_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("wood_dark_nor.jpg"))
		pm.set_shader_parameter("arm_tex", _load_tex("wood_dark_arm.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 1.0)
		pm.set_shader_parameter("normal_scale", 0.55)
	elif kind == "wood_warm":
		pm.set_shader_parameter("albedo_tex", _load_tex("wood_warm_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("wood_dark_nor.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 0.0)
		pm.set_shader_parameter("base_rough", 0.62)
		pm.set_shader_parameter("normal_scale", 0.50)
	elif kind == "bark":
		pm.set_shader_parameter("albedo_tex", _load_tex("wood_bark_albedo.jpg"))
		pm.set_shader_parameter("normal_tex", _load_tex("wood_bark_nor.jpg"))
		pm.set_shader_parameter("has_normal", 1.0)
		pm.set_shader_parameter("has_arm", 0.0)
		pm.set_shader_parameter("base_rough", 0.92)
	pm.set_shader_parameter("is_roof", is_roof)
	pm.set_shader_parameter("is_paving", is_paving)
	return pm


func _traverse_patch(node: Node, water_sh: Shader, wall_sh: Shader, pbr_ao_sh: Shader, sway_sh: Shader, spots_vec2: PackedVector2Array) -> void:
	if node.name == "Boat_Awning_Root":
		boat_root = node as Node3D
		boat_base_y = boat_root.position.y
		boat_yaw = boat_root.rotation.y
	elif node.name == "Prop_WindChime":
		chime_node = node as Node3D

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
			wm.set_shader_parameter("quality_tier", _get_current_water_tier())
			wm.set_shader_parameter("boat_pos", _get_initial_boat_pos())
			wm.set_shader_parameter("reflection_tex", refl_vp.get_texture())
			mi.material_override = wm
			mi.layers = 2
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water_mats.append(wm)

		elif nm == "Town_Plaster" or nm == "Town_PlasterAged" or nm == "Env_Sky_Plaster":
			var sm := ShaderMaterial.new()
			sm.shader = wall_sh
			var aged := (nm == "Town_PlasterAged")
			sm.set_shader_parameter("albedo_tex", _load_tex("plaster_aged_albedo.jpg" if aged else "plaster_huizhou_albedo.jpg"))
			sm.set_shader_parameter("normal_tex", _load_tex("plaster_huizhou_nor.jpg"))
			sm.set_shader_parameter("arm_tex", _load_tex("plaster_huizhou_arm.jpg"))
			sm.set_shader_parameter("is_aged", 1.0 if aged else 0.0)
			mi.material_override = sm
			if nm == "Env_Sky_Plaster":
				mi.layers = 1
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall_mats.append(sm)

		elif nm in ["Town_Roof", "Town_Paving", "Town_Stone", "Town_WoodDark", "Town_WoodWarm", "Town_Bark", "Boat_Hull", "Env_Sky_Roof", "Env_Sky_WoodDark"]:
			var kind := "wood_dark"
			if nm == "Town_Roof" or nm == "Env_Sky_Roof":
				kind = "roof"
			elif nm == "Town_Paving":
				kind = "paving"
			elif nm == "Town_Stone":
				kind = "stone"
			elif nm == "Town_WoodWarm":
				kind = "wood_warm"
			elif nm == "Town_Bark":
				kind = "bark"
			var pm := _make_pbr_ao_mat(pbr_ao_sh, kind)
			mi.material_override = pm
			if nm.begins_with("Env_Sky_"):
				mi.layers = 1
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall_mats.append(pm)

		elif nm == "Town_StoneCarved" or nm == "Props_DetailStone":
			var sc_mat := _make_pbr_ao_mat(pbr_ao_sh, "stone_carved")
			mi.material_override = sc_mat
			if nm == "Props_DetailStone":
				mi.layers = 4  # skipped by planar reflection pass
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.layers = 1
			wall_mats.append(sc_mat)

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
				mi.layers = 4  # skipped by planar reflection pass
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm == "Foliage_LotusLeaves":
				tex_file = "lotus_leaf.png"
				sway_amp = 0.025
				mi.layers = 4  # skipped by planar reflection pass
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm == "Foliage_Ivy":
				tex_file = "ivy_vine.png"
				sway_amp = 0.0
				has_sway = 0.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
			mi.layers = 4  # skipped by planar reflection pass
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		else:
			var mat := mi.get_active_material(0)
			if mat is BaseMaterial3D:
				var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				bm.vertex_color_use_as_albedo = false
				mi.material_override = bm
				if nm == "Town_Soil":
					mi.layers = 2
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Props_Interior":
					mi.layers = 4  # skipped by planar reflection pass
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Env_DistantTown" or nm.begins_with("Env_Sky_"):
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
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Town_Medallions":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Town_Chalkboard":
					bm.albedo_texture = _load_tex("chalkboard_menu.png")
					bm.albedo_color = Color.WHITE
					bm.roughness = 0.85
					mi.layers = 4  # skipped by planar reflection pass
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif nm == "Town_BrickLattice":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.45
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				elif nm == "Town_PoemPendant":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.45
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.emission_enabled = true
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					emissive_mats.append({"mat": bm, "base": 0.65, "name": nm})
				elif nm == "Town_Umbrella":
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.layers = 4  # skipped by planar reflection pass
				elif nm == "Banner_RuYi":
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				elif nm == "Town_Ceramic":
					bm.roughness = 0.12
					bm.metallic = 0.12
				elif nm == "Town_LED_Amber" or nm == "Town_LED_White" or nm == "Town_WindowGlow" or nm == "Env_Sky_WindowGlow" \
						or nm == "Town_LanternRed" or nm == "Town_LanternAmber" or nm == "Town_CarpLantern" \
						or nm == "Town_PondUplight" or nm.begins_with("Sign_") or nm == "Town_Persimmons" \
						or nm == "Boat_Lantern":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if nm == "Town_Persimmons":
						mi.layers = 4  # hidden from planar reflection pass
					bm.emission_enabled = true
					var base_e := 1.25
					if nm == "Town_LED_Amber" or nm == "Town_LED_White":
						base_e = 1.45
					elif nm == "Town_WindowGlow" or nm == "Env_Sky_WindowGlow":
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
	# Walkable decks grouped by surface metadata for surface-aware footsteps (no flat 110x110 slab!)
	var deck_bodies: Dictionary = {}
	var decks: Array = meta.get("walk_decks", [])
	for d in decks:
		var surf := str(d.get("surface", "stone"))
		if surf not in ["stone", "wood", "bridge"]:
			surf = "stone"
		var db: StaticBody3D
		if deck_bodies.has(surf):
			db = deck_bodies[surf] as StaticBody3D
		else:
			db = StaticBody3D.new()
			db.name = "WalkDeck_" + surf
			db.collision_layer = 1
			db.collision_mask = 0
			db.set_meta("surface", surf)
			add_child(db)
			deck_bodies[surf] = db
		var cv: Array = d.get("c", [0, 0, 0])
		var sv: Array = d.get("s", [1, 0.3, 1])
		var rz := float(d.get("rz", 0.0))
		var rx := float(d.get("rx", 0.0))
		_add_box_col(db, Vector3(float(cv[0]), float(cv[1]), float(cv[2])), Vector3(float(sv[0]), float(sv[1]), float(sv[2])), rz, rx)

	# Safety fallback if an old town_meta.json without walk_decks is ever encountered
	if decks.is_empty():
		var fb := StaticBody3D.new()
		fb.name = "WalkDeck_fallback"
		fb.collision_layer = 1
		fb.collision_mask = 0
		fb.set_meta("surface", "stone")
		add_child(fb)
		_add_box_col(fb, Vector3(-2.0, -0.5, -10.0), Vector3(110.0, 1.0, 110.0))

	var body := StaticBody3D.new()
	body.name = "WorldColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "stone")
	add_child(body)
	for c in meta.get("colliders", []):
		var cv: Array = c.get("c", [0, 0, 0])
		var sv: Array = c.get("s", [1, 1, 1])
		var rz := float(c.get("rz", 0.0))
		var rx := float(c.get("rx", 0.0))
		_add_box_col(body, Vector3(float(cv[0]), float(cv[1]), float(cv[2])), Vector3(float(sv[0]), float(sv[1]), float(sv[2])), rz, rx)
	# Safety perimeter walls
	_add_box_col(body, Vector3(0.0, 3.0, 26.0), Vector3(52.0, 6.0, 1.0))
	_add_box_col(body, Vector3(0.0, 3.0, -45.5), Vector3(52.0, 6.0, 1.0))
	_add_box_col(body, Vector3(-25.0, 3.0, -10.0), Vector3(1.0, 6.0, 74.0))
	_add_box_col(body, Vector3(18.0, 3.0, -10.0), Vector3(1.0, 6.0, 74.0))


func _add_box_col(parent: Node3D, pos: Vector3, sz: Vector3, rot_z: float = 0.0, rot_x: float = 0.0) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	cs.position = pos
	if absf(rot_z) > 1e-4:
		cs.rotation.z = rot_z
	if absf(rot_x) > 1e-4:
		cs.rotation.x = rot_x
	parent.add_child(cs)
	return cs


func _setup_doors_and_interactables() -> void:
	doors.clear()
	interactables.clear()
	boat_interact_body = null
	boat_interact_idx = -1

	# 1. Hinged Doors from town_meta.json (solid layer 1 + interactable layer 8)
	if town_root:
		for d in meta.get("doors", []):
			var dname := str(d.get("name", ""))
			if dname.is_empty():
				continue
			var dnode := town_root.find_child(dname, true, false) as Node3D
			if dnode == null:
				push_warning("Door node missing in GLB: " + dname)
				continue
			var lo: Array = d.get("leaf_offset", [0.0, 1.2, 0.0])
			var ls: Array = d.get("leaf_size", [0.08, 2.4, 1.0])
			var col_sz := Vector3(float(ls[0]), float(ls[1]), float(ls[2]))
			var min_thick := maxf(float(d.get("col_thick", DOOR_COL_MIN_THICK)), DOOR_COL_MIN_THICK)
			if col_sz.x <= col_sz.z:
				col_sz.x = maxf(col_sz.x, min_thick)
			else:
				col_sz.z = maxf(col_sz.z, min_thick)
			var leaf_off := Vector3(float(lo[0]), float(lo[1]), float(lo[2]))
			var dbody := AnimatableBody3D.new()
			dbody.name = dname + "_Col"
			dbody.sync_to_physics = false
			dbody.collision_layer = 1 | 8
			dbody.collision_mask = 0
			dbody.set_meta("surface", "wood")
			var dcs := _add_box_col(dbody, leaf_off, col_sz)
			dnode.add_child(dbody)

			var closed := bool(d.get("closed_by_default", true))
			var base_yaw := dnode.rotation.y
			var open_rad := deg_to_rad(float(d.get("open_angle_deg", -92.0)))
			var is_open := not closed
			if is_open:
				dnode.rotation.y = base_yaw + open_rad

			var allow_smart := true
			if d.has("smart_swing"):
				allow_smart = bool(d["smart_swing"])
			elif d.has("fixed_swing"):
				allow_smart = not bool(d["fixed_swing"])
			elif dname.contains("SweetShop") or dname.contains("PondGate"):
				allow_smart = false

			var door_idx := doors.size()
			var label := str(d.get("label", dname))
			var piv_arr: Array = d.get("pivot", [dnode.global_position.x, dnode.global_position.y, dnode.global_position.z])
			var leaf_world := Vector3(float(piv_arr[0]) + float(lo[0]), float(piv_arr[1]) + float(lo[1]), float(piv_arr[2]) + float(lo[2]))

			var iidx := interactables.size()
			dbody.set_meta("interact_idx", iidx)
			interactables.append({
				"kind": "door",
				"label": label,
				"pos": leaf_world,
				"door_idx": door_idx,
				"body": dbody,
			})
			doors.append({
				"name": dname,
				"label": label,
				"node": dnode,
				"body": dbody,
				"col_shape": dcs,
				"leaf_offset": leaf_off,
				"leaf_size": col_sz,
				"pivot": Vector3(float(piv_arr[0]), float(piv_arr[1]), float(piv_arr[2])),
				"pos_xz": [leaf_world.x, leaf_world.z],
				"base_yaw": base_yaw,
				"open_rad": open_rad,
				"active_open_rad": open_rad,
				"allow_smart_swing": allow_smart,
				"is_open": is_open,
				"swinging": false,
				"pending_solid": false,
				"tween": null,
				"interact_idx": iidx,
			})

	# 2. World interactables (seat, lantern, board, chime, boat)
	var has_boat_entry := false
	for item in meta.get("interactables", []):
		var kind := str(item.get("kind", ""))
		var label := str(item.get("label", kind))
		var pa: Array = item.get("pos", [0.0, 0.5, 0.0])
		var pos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		var iidx := interactables.size()

		var tb := StaticBody3D.new()
		tb.name = "Interact_%s_%d" % [kind, iidx]
		tb.collision_layer = 8
		tb.collision_mask = 0
		tb.set_meta("interact_idx", iidx)

		var cs := CollisionShape3D.new()
		if kind == "seat":
			var sh := BoxShape3D.new()
			sh.size = Vector3(1.0, 0.9, 1.0)
			cs.shape = sh
			tb.position = pos + Vector3(0.0, 0.45, 0.0)
		elif kind == "lantern":
			var sh := SphereShape3D.new()
			sh.radius = 0.48
			cs.shape = sh
			tb.position = pos
		elif kind == "board":
			var sh := BoxShape3D.new()
			sh.size = Vector3(1.15, 1.5, 0.7)
			cs.shape = sh
			tb.position = pos + Vector3(0.0, 0.55, 0.0)
		elif kind == "chime":
			var sh := SphereShape3D.new()
			sh.radius = 0.65
			cs.shape = sh
			tb.position = pos
		elif kind == "boat":
			var sh := BoxShape3D.new()
			sh.size = Vector3(2.8, 2.0, 4.4)
			cs.shape = sh
			tb.position = boat_root.global_position + Vector3(0.0, 0.85, 0.0) if boat_root else pos
			boat_interact_body = tb
			boat_interact_idx = iidx
			has_boat_entry = true
		else:
			var sh := SphereShape3D.new()
			sh.radius = 0.6
			cs.shape = sh
			tb.position = pos

		tb.add_child(cs)
		add_child(tb)

		var rec: Dictionary = {
			"kind": kind,
			"label": label,
			"pos": pos,
			"yaw_deg": float(item.get("sit_yaw_deg", item.get("yaw_deg", 0.0))),
			"title": str(item.get("title", label)),
			"body_text": str(item.get("body", "")),
			"body": tb,
		}
		if kind == "seat":
			var spa: Array = item.get("sit_pos", pa)
			rec["sit_pos"] = Vector3(float(spa[0]), float(spa[1]), float(spa[2]))
		if kind == "lantern":
			var lit := bool(item.get("on_by_default", false))
			var col_arr: Array = item.get("color", [1.0, 0.66, 0.24])
			var lcol := Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]))
			# Tiny translucent additive ember core inside the real Blender lantern mesh (hidden when off)
			var orb := MeshInstance3D.new()
			orb.name = "LanternCore_%d" % iidx
			var sph := SphereMesh.new()
			sph.radius = 0.06
			sph.height = 0.12
			sph.radial_segments = 10
			sph.rings = 6
			var lmat := StandardMaterial3D.new()
			lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			lmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			lmat.albedo_color = Color(lcol.r, lcol.g, lcol.b, 0.52)
			sph.material = lmat
			orb.mesh = sph
			orb.position = pos
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.visible = lit
			add_child(orb)
			# GLES3 caps 8 OmniLights/mesh; keep toggleable lantern light off by default unless interacted
			var ol := OmniLight3D.new()
			ol.position = pos
			ol.light_color = lcol
			ol.light_energy = 1.45
			ol.omni_range = clampf(float(item.get("range", 5.2)), 3.0, 8.5)
			ol.omni_attenuation = 1.5
			ol.shadow_enabled = false
			ol.visible = lit and high_quality
			add_child(ol)
			rec["lit"] = lit
			rec["lantern_core"] = orb
			rec["lantern_mat"] = lmat
			rec["lantern_light"] = ol
		interactables.append(rec)

	# Guarantee a rideable boat trigger exists near boat_root even if omitted in meta
	if boat_root and not has_boat_entry:
		var bi := interactables.size()
		var btb := StaticBody3D.new()
		btb.name = "Interact_boat_auto"
		btb.collision_layer = 8
		btb.collision_mask = 0
		btb.set_meta("interact_idx", bi)
		var bcs := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(2.8, 2.0, 4.4)
		bcs.shape = bsh
		btb.position = boat_root.global_position + Vector3(0.0, 0.85, 0.0)
		btb.add_child(bcs)
		add_child(btb)
		boat_interact_body = btb
		boat_interact_idx = bi
		interactables.append({
			"kind": "boat",
			"label": "Thuyền 乌篷船",
			"pos": boat_root.global_position,
			"body": btb,
		})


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
	player.collision_layer = 2
	player.collision_mask = 1
	player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	player.floor_snap_length = 0.40
	player.floor_max_angle = deg_to_rad(52.0)
	player.floor_stop_on_slope = true
	player.wall_min_slide_angle = deg_to_rad(6.0)
	player.max_slides = 6
	player.safe_margin = 0.008

	var sp: Array = meta.get("spawn_1p", [4.4, 0.05, 18.0])
	player.position = Vector3(float(sp[0]), maxf(float(sp[1]), 0.05), float(sp[2]))
	cam_yaw = deg_to_rad(float(meta.get("spawn_yaw_deg", 22.0)))

	player_col = CollisionShape3D.new()
	player_cap = CapsuleShape3D.new()
	player_cap.radius = PLAYER_RADIUS
	player_cap.height = STAND_HEIGHT
	player_col.shape = player_cap
	player_col.position = Vector3(0.0, STAND_COL_Y, 0.0)
	player.add_child(player_col)

	player_visual = _build_stylized_traveler()
	player.add_child(player_visual)
	add_child(player)

	cam_sweep_sphere = SphereShape3D.new()
	cam_sweep_sphere.radius = CAM_SPHERE_RADIUS
	spring_arm = SpringArm3D.new()
	spring_arm.name = "CameraSpringArm"
	spring_arm.shape = cam_sweep_sphere
	spring_arm.collision_mask = 1
	spring_arm.margin = CAM_SPHERE_MARGIN
	spring_arm.spring_length = third_person_dist
	spring_arm.add_excluded_object(player.get_rid())
	player.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 56.0
	camera.near = 0.05
	camera.far = 180.0
	camera.cull_mask = 1 | 2 | 4
	add_child(camera)
	_reset_actor_interpolation(true)


func _reset_actor_interpolation(include_boat: bool = false) -> void:
	if player:
		player.reset_physics_interpolation()
	if camera:
		camera.reset_physics_interpolation()
	if include_boat and boat_root:
		boat_root.reset_physics_interpolation()
	if refl_cam:
		refl_cam.reset_physics_interpolation()


func _build_stylized_traveler() -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "TravelerAvatar"

	var robe_mat := StandardMaterial3D.new()
	robe_mat.albedo_color = Color(0.13, 0.19, 0.32)  # deep indigo Hanfu
	robe_mat.roughness = 0.86
	var cape_mat := StandardMaterial3D.new()
	cape_mat.albedo_color = Color(0.10, 0.14, 0.24)  # darker slate shoulder capelet
	cape_mat.roughness = 0.82
	var crimson_mat := StandardMaterial3D.new()
	crimson_mat.albedo_color = Color(0.78, 0.20, 0.20)  # Huizhou lacquer red trim/sash
	crimson_mat.roughness = 0.68
	var ivory_mat := StandardMaterial3D.new()
	ivory_mat.albedo_color = Color(0.92, 0.88, 0.78)  # inner collar
	ivory_mat.roughness = 0.78
	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.76, 0.60, 0.34)  # woven bamboo
	hat_mat.roughness = 0.84
	var hat_band_mat := StandardMaterial3D.new()
	hat_band_mat.albedo_color = Color(0.22, 0.16, 0.12)
	hat_band_mat.roughness = 0.75
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.88, 0.74, 0.62)
	skin_mat.roughness = 0.72
	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.10, 0.09, 0.10)
	hair_mat.roughness = 0.85
	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = Color(0.12, 0.11, 0.12)
	boot_mat.roughness = 0.80
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(1.0, 0.76, 0.34)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.54, 0.14)
	lantern_mat.emission_energy_multiplier = 2.4

	# Legs (pivoted at hips for swing)
	avatar_leg_l = Node3D.new()
	avatar_leg_l.position = Vector3(-0.10, 0.52, 0.0)
	root_n.add_child(avatar_leg_l)
	avatar_leg_r = Node3D.new()
	avatar_leg_r.position = Vector3(0.10, 0.52, 0.0)
	root_n.add_child(avatar_leg_r)
	for leg_pivot in [avatar_leg_l, avatar_leg_r]:
		var leg_m := _mk_cyl(0.068, 0.056, 0.42, 10, robe_mat)
		leg_m.position = Vector3(0.0, -0.21, 0.0)
		leg_pivot.add_child(leg_m)
		var boot_m := _mk_box(Vector3(0.105, 0.09, 0.18), boot_mat)
		boot_m.position = Vector3(0.0, -0.46, -0.03)
		leg_pivot.add_child(boot_m)

	# Flowing layered Hanfu robe skirt & torso
	var skirt := _mk_cyl(0.19, 0.32, 0.74, 16, robe_mat)
	skirt.position = Vector3(0.0, 0.48, 0.0)
	root_n.add_child(skirt)
	var skirt_hem := _mk_cyl(0.305, 0.328, 0.07, 16, crimson_mat)
	skirt_hem.position = Vector3(0.0, 0.14, 0.0)
	root_n.add_child(skirt_hem)

	var torso := _mk_cyl(0.20, 0.18, 0.44, 14, robe_mat)
	torso.position = Vector3(0.0, 1.03, 0.0)
	root_n.add_child(torso)

	# Inner ivory collar & crimson crossed Hanfu lapel (facing -Z forward)
	var collar_in := _mk_cyl(0.11, 0.13, 0.06, 12, ivory_mat)
	collar_in.position = Vector3(0.0, 1.24, 0.0)
	root_n.add_child(collar_in)
	var lapel_l := _mk_box(Vector3(0.055, 0.30, 0.025), crimson_mat)
	lapel_l.position = Vector3(-0.045, 1.11, -0.175)
	lapel_l.rotation = Vector3(0.0, 0.0, -0.46)
	root_n.add_child(lapel_l)
	var lapel_r := _mk_box(Vector3(0.055, 0.30, 0.025), crimson_mat)
	lapel_r.position = Vector3(0.045, 1.11, -0.18)
	lapel_r.rotation = Vector3(0.0, 0.0, 0.46)
	root_n.add_child(lapel_r)

	# Waist sash + bow knot + hanging crimson tassel
	var sash := _mk_cyl(0.205, 0.212, 0.13, 16, crimson_mat)
	sash.position = Vector3(0.0, 0.84, 0.0)
	root_n.add_child(sash)
	var knot := _mk_box(Vector3(0.14, 0.09, 0.06), crimson_mat)
	knot.position = Vector3(0.0, 0.84, -0.205)
	root_n.add_child(knot)
	avatar_tassel = Node3D.new()
	avatar_tassel.position = Vector3(-0.06, 0.80, -0.215)
	root_n.add_child(avatar_tassel)
	var t_cord := _mk_cyl(0.012, 0.012, 0.26, 6, crimson_mat)
	t_cord.position = Vector3(0.0, -0.13, 0.0)
	avatar_tassel.add_child(t_cord)
	var t_tip := _mk_cyl(0.024, 0.036, 0.10, 8, hat_mat)
	t_tip.position = Vector3(0.0, -0.28, 0.0)
	avatar_tassel.add_child(t_tip)

	# Shoulder capelet (云肩)
	var cape := _mk_cyl(0.15, 0.33, 0.14, 16, cape_mat)
	cape.position = Vector3(0.0, 1.19, 0.0)
	root_n.add_child(cape)
	var cape_trim := _mk_cyl(0.325, 0.338, 0.028, 16, crimson_mat)
	cape_trim.position = Vector3(0.0, 1.125, 0.0)
	root_n.add_child(cape_trim)

	# Left & Right wide-sleeve Hanfu arms (pivoted at shoulders)
	avatar_arm_l = Node3D.new()
	avatar_arm_l.position = Vector3(-0.24, 1.18, 0.0)
	root_n.add_child(avatar_arm_l)
	var sl_l := _mk_cyl(0.065, 0.092, 0.42, 10, robe_mat)
	sl_l.position = Vector3(-0.02, -0.20, 0.0)
	avatar_arm_l.add_child(sl_l)
	var cuff_l := _mk_cyl(0.090, 0.094, 0.045, 10, crimson_mat)
	cuff_l.position = Vector3(-0.02, -0.39, 0.0)
	avatar_arm_l.add_child(cuff_l)

	avatar_arm_r = Node3D.new()
	avatar_arm_r.position = Vector3(0.24, 1.18, 0.0)
	root_n.add_child(avatar_arm_r)
	var sl_r := _mk_cyl(0.065, 0.092, 0.40, 10, robe_mat)
	sl_r.position = Vector3(0.03, -0.18, -0.09)
	sl_r.rotation = Vector3(-0.52, 0.0, 0.0)
	avatar_arm_r.add_child(sl_r)
	var cuff_r := _mk_cyl(0.090, 0.094, 0.045, 10, crimson_mat)
	cuff_r.position = Vector3(0.03, -0.33, -0.19)
	cuff_r.rotation = Vector3(-0.52, 0.0, 0.0)
	avatar_arm_r.add_child(cuff_r)
	var rod := _mk_cyl(0.011, 0.009, 0.24, 6, hat_band_mat)
	rod.position = Vector3(0.06, -0.32, -0.25)
	rod.rotation = Vector3(1.15, 0.0, -0.22)
	avatar_arm_r.add_child(rod)

	# Swinging glowing paper lantern hung from right-hand rod tip (kept compact inside 3P capsule)
	avatar_lantern_pivot = Node3D.new()
	avatar_lantern_pivot.position = Vector3(0.08, -0.27, -0.32)
	avatar_arm_r.add_child(avatar_lantern_pivot)
	var l_cord := _mk_cyl(0.008, 0.008, 0.12, 6, hat_band_mat)
	l_cord.position = Vector3(0.0, -0.06, 0.0)
	avatar_lantern_pivot.add_child(l_cord)
	var lamp_body := _mk_cyl(0.075, 0.075, 0.16, 12, lantern_mat)
	lamp_body.position = Vector3(0.0, -0.18, 0.0)
	avatar_lantern_pivot.add_child(lamp_body)
	var l_cap_t := _mk_cyl(0.052, 0.062, 0.032, 10, hat_band_mat)
	l_cap_t.position = Vector3(0.0, -0.09, 0.0)
	avatar_lantern_pivot.add_child(l_cap_t)
	var l_cap_b := _mk_cyl(0.058, 0.048, 0.028, 10, hat_band_mat)
	l_cap_b.position = Vector3(0.0, -0.268, 0.0)
	avatar_lantern_pivot.add_child(l_cap_b)
	var l_tas := _mk_cyl(0.013, 0.020, 0.08, 6, crimson_mat)
	l_tas.position = Vector3(0.0, -0.32, 0.0)
	avatar_lantern_pivot.add_child(l_tas)

	player_lantern_light = OmniLight3D.new()
	player_lantern_light.position = Vector3(0.0, -0.20, 0.0)
	player_lantern_light.light_color = Color(1.0, 0.66, 0.26)
	player_lantern_light.light_energy = 1.0
	player_lantern_light.omni_range = 5.5
	player_lantern_light.shadow_enabled = false
	avatar_lantern_pivot.add_child(player_lantern_light)

	# Head + dark hair bun + wide bamboo Douli hat with dark rim band & top finial
	var neck := _mk_cyl(0.065, 0.072, 0.08, 10, skin_mat)
	neck.position = Vector3(0.0, 1.27, 0.0)
	root_n.add_child(neck)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.14
	hs.height = 0.28
	hs.material = skin_mat
	head.mesh = hs
	head.position = Vector3(0.0, 1.38, 0.0)
	root_n.add_child(head)
	var bun := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.075
	bs.height = 0.14
	bs.material = hair_mat
	bun.mesh = bs
	bun.position = Vector3(0.0, 1.46, 0.09)
	root_n.add_child(bun)

	var hat_cone := _mk_cyl(0.036, 0.39, 0.19, 22, hat_mat)
	hat_cone.position = Vector3(0.0, 1.56, 0.0)
	root_n.add_child(hat_cone)
	var hat_band := _mk_cyl(0.384, 0.40, 0.030, 22, hat_band_mat)
	hat_band.position = Vector3(0.0, 1.468, 0.0)
	root_n.add_child(hat_band)
	var hat_finial := _mk_cyl(0.025, 0.05, 0.045, 10, crimson_mat)
	hat_finial.position = Vector3(0.0, 1.67, 0.0)
	root_n.add_child(hat_finial)

	return root_n


func _mk_cyl(top_r: float, bot_r: float, h: float, segs: int, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.material = mat
	mi.mesh = cm
	return mi


func _mk_box(sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	return mi


func _setup_audio() -> void:
	if ResourceLoader.exists(AUDIO_PATH):
		var stream := load(AUDIO_PATH) as AudioStream
		if stream != null:
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			audio_player = AudioStreamPlayer.new()
			audio_player.stream = stream
			audio_player.volume_db = linear_to_db(maxf(0.001, audio_volume))
			audio_player.autoplay = verify_dir.is_empty()
			add_child(audio_player)

	sfx_bank = SfxBank.new()
	sfx_bank.build_all()
	sfx_players.clear()
	for i in range(4):
		var sp := AudioStreamPlayer.new()
		sp.name = "SfxPlayer_%d" % i
		add_child(sp)
		sfx_players.append(sp)


func _play_sfx(key: String, vol_scale: float = 1.0, pitch: float = 1.0) -> void:
	if audio_muted or not verify_dir.is_empty() or not shot_hud_path.is_empty():
		return
	if sfx_bank == null or sfx_players.is_empty():
		return
	var stream := sfx_bank.get_stream(key)
	if stream == null:
		return
	var sp := sfx_players[sfx_cursor % sfx_players.size()]
	sfx_cursor += 1
	sp.stream = stream
	sp.volume_db = linear_to_db(maxf(0.001, audio_volume * vol_scale))
	sp.pitch_scale = pitch
	sp.play()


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
	if active_hud.has_method("setup_world_map"):
		active_hud.setup_world_map(meta.get("map_shapes", {}), zones)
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
		"interact_prompt": interact_prompt,
		"interact_kind": interact_kind,
		"is_crouching": is_crouching,
		"is_seated": is_seated,
		"in_boat": in_boat,
		"world_map_open": world_map_open,
		"active_zone_idx": active_zone_idx,
	})
	_sig_prompt = interact_prompt
	_sig_kind = interact_kind
	_sig_preset = current_preset_name
	_sig_flags = int(is_crouching) | (int(is_seated) << 1) | (int(in_boat) << 2) | (int(world_map_open) << 3)
	_sig_zone = active_zone_idx
	last_synced_state_sig = ""


func _is_state_dirty() -> bool:
	var flags := int(is_crouching) | (int(is_seated) << 1) | (int(in_boat) << 2) | (int(world_map_open) << 3)
	return (
		interact_prompt != _sig_prompt
		or interact_kind != _sig_kind
		or current_preset_name != _sig_preset
		or flags != _sig_flags
		or active_zone_idx != _sig_zone
	)


func _rebuild_doors_state_cache() -> void:
	_doors_state_cache.clear()
	for d in doors:
		_doors_state_cache.append({"pos": d["pos_xz"], "open": bool(d["is_open"])})


func _get_doors_state() -> Array:
	if _doors_state_cache.size() != doors.size():
		_rebuild_doors_state_cache()
	return _doors_state_cache


func _update_minimap_ui() -> void:
	if active_hud == null or not active_hud.has_method("update_minimap") or player == null or camera == null:
		return
	var map_yaw := cam_yaw
	if view_mode == ViewMode.TOUR:
		var bz := camera.global_transform.basis.z
		map_yaw = atan2(bz.x, bz.z)
	active_hud.update_minimap(player.global_position, map_yaw, _get_initial_boat_pos(), _get_doors_state(), fade_alpha)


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
	_last_night_drag_refl_ms = Time.get_ticks_msec()
	_apply_lighting_state(true)
	_sync_hud()


func hud_set_night_drag(v: float) -> void:
	if not is_finite(v):
		return
	var clamped := clampf(v, 0.0, 1.0)
	target_night = clamped
	night_factor = clamped
	var now_ms := Time.get_ticks_msec()
	var refresh_refl := (now_ms - _last_night_drag_refl_ms) >= 90
	if refresh_refl:
		_last_night_drag_refl_ms = now_ms
	_apply_lighting_state(false)
	if refresh_refl and high_quality and refl_vp:
		if _should_skip_reflection():
			_refl_dirty = true
		else:
			refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func hud_set_night_commit(v: float) -> void:
	if not is_finite(v):
		return
	var clamped := clampf(v, 0.0, 1.0)
	target_night = clamped
	night_factor = clamped
	_last_night_drag_refl_ms = Time.get_ticks_msec()
	_apply_lighting_state(true)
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
	_apply_safe_area()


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
	if is_seated:
		_stand_up()
		return
	if in_boat or view_mode == ViewMode.TOUR or world_map_open or reader_open:
		return
	if is_crouching:
		_try_set_crouch(false)
		return
	if player and player.is_on_floor():
		player.velocity.y = 4.8


func hud_toggle_sprint() -> void:
	touch_sprint_active = not touch_sprint_active
	if touch_sprint_active and is_crouching:
		_try_set_crouch(false)
	_sync_hud()


func hud_toggle_crouch() -> void:
	if view_mode == ViewMode.TOUR or in_boat or is_seated or world_map_open or reader_open:
		return
	_try_set_crouch(not is_crouching)
	_sync_hud()


func hud_interact() -> void:
	if reader_open:
		hud_close_reader()
		return
	if in_boat:
		_exit_boat()
		return
	if is_seated:
		_stand_up()
		return
	if view_mode == ViewMode.TOUR or world_map_open:
		return
	_update_interact_focus()
	if focused_interact_idx >= 0 and focused_interact_idx < interactables.size():
		_execute_interact(focused_interact_idx)


func hud_toggle_world_map() -> void:
	world_map_open = not world_map_open
	if world_map_open:
		_release_mouse_capture()
		if reader_open:
			hud_close_reader()
	if active_hud and active_hud.has_method("set_world_map_open"):
		active_hud.set_world_map_open(world_map_open)
	_sync_hud()


func hud_close_reader() -> void:
	reader_open = false
	if active_hud and active_hud.has_method("show_reader"):
		active_hud.show_reader("", "")
	_sync_hud()


func hud_fast_travel(zone_idx: int) -> void:
	if zone_idx < 0 or zone_idx >= zones.size():
		return
	if in_boat:
		in_boat = false
		boat_speed = 0.0
		boat_vel = Vector3.ZERO
	if is_seated:
		is_seated = false
	if player_col:
		player_col.disabled = false
	if is_crouching:
		_apply_crouch_capsule(false)
	if reader_open:
		reader_open = false
		if active_hud and active_hud.has_method("show_reader"):
			active_hud.show_reader("", "")
	world_map_open = false
	if active_hud and active_hud.has_method("set_world_map_open"):
		active_hud.set_world_map_open(false)
	auto_tour = false

	var z: Dictionary = zones[zone_idx]
	var zp: Array = z.get("pos", [4.4, 0.05, 18.0])
	player.position = Vector3(float(zp[0]), maxf(float(zp[1]), 0.02), float(zp[2]))
	player.velocity = Vector3.ZERO
	cam_yaw = deg_to_rad(float(z.get("yaw_deg", 0.0)))
	cam_pitch = -0.05
	active_zone_idx = zone_idx
	fade_alpha = 0.96
	_play_sfx("warp", 0.78)
	hud_haptic()

	if view_mode == ViewMode.TOUR:
		view_mode = ViewMode.FIRST_PERSON
		_update_mode_ui()
	_sync_zone_caption()
	_update_player_camera(0.0, 0.0)
	_reset_actor_interpolation(true)
	_sync_reflection_camera(true)
	_update_interact_focus()
	_update_minimap_ui()
	_sync_hud()


func hud_request_sync() -> void:
	_sync_hud()
	_apply_safe_area()


func _toggle_door(door_idx: int) -> void:
	if door_idx < 0 or door_idx >= doors.size():
		return
	var d: Dictionary = doors[door_idx]
	var opening := not bool(d["is_open"])
	d["is_open"] = opening
	var prev_tw: Tween = d["tween"] as Tween
	if prev_tw and prev_tw.is_valid():
		prev_tw.kill()
	var dnode: Node3D = d["node"] as Node3D
	var dbody: AnimatableBody3D = d["body"] as AnimatableBody3D
	var base_yaw := float(d["base_yaw"])
	var swing_rad := float(d["open_rad"])
	if opening and bool(d.get("allow_smart_swing", false)) and player != null and dnode != null:
		var lo: Vector3 = d.get("leaf_offset", Vector3(0.5, 1.2, 0.0)) as Vector3
		var leaf_xz := Vector3(lo.x, 0.0, lo.z)
		if leaf_xz.length_squared() > 1e-4:
			var leaf_dir := (Basis(Vector3.UP, base_yaw) * leaf_xz.normalized())
			var normal := Vector3(-leaf_dir.z, 0.0, leaf_dir.x).normalized()
			var p_rel := player.global_position - dnode.global_position
			p_rel.y = 0.0
			var side := p_rel.dot(normal)
			if side > 0.05:
				swing_rad = absf(swing_rad)
			elif side < -0.05:
				swing_rad = -absf(swing_rad)
	d["active_open_rad"] = swing_rad
	var target_yaw := base_yaw + (swing_rad if opening else 0.0)
	# Make door non-solid to the player capsule while swinging so it never kicks or traps anyone
	if dbody:
		dbody.collision_layer = 8
	d["swinging"] = true
	d["pending_solid"] = false
	var tw := create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(dnode, "rotation:y", target_yaw, 0.38)
	tw.tween_callback(_on_door_swing_finished.bind(door_idx))
	d["tween"] = tw
	doors[door_idx] = d
	_rebuild_doors_state_cache()
	_play_sfx("door_open" if opening else "door_close", 0.85)
	hud_haptic()
	_update_interact_focus()
	_update_minimap_ui()
	_sync_hud()


func _on_door_swing_finished(door_idx: int) -> void:
	if door_idx < 0 or door_idx >= doors.size():
		return
	var d: Dictionary = doors[door_idx]
	d["swinging"] = false
	var dbody: AnimatableBody3D = d["body"] as AnimatableBody3D
	if _player_overlaps_door(d):
		if dbody:
			dbody.collision_layer = 8
		d["pending_solid"] = true
	else:
		if dbody:
			dbody.collision_layer = 1 | 8
		d["pending_solid"] = false
	doors[door_idx] = d


func _player_overlaps_door(d: Dictionary) -> bool:
	if player == null or player_col == null or player_cap == null:
		return false
	if player_col.disabled or in_boat or is_seated:
		return false
	var dcs := d.get("col_shape", null) as CollisionShape3D
	if dcs == null or not dcs.is_inside_tree():
		return false
	var box_sh := dcs.shape as BoxShape3D
	if box_sh == null:
		return false
	var p_local := dcs.global_transform.affine_inverse() * player_col.global_position
	var hx := box_sh.size.x * 0.5
	var hy := box_sh.size.y * 0.5
	var hz := box_sh.size.z * 0.5
	var r := PLAYER_RADIUS + 0.03
	var hh := maxf(player_cap.height * 0.5 - player_cap.radius, 0.0)
	if absf(p_local.y) > hy + hh + r:
		return false
	var dx := maxf(absf(p_local.x) - hx, 0.0)
	var dz := maxf(absf(p_local.z) - hz, 0.0)
	return (dx * dx + dz * dz) <= (r * r)


func _update_pending_doors() -> void:
	for i in range(doors.size()):
		var d: Dictionary = doors[i]
		if not bool(d.get("pending_solid", false)) or bool(d.get("swinging", false)):
			continue
		if not _player_overlaps_door(d):
			var dbody: AnimatableBody3D = d["body"] as AnimatableBody3D
			if dbody:
				dbody.collision_layer = 1 | 8
			d["pending_solid"] = false
			doors[i] = d


func _toggle_door_by_name(door_name: String) -> bool:
	for i in range(doors.size()):
		if str(doors[i]["name"]) == door_name:
			_toggle_door(i)
			return true
	return false


func _execute_interact(iidx: int) -> void:
	var item: Dictionary = interactables[iidx]
	var kind := str(item["kind"])
	match kind:
		"door":
			_toggle_door(int(item["door_idx"]))
		"seat":
			seat_pos_pre = player.position
			var sp: Vector3 = item.get("sit_pos", item["pos"]) as Vector3
			player.position = Vector3(sp.x, sp.y, sp.z)
			player.velocity = Vector3.ZERO
			cam_yaw = deg_to_rad(float(item.get("yaw_deg", 0.0)))
			cam_pitch = -0.04
			if is_crouching:
				_apply_crouch_capsule(false)
			if player_col:
				player_col.disabled = true
			is_seated = true
			_reset_actor_interpolation(false)
			_sync_zone_caption()
			_play_sfx("sit", 0.72)
			hud_haptic()
			_update_interact_focus()
			_sync_hud()
		"lantern":
			var lit := not bool(item.get("lit", false))
			item["lit"] = lit
			var core := item.get("lantern_core", null) as MeshInstance3D
			var ol := item.get("lantern_light", null) as OmniLight3D
			if core:
				core.visible = lit
			if ol:
				ol.visible = lit and high_quality
			interactables[iidx] = item
			_play_sfx("lantern", 0.75, 1.08 if lit else 0.86)
			hud_haptic()
			_update_interact_focus()
			_sync_hud()
		"board":
			reader_open = true
			_release_mouse_capture()
			if active_hud and active_hud.has_method("show_reader"):
				active_hud.show_reader(str(item.get("title", item.get("label", ""))), str(item.get("body_text", "")))
			_play_sfx("lantern", 0.45, 0.92)
			hud_haptic()
			_sync_hud()
		"chime":
			chime_vel = 1.65
			_play_sfx("chime", 0.90, randf_range(0.96, 1.04))
			hud_haptic()
		"boat":
			_enter_boat()


func _stand_up() -> void:
	if not is_seated:
		return
	is_seated = false
	if player_col:
		player_col.disabled = false
	var sp: Array = meta.get("spawn_1p", [4.4, 0.05, 18.0])
	var sp_vec := Vector3(float(sp[0]), maxf(float(sp[1]), 0.05), float(sp[2]))
	player.position = _resolve_safe_walk_pos(seat_pos_pre, sp_vec)
	player.velocity = Vector3.ZERO
	_reset_actor_interpolation(false)
	_update_active_zone()
	_sync_zone_caption()
	_play_sfx("sit", 0.55, 1.15)
	_update_interact_focus()
	_sync_hud()


func _enter_boat() -> void:
	if boat_root == null or in_boat:
		return
	if is_crouching:
		_apply_crouch_capsule(false)
	if is_seated:
		is_seated = false
	in_boat = true
	if player_col:
		player_col.disabled = true
	boat_speed = 0.0
	boat_vel = Vector3.ZERO
	boat_oar_timer = 0.15
	player.velocity = Vector3.ZERO
	player.position = boat_root.global_position + Vector3(0.0, 0.65, 0.0)
	boat_yaw = boat_root.rotation.y
	if player_visual:
		player_visual.visible = false
	if player_lantern_light:
		player_lantern_light.visible = false
	_reset_actor_interpolation(true)
	_sync_zone_caption()
	_play_sfx("oar", 0.78, 0.92)
	hud_haptic()
	_update_interact_focus()
	_sync_hud()


func _exit_boat() -> void:
	if not in_boat:
		return
	in_boat = false
	if player_col:
		player_col.disabled = false
	boat_speed = 0.0
	boat_vel = Vector3.ZERO
	var ex: Array = meta.get("boat_dock_exit", [-2.8, 0.08, -28.0])
	var ex_vec := Vector3(float(ex[0]), maxf(float(ex[1]), 0.05), float(ex[2]))
	var sp: Array = meta.get("spawn_1p", [4.4, 0.05, 18.0])
	var fallback := Vector3(float(sp[0]), maxf(float(sp[1]), 0.05), float(sp[2]))
	if zones.size() > 0:
		var lz: Dictionary = zones[zones.size() - 1]
		var lp: Array = lz.get("pos", [])
		if lp.size() == 3:
			fallback = Vector3(float(lp[0]), maxf(float(lp[1]), 0.05), float(lp[2]))
	player.position = _resolve_safe_walk_pos(ex_vec, fallback)
	player.velocity = Vector3.ZERO
	fade_alpha = 0.55
	if player_visual:
		player_visual.visible = (view_mode == ViewMode.THIRD_PERSON)
	if player_lantern_light:
		player_lantern_light.visible = (view_mode == ViewMode.THIRD_PERSON)
	_reset_actor_interpolation(true)
	_update_active_zone()
	_sync_zone_caption()
	_play_sfx("step_wood", 0.85, 0.95)
	hud_haptic()
	_update_interact_focus()
	_update_minimap_ui()
	_sync_hud()


func _try_set_crouch(want_crouch: bool) -> void:
	if want_crouch == is_crouching:
		return
	if not want_crouch and player != null and is_inside_tree():
		# Check headroom clearance before standing back up
		var from_p := player.global_position + Vector3(0.0, 0.95, 0.0)
		var to_p := player.global_position + Vector3(0.0, 1.74, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
		q.collision_mask = 1
		q.exclude = [player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return
	_apply_crouch_capsule(want_crouch)


func _apply_crouch_capsule(crouch: bool) -> void:
	is_crouching = crouch
	if crouch:
		touch_sprint_active = false
	if player_cap:
		player_cap.height = CROUCH_HEIGHT if crouch else STAND_HEIGHT
	if player_col:
		player_col.position.y = CROUCH_COL_Y if crouch else STAND_COL_Y


func _update_interact_focus() -> void:
	if in_boat:
		focused_interact_idx = -1
		interact_prompt = "Rời thuyền"
		interact_kind = "boat"
		return
	if is_seated:
		focused_interact_idx = -1
		interact_prompt = "Đứng dậy"
		interact_kind = "seat"
		return
	if view_mode == ViewMode.TOUR or world_map_open or reader_open or camera == null or player == null or not is_inside_tree():
		focused_interact_idx = -1
		interact_prompt = ""
		interact_kind = ""
		return

	var space := get_world_3d().direct_space_state
	var best_idx := -1
	if view_mode == ViewMode.FIRST_PERSON:
		var origin := camera.global_position
		var fwd := -camera.global_transform.basis.z
		_ray_query.from = origin
		_ray_query.to = origin + fwd * 3.5
		_ray_query.collision_mask = 8
		_ray_query.exclude = []
		var hit := space.intersect_ray(_ray_query)
		if not hit.is_empty():
			var col_obj := hit["collider"] as Object
			if col_obj and col_obj.has_meta("interact_idx"):
				best_idx = int(col_obj.get_meta("interact_idx"))
	else:
		var pivot := player.global_position + Vector3(0.0, 1.35, 0.0)
		var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
		_ray_query.from = pivot
		_ray_query.to = pivot + fwd * 3.8
		_ray_query.collision_mask = 8
		_ray_query.exclude = []
		var hit := space.intersect_ray(_ray_query)
		if not hit.is_empty():
			var col_obj := hit["collider"] as Object
			if col_obj and col_obj.has_meta("interact_idx"):
				best_idx = int(col_obj.get_meta("interact_idx"))
		if best_idx < 0:
			var best_d := 2.45
			for i in range(interactables.size()):
				var p_it: Vector3 = (boat_root.global_position if (str(interactables[i]["kind"]) == "boat" and boat_root) else interactables[i]["pos"] as Vector3)
				var d := player.global_position.distance_to(p_it)
				if d < best_d:
					best_d = d
					best_idx = i

	# Generous boat boarding distance when standing on the pier edge
	if best_idx < 0 and boat_root and boat_interact_idx >= 0:
		if player.global_position.distance_to(boat_root.global_position) < 4.2 and player.position.z < -25.5:
			best_idx = boat_interact_idx

	focused_interact_idx = best_idx
	if best_idx < 0 or best_idx >= interactables.size():
		interact_prompt = ""
		interact_kind = ""
		return

	var item: Dictionary = interactables[best_idx]
	var kind := str(item["kind"])
	var lbl := str(item["label"])
	interact_kind = kind
	match kind:
		"door":
			var is_open := bool(doors[int(item["door_idx"])]["is_open"])
			interact_prompt = ("Đóng cửa %s" if is_open else "Mở cửa %s") % lbl
		"seat":
			interact_prompt = lbl if lbl.begins_with("Ngồi") else ("Ngồi · %s" % lbl)
		"lantern":
			var lit := bool(item.get("lit", false))
			if lbl.begins_with("Bật/tắt "):
				interact_prompt = ("Tắt " if lit else "Bật ") + lbl.trim_prefix("Bật/tắt ")
			else:
				interact_prompt = ("Tắt đèn · %s" if lit else "Bật đèn · %s") % lbl
		"board":
			interact_prompt = lbl if lbl.begins_with("Đọc") else ("Đọc · %s" % lbl)
		"chime":
			interact_prompt = lbl if (lbl.begins_with("Gõ") or lbl.begins_with("Rung")) else ("Rung · %s" % lbl)
		"boat":
			interact_prompt = lbl if lbl.begins_with("Lên") else "Lên thuyền"
		_:
			interact_prompt = lbl


func _update_active_zone() -> void:
	if player == null or zones.is_empty():
		active_zone_idx = -1
		return
	var best_idx := -1
	var best_d2 := 7.5 * 7.5
	for i in range(zones.size()):
		var zp: Array = zones[i].get("pos", [0, 0, 0])
		var dx := player.position.x - float(zp[0])
		var dy := (player.position.y - float(zp[1])) * 2.5
		var dz := player.position.z - float(zp[2])
		var d2 := dx * dx + dy * dy + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	active_zone_idx = best_idx


func _sync_zone_caption() -> void:
	if view_mode == ViewMode.TOUR or zones.is_empty() or player == null:
		return
	var zidx := active_zone_idx
	if zidx < 0 or zidx >= zones.size():
		var best_i := -1
		var best_d2 := INF
		for i in range(zones.size()):
			var zp: Array = zones[i].get("pos", [])
			if zp.size() == 3:
				var dx := player.position.x - float(zp[0])
				var dy := (player.position.y - float(zp[1])) * 2.5
				var dz := player.position.z - float(zp[2])
				var d2 := dx * dx + dy * dy + dz * dz
				if d2 < best_d2:
					best_d2 = d2
					best_i = i
		zidx = best_i
	if zidx < 0 or zidx >= zones.size():
		return
	var z: Dictionary = zones[zidx]
	var zname := str(z.get("name", z.get("short", "")))
	var zshort := str(z.get("short", zname))
	var mode_tag := "Góc nhìn 1P" if view_mode == ViewMode.FIRST_PERSON else "Góc nhìn 3P"
	if in_boat:
		mode_tag = "Đang chèo thuyền"
	elif is_seated:
		mode_tag = "Đang ngồi nghỉ"
	current_preset_name = zname
	current_caption = "%s · %s" % [mode_tag, zshort]


func _probe_walk_floor_y(x: float, z: float, max_y: float = 1.5) -> Variant:
	if not is_inside_tree() or player == null:
		return null
	var space := get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(Vector3(x, max_y, z), Vector3(x, water_y, z))
	rq.collision_mask = 1
	rq.exclude = [player.get_rid()]
	var hit := space.intersect_ray(rq)
	if hit.is_empty():
		return null
	var col := hit.get("collider", null) as Node
	if col == null or not col.name.begins_with("WalkDeck_"):
		return null
	var floor_y := (hit["position"] as Vector3).y
	if floor_y < water_y + 0.04:
		return null
	return floor_y


func _probe_walk_floor_and_clearance(x: float, z: float, max_y: float = 1.5) -> Variant:
	var floor_v: Variant = _probe_walk_floor_y(x, z, max_y)
	if floor_v == null:
		return null
	var floor_y := float(floor_v)
	var cap := CapsuleShape3D.new()
	cap.radius = PLAYER_RADIUS
	cap.height = STAND_HEIGHT
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = 1
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(x, floor_y + STAND_COL_Y + 0.08, z))
	sq.exclude = [player.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(sq, 1).is_empty():
		return null
	return floor_y + 0.05


func _resolve_safe_walk_pos(cand: Vector3, fallback: Vector3) -> Vector3:
	var safe_y: Variant = _probe_walk_floor_and_clearance(cand.x, cand.z)
	if safe_y != null:
		return Vector3(cand.x, float(safe_y), cand.z)
	var fb_y: Variant = _probe_walk_floor_and_clearance(fallback.x, fallback.z)
	if fb_y != null:
		return Vector3(fallback.x, float(fb_y), fallback.z)
	return fallback


func _rescue_from_water() -> void:
	if player_col and not in_boat and not is_seated:
		player_col.disabled = false
	var sp: Array = meta.get("spawn_1p", [4.4, 0.08, 18.0])
	var target_pos := Vector3(float(sp[0]), maxf(float(sp[1]), 0.08), float(sp[2]))
	var best_d2 := INF
	for z in zones:
		var zp: Array = z.get("pos", [])
		if zp.size() == 3 and float(zp[1]) < 1.5:
			var cand := Vector3(float(zp[0]), maxf(float(zp[1]), 0.08), float(zp[2]))
			var d2 := player.position.distance_squared_to(cand)
			if d2 < best_d2:
				best_d2 = d2
				target_pos = cand
	var de: Array = meta.get("boat_dock_exit", [])
	if de.size() == 3:
		var dc := Vector3(float(de[0]), maxf(float(de[1]), 0.08), float(de[2]))
		if player.position.distance_squared_to(dc) < best_d2:
			target_pos = dc
	player.position = target_pos
	player.velocity = Vector3.ZERO
	fade_alpha = 0.85
	if view_mode != ViewMode.TOUR:
		_update_player_camera(0.0, 0.0)
	_reset_actor_interpolation(false)
	_update_active_zone()
	_sync_zone_caption()
	_play_sfx("splash", 0.92)
	hud_haptic()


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
	var qt := _get_current_water_tier()
	for wm in water_mats:
		wm.set_shader_parameter("use_planar", 1.0 if high_quality else 0.0)
		wm.set_shader_parameter("quality_tier", qt)
	if sun_light:
		sun_light.shadow_enabled = high_quality
	for w in warm_lights:
		var l: OmniLight3D = w["node"]
		l.visible = high_quality
	for item in interactables:
		if str(item["kind"]) == "lantern":
			var lit := bool(item.get("lit", false))
			var core := item.get("lantern_core", null) as MeshInstance3D
			if core:
				core.visible = lit
			var ol := item.get("lantern_light", null) as OmniLight3D
			if ol:
				ol.visible = lit and high_quality
	if player_lantern_light:
		player_lantern_light.visible = (view_mode == ViewMode.THIRD_PERSON) and not in_boat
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
		if in_boat:
			in_boat = false
			boat_speed = 0.0
			boat_vel = Vector3.ZERO
		if is_seated:
			is_seated = false
		if player_col:
			player_col.disabled = false
		if camera:
			camera.near = 0.12
		if presets.size() > 0 and active_preset_idx >= 0 and active_preset_idx < presets.size():
			var p: Dictionary = presets[active_preset_idx]
			current_preset_name = str(p.get("name", ""))
			current_caption = str(p.get("desc", ""))
	if view_mode != ViewMode.TOUR:
		auto_tour = false
		if camera:
			camera.near = 0.05 if view_mode == ViewMode.FIRST_PERSON else 0.12
		if player_col and not in_boat and not is_seated:
			player_col.disabled = false
		if prev_mode == ViewMode.TOUR:
			var cur := camera.global_position
			var sp: Array = meta.get("spawn_1p", [4.4, 0.05, 18.0])
			var sp_vec := Vector3(float(sp[0]), maxf(float(sp[1]), 0.05), float(sp[2]))
			if is_crouching:
				_apply_crouch_capsule(false)
			var on_bridge := (cur.z > -5.9 and cur.z < -3.1) or (cur.z > -17.3 and cur.z < -14.3)
			var in_canal := absf(cur.x) < 2.05 and cur.z > -19.8 and not on_bridge
			var in_bounds := cur.x >= -18.0 and cur.x <= 9.2 and cur.z >= -28.8 and cur.z <= 22.2 and cur.y <= 5.5
			var target_pos := sp_vec
			if in_bounds and not in_canal:
				var probe_top := maxf(1.5, cur.y + 0.25)
				var floor_v: Variant = _probe_walk_floor_y(cur.x, cur.z, probe_top)
				if floor_v != null:
					var floor_y := float(floor_v)
					if floor_y <= 3.35 and cur.y >= floor_y + 0.2 and cur.y <= floor_y + 2.5:
						var cap := CapsuleShape3D.new()
						cap.radius = PLAYER_RADIUS
						cap.height = STAND_HEIGHT
						var sq := PhysicsShapeQueryParameters3D.new()
						sq.shape = cap
						sq.collision_mask = 1
						sq.transform = Transform3D(Basis.IDENTITY, Vector3(cur.x, floor_y + STAND_COL_Y + 0.08, cur.z))
						sq.exclude = [player.get_rid()]
						if get_world_3d().direct_space_state.intersect_shape(sq, 1).is_empty():
							target_pos = Vector3(cur.x, floor_y + 0.05, cur.z)
			player.position = target_pos
			player.velocity = Vector3.ZERO
			_update_player_camera(0.0, 0.0)
			_reset_actor_interpolation(false)
			_sync_reflection_camera(true)
		_update_active_zone()
		_sync_zone_caption()
	_update_mode_ui()


func _update_mode_ui() -> void:
	if player_visual:
		player_visual.visible = (view_mode == ViewMode.THIRD_PERSON) and not in_boat
	if player_lantern_light:
		player_lantern_light.visible = (view_mode == ViewMode.THIRD_PERSON) and not in_boat
	_update_interact_focus()
	_sync_hud()


func _update_sprint_btn() -> void:
	_sync_hud()


func _on_viewport_size_changed() -> void:
	_apply_mobile_dp_scale()
	_update_reflection_vp_size()
	_apply_safe_area()


func _apply_mobile_dp_scale() -> void:
	var sim_android := OS.is_debug_build() and (ui_profile_override in ["android", "mobile"] or force_mobile_ui)
	if not (OS.has_feature("android") or OS.has_feature("ios") or sim_android):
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
		camera.reset_physics_interpolation()
		_sync_reflection_camera(true)
		_apply_lighting_state(true)
	else:
		tour_from_pos = camera.global_position
		tour_from_target = tour_target
		tour_from_fov = camera.fov
		tour_transition_t = 0.0

	current_caption = str(p.get("desc", ""))
	current_preset_name = str(p.get("name", ""))
	_sync_hud()


func _should_skip_reflection() -> bool:
	if view_mode != ViewMode.TOUR and player != null:
		# Skip planar reflection pass when player is inside Persimmon Courtyard or on 2F Balcony
		if (player.position.x < -5.0 and player.position.z > 3.5) or player.position.y > 2.2:
			return true
	if camera != null:
		var cp := camera.global_position
		if cp.x < -5.0 and cp.z > 3.5:
			return true
	return false


func _sync_reflection_camera(force_update: bool = false) -> void:
	if not high_quality or not refl_cam or not camera or not refl_vp:
		return
	if _should_skip_reflection():
		_refl_dirty = true
		return
	var interval := maxi(1, profile.refl_interval if profile else 3)
	if not force_update:
		_refl_skip_counter += 1
		if _refl_skip_counter < interval and not _refl_dirty:
			return
	var cp := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var r_pos := Vector3(cp.x, 2.0 * water_y - cp.y, cp.z)
	var r_fwd := Vector3(fwd.x, -fwd.y, fwd.z).normalized()
	refl_cam.fov = camera.fov
	refl_cam.global_position = r_pos
	refl_cam.look_at(r_pos + r_fwd * 10.0, Vector3.UP)
	var moved := refl_cam.global_transform.origin.distance_squared_to(last_refl_xf.origin) > 0.04 \
		or refl_cam.global_transform.basis.z.dot(last_refl_xf.basis.z) < 0.996
	if force_update or _refl_dirty or moved:
		_refl_dirty = false
		_refl_skip_counter = 0
		refl_frame_counter += 1
		last_refl_xf = refl_cam.global_transform
		refl_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _apply_lighting_state(update_refl: bool = true) -> void:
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
		env.ambient_light_energy = lerpf(0.62, 0.50, n)
		env.fog_light_color = Color(0.92, 0.56, 0.24).lerp(Color(0.12, 0.17, 0.28), n)
		env.fog_density = lerpf(0.0062, 0.0080, n)
		env.tonemap_exposure = lerpf(0.96, 1.14, n)
		env.glow_intensity = lerpf(0.24, 0.42, n)
		env.glow_hdr_threshold = 1.32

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
	if update_refl and high_quality and refl_vp:
		if _should_skip_reflection():
			_refl_dirty = true
		else:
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
		if world_map_open or reader_open:
			return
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
	elif event is InputEventMouseMotion and (mouse_dragging or mouse_captured) and not world_map_open and not reader_open:
		_apply_look_delta((event as InputEventMouseMotion).relative)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if world_map_open or reader_open:
				return
			active_touches[st.index] = st.position
			if active_touches.size() == 2:
				var pts := active_touches.values()
				last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			elif drag_touch_idx == -1:
				drag_touch_idx = st.index
	elif event is InputEventScreenDrag:
		if world_map_open or reader_open:
			return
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
			if reader_open:
				hud_close_reader()
			elif world_map_open:
				hud_toggle_world_map()
			elif mouse_captured:
				_release_mouse_capture()
			elif active_hud and bool(active_hud.panel_open) and not hud_collapsed:
				active_hud.set_panel_open(false)
			elif hud_collapsed:
				_toggle_collapse()
		elif event.is_action_pressed("map_toggle"):
			hud_toggle_world_map()
		elif event.is_action_pressed("interact"):
			hud_interact()
		elif event.is_action_pressed("crouch"):
			hud_toggle_crouch()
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
		elif k >= KEY_1 and k <= KEY_6 and not world_map_open and not reader_open:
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
	if fade_alpha > 0.0:
		fade_alpha = maxf(0.0, fade_alpha - delta / 0.22)

	if absf(night_factor - target_night) > 0.002:
		night_factor = move_toward(night_factor, target_night, delta * 0.55)
		var now_ms := Time.get_ticks_msec()
		var settled := absf(night_factor - target_night) <= 0.002
		var refresh_refl := settled or (now_ms - _last_night_drag_refl_ms) >= 90
		if refresh_refl:
			_last_night_drag_refl_ms = now_ms
		_apply_lighting_state(refresh_refl)

	# Damped harmonic wind chime swing
	if chime_node:
		if absf(chime_angle) > 0.001 or absf(chime_vel) > 0.001:
			chime_vel += (-18.0 * chime_angle - 1.9 * chime_vel) * delta
			chime_angle += chime_vel * delta
			chime_node.rotation.x = chime_angle * 0.45
			chime_node.rotation.z = chime_angle * 0.85
		else:
			chime_node.rotation.z = sin(elapsed_time * 1.4) * 0.025

	# Ambient boat buoyancy (when parked; driven boat updates in _update_boat_movement)
	if boat_root and not in_boat:
		boat_root.position.y = boat_base_y + sin(elapsed_time * 1.1) * 0.045
		boat_root.rotation.z = sin(elapsed_time * 0.85 + 0.6) * 0.030
		boat_root.rotation.x = cos(elapsed_time * 0.65) * 0.016
		if boat_interact_body:
			boat_interact_body.position = boat_root.global_position + Vector3(0.0, 0.85, 0.0)
	_update_water_boat_pos()

	if not verify_dir.is_empty():
		_step_verify_shots(delta)
		_sync_reflection_camera()
		return

	if not shot_hud_path.is_empty():
		shot_hud_wait += 1
		if view_mode != ViewMode.TOUR:
			_update_player_camera(0.0, 0.0)
		_update_interact_focus()
		_update_minimap_ui()
		_sync_reflection_camera()
		if shot_hud_wait >= 24:
			var img := get_viewport().get_texture().get_image()
			if img:
				img.save_png(shot_hud_path)
				print("SAVED_HUD_SHOT ", shot_hud_path)
			get_tree().quit(0)
		return

	_update_pending_doors()

	if view_mode == ViewMode.TOUR:
		_update_tour_camera(delta)
	elif in_boat:
		_update_boat_movement(delta)
	elif is_seated:
		_update_seated_state(delta)
	else:
		_update_player_movement(delta)

	var prev_zone_idx := active_zone_idx
	_update_interact_focus()
	_update_active_zone()
	if view_mode != ViewMode.TOUR and active_zone_idx != prev_zone_idx:
		_sync_zone_caption()
	if _is_state_dirty():
		_sync_hud()
	_update_minimap_ui()
	_sync_reflection_camera()

	if stats_visible and active_hud:
		_stats_accum += delta
		if _stats_accum >= 0.25:
			_stats_accum = 0.0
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


func _read_move_input() -> Vector2:
	if world_map_open or reader_open:
		return Vector2.ZERO
	var v := Vector2.ZERO
	v.x = Input.get_axis("move_left", "move_right") + joy_vec.x
	v.y = Input.get_axis("move_forward", "move_back") + joy_vec.y
	if v.length() > 1.0:
		v = v.normalized()
	return v


func _update_seated_state(delta: float) -> void:
	var mv := _read_move_input()
	if mv.length() > 0.25 or Input.is_action_just_pressed("jump"):
		_stand_up()
		return
	var target_eye := 0.72
	eye_y_cur = lerpf(eye_y_cur, target_eye, minf(1.0, delta * 10.0))
	if view_mode == ViewMode.FIRST_PERSON:
		camera.global_position = player.global_position + Vector3(0.0, eye_y_cur, 0.0)
		camera.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
		camera.fov = lerpf(camera.fov, 60.0, minf(1.0, delta * 8.0))
	else:
		_update_player_camera(0.0, delta)


func _apply_boat_bumper(np: Vector3, vel: Vector3, normal: Vector3, pen: float, dt: float) -> Dictionary:
	var n := Vector3(normal.x, 0.0, normal.z).normalized()
	var out_pos := np
	var out_vel := vel
	var out_spd := boat_speed
	if pen > 0.0:
		# Progressive soft push out of cushion band (caps deep penetration smoothly without snapping)
		var push := minf(pen, maxf(pen * minf(1.0, dt * 14.0), pen - 0.16))
		out_pos += n * maxf(0.0, push)
	var vn := out_vel.dot(n)
	if vn < 0.0:
		var v_norm := n * vn
		var v_tan := out_vel - v_norm
		out_vel = v_tan * 0.90 - v_norm * 0.22
		out_spd *= lerpf(1.0, 0.38, clampf(absf(vn) / 3.8, 0.0, 1.0))
	return {"pos": out_pos, "vel": out_vel, "spd": out_spd}


func _update_boat_movement(delta: float) -> void:
	if boat_root == null:
		in_boat = false
		return
	var dt := clampf(delta, 0.0, 0.033)
	var mv := _read_move_input()
	var thrust := -mv.y
	var steer := -mv.x
	var max_fwd := 3.8
	var max_rev := -2.2
	var target_spd := thrust * (max_fwd if thrust >= 0.0 else -max_rev)
	boat_speed = lerpf(boat_speed, target_spd, minf(1.0, dt * 3.2))
	var yaw_delta := steer * 1.08 * dt * (0.65 + 0.35 * clampf(absf(boat_speed) / 2.2, 0.0, 1.0))
	boat_yaw += yaw_delta
	cam_yaw += yaw_delta

	var fwd := Vector3(-sin(boat_yaw), 0.0, -cos(boat_yaw))
	var desired_vel := fwd * boat_speed
	boat_vel = boat_vel.lerp(desired_vel, minf(1.0, dt * 4.5))
	var np := boat_root.position + boat_vel * dt

	# Soft cushioned bumper reflection + tangential slide along pond bounds
	var edge_buf := 0.45
	if np.x < BOAT_MIN_X + edge_buf:
		var r := _apply_boat_bumper(np, boat_vel, Vector3(1.0, 0.0, 0.0), (BOAT_MIN_X + edge_buf) - np.x, dt)
		np = r["pos"]
		boat_vel = r["vel"]
		boat_speed = float(r["spd"])
	elif np.x > BOAT_MAX_X - edge_buf:
		var r := _apply_boat_bumper(np, boat_vel, Vector3(-1.0, 0.0, 0.0), np.x - (BOAT_MAX_X - edge_buf), dt)
		np = r["pos"]
		boat_vel = r["vel"]
		boat_speed = float(r["spd"])
	if np.z < BOAT_MIN_Z + edge_buf:
		var r := _apply_boat_bumper(np, boat_vel, Vector3(0.0, 0.0, 1.0), (BOAT_MIN_Z + edge_buf) - np.z, dt)
		np = r["pos"]
		boat_vel = r["vel"]
		boat_speed = float(r["spd"])
	elif np.z > BOAT_MAX_Z - edge_buf:
		var r := _apply_boat_bumper(np, boat_vel, Vector3(0.0, 0.0, -1.0), np.z - (BOAT_MAX_Z - edge_buf), dt)
		np = r["pos"]
		boat_vel = r["vel"]
		boat_speed = float(r["spd"])

	# Soft rounded-box bumper around boat pier pilings (x in [-4.5, -1.1], z > -28.9)
	var pier_min_x := -4.45
	var pier_max_x := -1.15
	var pier_min_z := -28.85
	var pier_max_z := BOAT_MAX_Z + 1.0
	var pier_r := 0.55
	var cx := clampf(np.x, pier_min_x, pier_max_x)
	var cz := clampf(np.z, pier_min_z, pier_max_z)
	var diff := Vector3(np.x - cx, 0.0, np.z - cz)
	var d_pier := diff.length()
	if d_pier < pier_r:
		var n_pier := Vector3(0.0, 0.0, -1.0)
		var pen_pier := pier_r - d_pier
		if d_pier > 0.001:
			n_pier = diff / d_pier
		else:
			var d_z := absf(np.z - pier_min_z)
			var d_xl := absf(np.x - pier_min_x)
			var d_xr := absf(pier_max_x - np.x)
			if d_z <= d_xl and d_z <= d_xr:
				n_pier = Vector3(0.0, 0.0, -1.0)
				pen_pier = pier_r + d_z
			elif d_xl <= d_xr:
				n_pier = Vector3(-1.0, 0.0, 0.0)
				pen_pier = pier_r + d_xl
			else:
				n_pier = Vector3(1.0, 0.0, 0.0)
				pen_pier = pier_r + d_xr
		var rp := _apply_boat_bumper(np, boat_vel, n_pier, pen_pier, dt)
		np = rp["pos"]
		boat_vel = rp["vel"]
		boat_speed = float(rp["spd"])

	np.x = clampf(np.x, BOAT_MIN_X, BOAT_MAX_X)
	np.z = clampf(np.z, BOAT_MIN_Z, BOAT_MAX_Z)
	np.y = boat_base_y + sin(elapsed_time * 1.35) * 0.052 + clampf(absf(boat_speed) * 0.008, 0.0, 0.03)
	boat_root.position = np
	boat_root.rotation.y = boat_yaw
	boat_root.rotation.z = lerpf(boat_root.rotation.z, steer * 0.065 + sin(elapsed_time * 0.95) * 0.025, minf(1.0, dt * 6.0))
	boat_root.rotation.x = lerpf(boat_root.rotation.x, -boat_speed * 0.018 + cos(elapsed_time * 0.72) * 0.014, minf(1.0, dt * 6.0))
	if boat_interact_body:
		boat_interact_body.position = boat_root.global_position + Vector3(0.0, 0.85, 0.0)

	player.position = boat_root.global_position + Vector3(0.0, 0.65, 0.0)
	player.velocity = Vector3.ZERO

	if absf(boat_speed) > 0.45:
		boat_oar_timer -= dt
		if boat_oar_timer <= 0.0:
			boat_oar_timer = lerpf(1.45, 0.85, clampf(absf(boat_speed) / 3.8, 0.0, 1.0))
			_play_sfx("oar", 0.58, randf_range(0.88, 1.08))

	if view_mode == ViewMode.FIRST_PERSON:
		camera.near = 0.05
		camera.global_position = boat_root.global_position + Vector3(0.0, 1.38, 0.0)
		camera.rotation = Vector3(cam_pitch, cam_yaw, boat_root.rotation.z * 0.35)
		camera.fov = lerpf(camera.fov, 64.0 if absf(boat_speed) > 2.2 else 62.0, minf(1.0, dt * 6.0))
	else:
		camera.near = 0.12
		var pivot := boat_root.global_position + Vector3(0.0, 1.25, 0.0)
		var cp := cos(clampf(cam_pitch, -0.75, 0.40))
		var back := Vector3(sin(cam_yaw) * cp, -sin(clampf(cam_pitch, -0.75, 0.40)), cos(cam_yaw) * cp)
		var desired := pivot + back * maxf(third_person_dist, 5.2)
		camera.global_position = _sweep_camera_pos(pivot, desired, 0.20)
		camera.look_at(pivot, Vector3.UP)
		camera.fov = lerpf(camera.fov, 60.0, minf(1.0, dt * 6.0))


func _update_player_movement(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.033)
	if dt <= 0.0:
		var idle_spd := Vector2(player.velocity.x, player.velocity.z).length()
		_update_player_camera(idle_spd, 0.0, false)
		return
	var input_dir := _read_move_input()
	var sprinting := (Input.is_action_pressed("sprint") or touch_sprint_active) and not is_crouching
	var spd := CROUCH_SPEED if is_crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var wish := (right * input_dir.x - fwd * input_dir.y) * spd
	var prev_h_spd := Vector2(player.velocity.x, player.velocity.z).length()
	player.velocity.x = lerpf(player.velocity.x, wish.x, minf(1.0, dt * 12.0))
	player.velocity.z = lerpf(player.velocity.z, wish.z, minf(1.0, dt * 12.0))
	var was_on_floor := player.is_on_floor()
	var just_jumped := false
	if was_on_floor and not world_map_open and not reader_open and Input.is_action_just_pressed("jump"):
		if is_crouching:
			_try_set_crouch(false)
		else:
			player.velocity.y = 4.8
			just_jumped = true

	# Sub-step movement so max displacement per physics sweep stays <= 0.10m (physically prevents tunneling)
	var true_vel := player.velocity
	var max_h_disp := Vector2(true_vel.x, true_vel.z).length() * dt
	var max_v_disp := absf(true_vel.y) * dt
	var substeps := clampi(int(ceil(maxf(max_h_disp, max_v_disp) / MAX_STEP_DISP)), 1, 4)
	var sub_dt := dt / float(substeps)
	var phys_dt := maxf(get_physics_process_delta_time(), 0.001)
	var v_scale := sub_dt / phys_dt
	var hit_wall := false
	var wish_h := Vector3(wish.x, 0.0, wish.z)
	for _s in range(substeps):
		var step_in_h := Vector3(true_vel.x, 0.0, true_vel.z)
		var step_was_floor := player.is_on_floor()
		if not step_was_floor:
			true_vel.y -= 12.5 * sub_dt
		player.velocity = true_vel * v_scale
		player.move_and_slide()
		var out_vel := player.velocity / v_scale
		# Collect genuine vertical/steep wall normals (ignore walkable slopes n.y > 0.62 and ceilings n.y < -0.5)
		_wall_normals_buf.clear()
		if player.is_on_wall():
			var wn := player.get_wall_normal()
			if wn.y >= -0.5 and wn.y <= 0.62:
				var wn_h := Vector3(wn.x, 0.0, wn.z)
				if wn_h.length_squared() > 1e-6:
					_wall_normals_buf.append(wn_h.normalized())
		for ci in range(player.get_slide_collision_count()):
			var sc := player.get_slide_collision(ci)
			if sc == null:
				continue
			var n := sc.get_normal()
			if n.y >= -0.5 and n.y <= 0.62:
				var nh := Vector3(n.x, 0.0, n.z)
				if nh.length_squared() > 1e-6:
					_wall_normals_buf.append(nh.normalized())
		if not _wall_normals_buf.is_empty():
			hit_wall = true
			# Project pre-slide input velocity (NOT bounced depenetration output!) onto wall tangents
			var proj_h := step_in_h
			for _pass in range(2):
				for nh in _wall_normals_buf:
					var vn := proj_h.dot(nh)
					if vn < 0.0:
						proj_h -= nh * vn
			# Kill corner reversals / kick-back opposite to player input or pre-slide motion
			if wish_h.length_squared() > 1e-4 and proj_h.dot(wish_h) <= 0.0:
				proj_h = Vector3.ZERO
			elif step_in_h.length_squared() > 1e-4 and proj_h.dot(step_in_h) < 0.0:
				proj_h = Vector3.ZERO
			var max_proj := minf(step_in_h.length(), maxf(prev_h_spd, wish_h.length()) + 0.01)
			if proj_h.length() > max_proj:
				proj_h = proj_h.normalized() * max_proj
			true_vel.x = proj_h.x
			true_vel.z = proj_h.z
			if player.is_on_floor() and out_vel.y < 0.0:
				true_vel.y = 0.0
			elif step_was_floor and not just_jumped and out_vel.y > 0.0 and not player.is_on_floor():
				true_vel.y = 0.0
			else:
				true_vel.y = out_vel.y
		else:
			true_vel = out_vel
			if player.is_on_floor() and true_vel.y < 0.0:
				true_vel.y = 0.0
	if hit_wall:
		var post_h := Vector2(true_vel.x, true_vel.z)
		var max_allowed_h := maxf(prev_h_spd, Vector2(wish.x, wish.z).length()) + 0.01
		if post_h.length() > max_allowed_h:
			post_h = post_h.normalized() * max_allowed_h
			true_vel.x = post_h.x
			true_vel.z = post_h.y
	player.velocity = true_vel

	# Detect floor surface for surface-aware footsteps
	if player.is_on_floor():
		var col_obj := player.get_last_slide_collision()
		if col_obj:
			var collider := col_obj.get_collider()
			if collider and collider.has_meta("surface"):
				current_surface = str(collider.get_meta("surface"))

	# Water rescue (never teleport a player standing on valid walk decks / canal steps / balcony stairs)
	var submerged := player.position.y < water_y - 0.18
	var off_floor_in_water := (not player.is_on_floor()) and player.position.y < water_y + 0.04
	if (submerged or off_floor_in_water) and not in_boat and not is_seated:
		_rescue_from_water()

	var h_speed := Vector2(player.velocity.x, player.velocity.z).length()
	if h_speed > 0.2:
		bob_time += dt * (7.5 if sprinting else (4.1 if is_crouching else 5.2))
		var step_phase := int(floor(bob_time / PI))
		if step_phase != last_step_phase:
			last_step_phase = step_phase
			if h_speed > 0.4 and player.is_on_floor():
				var s_vol := 0.36 if is_crouching else (0.72 if sprinting else 0.56)
				_play_sfx("step_" + current_surface, s_vol, randf_range(0.94, 1.07))

	_update_player_camera(h_speed, dt, sprinting)


func _sweep_camera_pos(pivot: Vector3, desired: Vector3, min_dist: float = 0.12) -> Vector3:
	var motion := desired - pivot
	var dist := motion.length()
	if dist < 0.001 or not is_inside_tree() or cam_sweep_sphere == null:
		return desired
	var dir_n := motion / dist
	_shape_query.shape = cam_sweep_sphere
	_shape_query.collision_mask = 1  # solid architecture/doors/railings only, never invisible layer-8 triggers
	_shape_query.margin = CAM_SPHERE_MARGIN
	_shape_query.transform = Transform3D(Basis.IDENTITY, pivot)
	_shape_query.motion = motion
	if player:
		_shape_query.exclude = [player.get_rid()]
	var res := get_world_3d().direct_space_state.cast_motion(_shape_query)
	if res.size() >= 2:
		var safe_frac := clampf(float(res[0]), 0.0, 1.0)
		if safe_frac < 0.999:
			var hit_dist := clampf(safe_frac * dist - CAM_SPHERE_MARGIN, min_dist, dist)
			return pivot + dir_n * hit_dist
	return desired


func _update_player_camera(h_speed: float, delta: float, sprinting: bool = false) -> void:
	var target_eye := CROUCH_EYE_Y if is_crouching else STAND_EYE_Y
	eye_y_cur = lerpf(eye_y_cur, target_eye, 1.0 if delta <= 0.0 else minf(1.0, delta * 11.0))

	if view_mode == ViewMode.FIRST_PERSON:
		camera.near = 0.05
		var bob_y := sin(bob_time) * (0.018 if is_crouching else 0.028) if (h_speed > 0.2 and player.is_on_floor()) else 0.0
		camera.global_position = player.global_position + Vector3(0.0, eye_y_cur + bob_y, 0.0)
		camera.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
		var target_fov := 68.0 if (sprinting and h_speed > 4.6) else 62.0
		camera.fov = target_fov if delta <= 0.0 else lerpf(camera.fov, target_fov, minf(1.0, delta * 8.0))
	else:
		camera.near = 0.12
		player_visual.rotation.y = cam_yaw
		var crouch_sy := 0.72 if is_crouching else 1.0
		player_visual.scale.y = crouch_sy if delta <= 0.0 else lerpf(player_visual.scale.y, crouch_sy, minf(1.0, delta * 10.0))
		player_visual.position.y = absf(sin(bob_time)) * 0.042 if h_speed > 0.2 else 0.0

		# Animate Huizhou traveler arms, legs, tassel, and swinging paper lantern
		var swing := sin(bob_time) * clampf(h_speed / 4.2, 0.0, 1.1)
		if avatar_leg_l:
			avatar_leg_l.rotation.x = swing * 0.44
		if avatar_leg_r:
			avatar_leg_r.rotation.x = -swing * 0.44
		if avatar_arm_l:
			avatar_arm_l.rotation.x = -swing * 0.34
		if avatar_arm_r:
			avatar_arm_r.rotation.x = swing * 0.14
		if avatar_tassel:
			avatar_tassel.rotation.z = sin(elapsed_time * 2.2) * 0.06 + swing * 0.16
		if avatar_lantern_pivot:
			avatar_lantern_pivot.rotation.z = sin(elapsed_time * 2.0) * 0.07 + swing * 0.10
			avatar_lantern_pivot.rotation.x = cos(elapsed_time * 1.6) * 0.05 + clampf(h_speed * 0.04, 0.0, 0.18)

		var pivot := player.global_position + Vector3(0.0, 1.10 if is_crouching else 1.45, 0.0)
		var cp := cos(clampf(cam_pitch, -0.85, 0.35))
		var back := Vector3(sin(cam_yaw) * cp, -sin(clampf(cam_pitch, -0.85, 0.35)), cos(cam_yaw) * cp)
		var desired := pivot + back * third_person_dist
		camera.global_position = _sweep_camera_pos(pivot, desired, 0.12)
		camera.look_at(pivot, Vector3.UP)
		var target_fov := 64.0 if (sprinting and h_speed > 4.6) else 58.0
		camera.fov = target_fov if delta <= 0.0 else lerpf(camera.fov, target_fov, minf(1.0, delta * 8.0))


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
			camera.reset_physics_interpolation()
			night_factor = float(shot["night"])
			target_night = night_factor
			_apply_lighting_state(true)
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
