#!/usr/bin/env python3
"""
Deterministic boundary, security, and regression tests for PCTG v4.1.
Covers:
  1. --verify-shots= path traversal rejection ('..' before simplify_path())
  2. High -> Low -> High -> Low quality tier toggle idempotence
  3. 3P swept-sphere (SphereShape3D r=0.24) camera collision near east_shops (x=9.40),
     canal stone railing (canal_rail_e_3), courtyard wall, and arch bridge
  4. Tour-to-1P CapsuleShape3D overlap, canal/pond/high-elev fallback, pier stay & 2F balcony stay
  5. Multi-touch (index=0 TouchJoystick drag-outside + index=1 look drag) release order
  6. v4.0 Crouch capsule resize (1.68 <-> 1.06) via hud_toggle_crouch()
  7. v4.0 Fast travel safety across all 7 meta["zones"] (<=0.5m landing + no wall overlap + caption sync)
  8. v4.0 High-speed sprint anti-tunneling probe (SPRINT_SPEED 6.8 m/s, laggy delta=0.05s, 25 ticks
     into closed Door_Teahouse_L, Door_Courtyard_L, Door_SweetShop, and canal_rail_e_3)
  9. v4.0 AnimatableBody3D Door_Teahouse_L swing-through safety probe (open & close while standing
     in doorway edge/threshold: zero sideways kick/teleport, walk through when open, pending_solid lock)
  10. v3.0/v3.1/v4.0 Hinged door collider open/walk-through (Door_Teahouse_L/R + Door_SweetShop alcove & WalkDeck_wood)
  11. v4.0 Solid props anti-clipping probe (100% of 27 meta["solid_props"] block >=1 horizontal ray)
  12. v4.0 Perimeter rails/void leak probe (updated x=9.25 east rails) & walkable WalkDeck_* coverage
  13. v4.0 2F Courtyard Balcony walkability probe (deck/landing/ramp WalkDeck_wood y~3.05m + fast travel zone 7)
  14. v3.0 Arch bridge elevation walk via physics move_and_slide (peak y > 0.45, not flat y=0)
  15. v3.1 Canal stone steps no-teleport probe (canal_step_0..4, 6 physics frames each)
  16. v4.1 Real continuous walk-loop probe (bridge_flat, bridge_arch, sprint up court_stairs_ramp
      onto 2F balcony y>2.95m, through Door_Courtyard, Door_SweetShop, and unbroken Door_Teahouse ->
      pond_boardwalk -> boat_pier walk; asserts zero jump/snag/penetration/teleport)
  17. v4.1 TouchSlider raw touch drag probe across android/windows/linux HUDs
      (sheet_time_sl / insp_time_sl / pop_time_sl) with pointing/emulate_mouse_from_touch=false
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GODOT_DIR = REPO_ROOT / "godot_project"

CHALLENGE_GD = r'''extends SceneTree

var _frames := 0
var _main: Node = null
var _stage := 0
var _sprint_cases: Array = []
var _sprint_idx := 0
var _sprint_ticks := 0
var _swing_sub := 0
var _swing_ticks := 0
var _swing_anchor := Vector3.ZERO
var _swing_max_disp := 0.0
var _swing_max_hdisp := 0.0
var _door_wait := 0
var _door_done_ticks := 0
var _balcony_settle := 0
var _balcony_target := Vector3.ZERO
var _bridge_ticks := 0
var _bridge_peak_y := -99.0
var _bridge_min_y := 99.0
var _step_decks: Array = []
var _step_idx := 0
var _step_wait := 0
var _step_start := Vector3.ZERO
var _step_top_y := 0.0
var _step4_y := 0.0
var _solid_props_checked := 0
var _sprint_peak_spd := 0.0
var _walk_routes: Array = []
var _walk_idx := 0
var _walk_wp_idx := 0
var _walk_ticks := 0
var _walk_stall := 0
var _walk_prev_pos := Vector3.ZERO
var _walk_peak_y := -99.0
var _walk_max_hstep := 0.0
var _walk_max_dy := 0.0
var _walk_door_wait := 0
var _walk_door_done := 0
var _failures: Array[String] = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("REGRESSION_FAIL: " + msg)

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		push_error("REGRESSION_FAIL: cannot load res://scenes/main.tscn")
		quit(2)
		return
	_main = packed.instantiate()
	root.add_child(_main)

func _snapshot_quality() -> Dictionary:
	var sun: DirectionalLight3D = _main.get("sun_light")
	var wenv: WorldEnvironment = _main.get("world_env")
	var ff: GPUParticles3D = _main.get("fireflies")
	var pt: GPUParticles3D = _main.get("petals")
	var rvp: SubViewport = _main.get("refl_vp")
	var wms: Array = _main.get("water_mats")
	var wl: Array = _main.get("warm_lights")
	var wl_vis: Array = []
	for item in wl:
		wl_vis.append((item["node"] as OmniLight3D).visible)
	return {
		"high_quality": bool(_main.get("high_quality")),
		"shadow_enabled": sun.shadow_enabled,
		"warm_lights_vis": wl_vis,
		"glow_enabled": wenv.environment.glow_enabled,
		"fireflies_visible": ff.visible,
		"petals_visible": pt.visible,
		"msaa_3d": root.msaa_3d,
		"refl_update_mode": rvp.render_target_update_mode,
		"use_planar": float(wms[0].get_shader_parameter("use_planar")) if wms.size() > 0 else -1.0,
	}

func _find_door(door_name: String) -> Dictionary:
	var doors_arr: Array = _main.get("doors")
	for d in doors_arr:
		if str(d.get("name", "")) == door_name:
			return d
	return {}

func _ray_wall(from_p: Vector3, to_p: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.collision_mask = 1
	if not exclude.is_empty():
		q.exclude = exclude
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func _start_sprint_case(idx: int) -> void:
	var sc: Dictionary = _sprint_cases[idx]
	var player: CharacterBody3D = _main.get("player")
	_main.call("_set_view_mode", 0)
	_main.set("world_map_open", false)
	_main.set("reader_open", false)
	_main.set("is_crouching", false)
	_main.set("in_boat", false)
	_main.set("is_seated", false)
	_main.set("touch_sprint_active", true)
	_main.set("cam_yaw", float(sc["yaw"]))
	_main.set("cam_pitch", 0.0)
	_main.set("joy_vec", Vector2(0.0, -1.0))
	player.velocity = Vector3.ZERO
	player.global_position = sc["start"] as Vector3
	_sprint_ticks = 0

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false

	if _stage == 0:
		# 0. v4.1 Engine setting invariants
		_check(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)) == false, "pointing/emulate_mouse_from_touch must stay false")
		_check(bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false)) == true, "physics/common/physics_interpolation must be true in v4.1")

		# 1. --verify-shots=.. rejection
		var vdir: String = str(_main.get("verify_dir"))
		_check(vdir == "", "verify_dir must remain empty for '..' arg, got: %s" % vdir)

		# 2. High -> Low -> High -> Low toggle idempotence
		# Move to canal view (preset 3) because v4.1 rightly gates refl_vp inside Persimmon Courtyard (preset 0).
		_main.call("apply_preset", 3, true)
		var h0 := _snapshot_quality()
		_check(h0["high_quality"] == true and h0["shadow_enabled"] == true, "initial tier must be High")
		_check(h0["glow_enabled"] == true and h0["fireflies_visible"] == true and h0["petals_visible"] == true, "High effects must be enabled")
		_check(h0["msaa_3d"] == Viewport.MSAA_2X, "High MSAA must be MSAA_2X")
		_check(h0["refl_update_mode"] == SubViewport.UPDATE_ONCE, "High refl_vp must be UPDATE_ONCE")
		_check(h0["warm_lights_vis"].size() > 0 and not h0["warm_lights_vis"].has(false), "High warm_lights must be visible")

		_main.call("_toggle_quality")
		var l1 := _snapshot_quality()
		_check(l1["high_quality"] == false and l1["shadow_enabled"] == false, "Low tier must disable shadows")
		_check(l1["glow_enabled"] == false and l1["fireflies_visible"] == false and l1["petals_visible"] == false, "Low tier must disable glow/particles")
		_check(l1["msaa_3d"] == Viewport.MSAA_DISABLED, "Low tier must disable MSAA")
		_check(l1["refl_update_mode"] == SubViewport.UPDATE_DISABLED, "Low tier must disable refl_vp")
		_check(absf(l1["use_planar"]) < 0.01, "Low tier must set use_planar=0")
		_check(not l1["warm_lights_vis"].has(true), "Low tier must hide warm_lights")

		_main.call("_toggle_quality")
		var h1 := _snapshot_quality()
		_check(h1 == h0, "High->Low->High state mismatch")

		_main.call("_toggle_quality")
		var l2 := _snapshot_quality()
		_check(l2 == l1, "High->Low->High->Low state mismatch")

		_main.call("_toggle_quality")

		# 3. 3P swept-sphere (SphereShape3D r=0.24) camera collision checks
		_main.call("_set_view_mode", 1)
		var player: CharacterBody3D = _main.get("player")
		var cam: Camera3D = _main.get("camera")
		_main.set("joy_vec", Vector2.ZERO)
		_main.set("touch_sprint_active", false)
		player.velocity = Vector3.ZERO

		# v4.0 east_shops colliding face moved to x=9.40 (arcade columns at x=7.40)
		player.global_position = Vector3(8.6, 0.05, 0.0)
		_main.set("cam_yaw", PI * 0.5)
		_main.set("cam_pitch", 0.0)
		_main.call("_update_player_movement", 0.016)
		var dist_shop := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.45, 0.0))
		_check(dist_shop < 1.0 and cam.global_position.x < 9.40, "3P east_shops swept-sphere clipped: %s (dist=%.3f)" % [str(cam.global_position), dist_shop])

		# v4.0 canal_rail_e_3 is a visible 0.80m carved stone railing (east face x=2.13, no invisible 1.4m wall);
		# crouch brings pivot down to y=1.15 so SphereShape3D(r=0.24) sweeps directly against the 0.80m stone rail.
		_main.set("is_crouching", true)
		player.global_position = Vector3(2.60, 0.05, 5.0)
		player.velocity = Vector3.ZERO
		_main.set("cam_yaw", -PI * 0.5)
		_main.set("cam_pitch", 0.35)
		_main.call("_update_player_movement", 0.016)
		var dist_canal := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.10, 0.0))
		_check(dist_canal < 1.0 and cam.global_position.x > 2.10, "3P canal stone rail swept-sphere clipped: %s (dist=%.3f)" % [str(cam.global_position), dist_canal])
		_main.set("is_crouching", false)

		player.global_position = Vector3(-9.4, 0.05, 4.95)
		player.velocity = Vector3.ZERO
		_main.set("cam_yaw", PI)
		_main.set("cam_pitch", 0.0)
		_main.call("_update_player_movement", 0.016)
		var dist_court := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.45, 0.0))
		_check(dist_court < 1.0 and cam.global_position.z > 4.45, "3P courtyard wall swept-sphere clipped: %s (dist=%.3f)" % [str(cam.global_position), dist_court])

		player.global_position = Vector3(0.0, 0.25, -15.8)
		player.velocity = Vector3.ZERO
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch", 0.35)
		_main.call("_update_player_movement", 0.016)
		_check(cam.global_position.y >= 0.20, "3P arch bridge swept-sphere clipped below deck: %s" % str(cam.global_position))

		# 4. Tour-to-1P overlap & exclusion checks
		var sp_arr: Array = _main.get("meta").get("spawn_1p", [4.4, 0.05, 18.0])
		var sp_vec := Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2]))
		for bad_pos in [
			Vector3(3.2, 1.5, -21.0),   # inside teahouse_counter (tests CapsuleShape3D intersect_shape)
			Vector3(-11.8, 1.5, 4.1),   # inside court_north
			Vector3(-1.5, 2.0, 0.0),    # over canal
			Vector3(-6.0, 2.2, -32.0),  # over lotus pond
			Vector3(-6.4, 4.55, 16.0),  # high elevation (no deck beneath)
		]:
			_main.call("_set_view_mode", 2)
			cam.global_position = bad_pos
			_main.call("_set_view_mode", 0)
			_check(player.global_position.distance_to(sp_vec) < 0.05, "Tour-to-1P failed fallback from %s -> %s" % [str(bad_pos), str(player.global_position)])

		_main.call("_set_view_mode", 2)
		cam.global_position = Vector3(5.0, 1.8, 5.0)
		_main.call("_set_view_mode", 0)
		_check(absf(player.global_position.x - 5.0) < 0.05 and absf(player.global_position.z - 5.0) < 0.05, "Tour-to-1P rejected safe street pos")

		# 4b. v3.1/v4.0 Tour-to-1P from boat pier keeps viewer on the pier
		_main.call("_set_view_mode", 2)
		cam.global_position = Vector3(-2.8, 1.6, -27.2)
		_main.call("_set_view_mode", 0)
		_check(absf(player.global_position.x - (-2.8)) < 0.05 and absf(player.global_position.z - (-27.2)) < 0.05, "Tour-to-1P dumped pier viewer from (-2.8,1.6,-27.2) -> %s" % str(player.global_position))
		_check(player.global_position.y >= 0.0 and player.global_position.y <= 0.25, "Tour-to-1P pier landing y out of range: %.3f" % player.global_position.y)

		# 4c. v4.0 Tour-to-1P above 2F courtyard balcony keeps viewer on the balcony deck (~3.05m)
		_main.call("_set_view_mode", 2)
		cam.global_position = Vector3(-15.0, 4.5, 7.6)
		_main.call("_set_view_mode", 0)
		_check(absf(player.global_position.x - (-15.0)) < 0.05 and absf(player.global_position.z - 7.6) < 0.05, "Tour-to-1P dumped 2F balcony viewer -> %s" % str(player.global_position))
		_check(player.global_position.y >= 3.00 and player.global_position.y <= 3.25, "Tour-to-1P 2F balcony landing y out of range: %.3f" % player.global_position.y)

		# 5. Multi-touch TouchJoystick (index=0) + Main look drag (index=1)
		var joy: Control = _main.get("joystick")
		var t0_down := InputEventScreenTouch.new()
		t0_down.index = 0
		t0_down.pressed = true
		t0_down.position = joy.size * 0.5 + Vector2(24.0, 0.0)
		joy.call("_gui_input", t0_down)

		var t0_drag := InputEventScreenDrag.new()
		t0_drag.index = 0
		t0_drag.position = Vector2(900.0, -200.0)
		joy.call("_input", t0_drag)
		_check(joy.get("output").length() > 0.95, "TouchJoystick drag outside failed")

		var t1_down := InputEventScreenTouch.new()
		t1_down.index = 1
		t1_down.pressed = true
		t1_down.position = Vector2(600.0, 250.0)
		_main.call("_unhandled_input", t1_down)

		var yaw_before := float(_main.get("cam_yaw"))
		var t1_drag := InputEventScreenDrag.new()
		t1_drag.index = 1
		t1_drag.position = Vector2(640.0, 250.0)
		t1_drag.relative = Vector2(40.0, 0.0)
		joy.call("_input", t1_drag)
		joy.call("_gui_input", t1_drag)
		_main.call("_unhandled_input", t1_drag)
		_check(absf(float(_main.get("cam_yaw")) - yaw_before) > 0.1, "index=1 look drag failed during index=0 joystick hold")

		var t0_up := InputEventScreenTouch.new()
		t0_up.index = 0
		t0_up.pressed = false
		t0_up.position = Vector2(900.0, -200.0)
		joy.call("_input", t0_up)
		_main.call("_input", t0_up)
		_check(joy.get("output") == Vector2.ZERO and _main.get("joy_vec") == Vector2.ZERO, "index=0 release left stuck joystick")
		_check(int(_main.get("drag_touch_idx")) == 1, "index=0 release cleared index=1 look")

		var t1_up := InputEventScreenTouch.new()
		t1_up.index = 1
		t1_up.pressed = false
		t1_up.position = Vector2(100.0, 450.0)
		joy.call("_input", t1_up)
		_main.call("_input", t1_up)
		_check(int(_main.get("drag_touch_idx")) == -1, "index=1 release left stuck drag_touch_idx")

		# 6. v4.0 Crouch capsule resize (1.68 <-> 1.06, radius=0.42)
		_main.call("hud_fast_travel", 0)
		var cap: CapsuleShape3D = _main.get("player_cap") as CapsuleShape3D
		_check(cap != null, "player_cap must exist")
		if cap != null:
			_check(absf(cap.radius - 0.42) < 0.02, "player_cap radius mismatch (expected 0.42): %.3f" % cap.radius)
			_check(absf(cap.height - 1.68) < 0.05, "initial standing capsule height mismatch: %.3f" % cap.height)
			_main.call("hud_toggle_crouch")
			_check(bool(_main.get("is_crouching")) == true, "hud_toggle_crouch failed to enter crouch")
			_check(absf(cap.height - 1.06) < 0.05, "crouch capsule height mismatch: %.3f" % cap.height)
			_main.call("hud_toggle_crouch")
			_check(bool(_main.get("is_crouching")) == false, "hud_toggle_crouch failed to restore stand")
			_check(absf(cap.height - 1.68) < 0.05, "restored capsule height mismatch: %.3f" % cap.height)

		# 7. v4.0 Fast travel safety for every zone in meta["zones"] (7 zones incl. Lầu Sân Hồng)
		var zones_arr: Array = _main.get("meta").get("zones", [])
		_check(zones_arr.size() >= 7, "expected >=7 fast-travel zones, got %d" % zones_arr.size())
		var pcol: CollisionShape3D = _main.get("player_col") as CollisionShape3D
		var space := root.get_world_3d().direct_space_state
		for zidx in range(zones_arr.size()):
			var z: Dictionary = zones_arr[zidx]
			var zp: Array = z.get("pos", [])
			_check(zp.size() == 3, "zone[%d] missing 3D pos" % zidx)
			if zp.size() != 3:
				continue
			var target := Vector3(float(zp[0]), maxf(float(zp[1]), 0.02), float(zp[2]))
			_main.call("hud_fast_travel", zidx)
			_check(not bool(_main.get("in_boat")) and not bool(_main.get("is_seated")), "zone[%d] left boat/seat active" % zidx)
			if pcol != null:
				_check(not pcol.disabled, "zone[%d] left player_col disabled" % zidx)
			var land_dist := player.position.distance_to(target)
			_check(land_dist <= 0.5, "zone[%d] (%s) landed %.3fm from target %s -> %s" % [zidx, str(z.get("id", "")), land_dist, str(target), str(player.position)])
			var qcap := CapsuleShape3D.new()
			qcap.radius = 0.42
			qcap.height = 1.68
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = qcap
			sq.collision_mask = 1
			sq.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 0.96, 0.0))
			sq.exclude = [player.get_rid()]
			var hits := space.intersect_shape(sq, 1)
			_check(hits.is_empty(), "zone[%d] (%s) overlaps wall collider at %s" % [zidx, str(z.get("id", "")), str(player.global_position)])
			var z_name := str(z.get("name", ""))
			var z_short := str(z.get("short", ""))
			if z_name != "":
				_check(str(_main.get("current_preset_name")) == z_name, "zone[%d] preset_name out of sync: expected '%s', got '%s'" % [zidx, z_name, str(_main.get("current_preset_name"))])
			if z_short != "":
				_check(str(_main.get("current_caption")).find(z_short) != -1, "zone[%d] caption out of sync: expected '%s' in '%s'" % [zidx, z_short, str(_main.get("current_caption"))])

		# 8. Prepare v4.0 High-speed sprint anti-tunneling probe (SPRINT_SPEED 6.8 m/s, laggy delta=0.05s)
		# Run while ALL 6 doors are still closed. Disable _main physics process so ONLY our delta=0.05s calls drive player.
		var all_doors: Array = _main.get("doors")
		_check(all_doors.size() == 6, "expected 6 hinged doors, got %d" % all_doors.size())
		for d_v in all_doors:
			var dd: Dictionary = d_v
			_check(dd.get("body") is AnimatableBody3D, "door '%s' must be AnimatableBody3D in v4.0" % str(dd.get("name", "?")))

		_sprint_cases = [
			{"name": "Door_Teahouse_L", "start": Vector3(0.20, 0.05, -18.85), "yaw": 0.0, "axis": "z", "op": ">", "limit": -19.75},
			{"name": "Door_Courtyard_L", "start": Vector3(-3.00, 0.05, 9.08), "yaw": PI * 0.5, "axis": "x", "op": ">", "limit": -4.37},
			{"name": "Door_SweetShop", "start": Vector3(-3.20, 0.05, 3.67), "yaw": PI * 0.5, "axis": "x", "op": ">", "limit": -4.63},
			{"name": "canal_rail_e_3", "start": Vector3(3.80, 0.05, 11.00), "yaw": PI * 0.5, "axis": "x", "op": ">", "limit": 2.02},
		]
		_sprint_idx = 0
		_sprint_peak_spd = 0.0
		_main.set_physics_process(false)
		_start_sprint_case(0)
		_stage = 1
		return false

	if _stage == 1:
		# 8b. Step 25 laggy frames (delta=0.05s) at SPRINT_SPEED (6.8 m/s) into each closed barrier
		var player: CharacterBody3D = _main.get("player")
		var sc: Dictionary = _sprint_cases[_sprint_idx]
		var cname := str(sc["name"])
		var yaw := float(sc["yaw"])
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		_main.call("_update_player_movement", 0.05)
		_sprint_ticks += 1

		var h_vel := Vector3(player.velocity.x, 0.0, player.velocity.z)
		var h_spd := h_vel.length()
		_sprint_peak_spd = maxf(_sprint_peak_spd, h_spd)
		_check(h_spd <= 7.0, "sprint anti-tunnel '%s' tick %d velocity spike: %.3f m/s" % [cname, _sprint_ticks, h_spd])
		var bounce_spd := h_vel.dot(-fwd)
		_check(bounce_spd <= 0.15, "sprint anti-tunnel '%s' tick %d kick-back bounce: %.3f m/s" % [cname, _sprint_ticks, bounce_spd])
		var coord := player.global_position.z if str(sc["axis"]) == "z" else player.global_position.x
		var lim := float(sc["limit"])
		_check(coord > lim, "sprint anti-tunnel '%s' tick %d TUNNELED: %s=%.3f <= %.3f (pos=%s)" % [cname, _sprint_ticks, str(sc["axis"]), coord, lim, str(player.global_position)])
		_check(player.global_position.y >= -0.25 and player.global_position.y <= 0.65, "sprint anti-tunnel '%s' tick %d popped vertically: y=%.3f" % [cname, _sprint_ticks, player.global_position.y])

		if _sprint_ticks < 25:
			return false

		_sprint_idx += 1
		if _sprint_idx < _sprint_cases.size():
			_start_sprint_case(_sprint_idx)
			return false

		# Restore normal _main physics processing and prepare Stage 2 (Door swing-through safety probe)
		_main.set("touch_sprint_active", false)
		_main.set("joy_vec", Vector2.ZERO)
		player.velocity = Vector3.ZERO
		_main.set_physics_process(true)
		_main.call("_set_view_mode", 0)
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch", 0.0)
		_swing_anchor = Vector3(0.15, 0.05, -19.22)
		player.global_position = _swing_anchor
		_swing_max_disp = 0.0
		_swing_max_hdisp = 0.0
		_swing_ticks = 0
		_swing_sub = 0
		_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_L")), "swing probe: failed to open Door_Teahouse_L")
		_stage = 2
		return false

	if _stage == 2:
		# 9. v4.0 Door_Teahouse_L swing-through safety probe
		var player: CharacterBody3D = _main.get("player")
		var dl := _find_door("Door_Teahouse_L")
		var dbody: AnimatableBody3D = dl.get("body", null) as AnimatableBody3D
		var tw_l: Tween = dl.get("tween", null) as Tween
		var busy := tw_l != null and tw_l.is_valid() and tw_l.is_running()
		_swing_ticks += 1

		if _swing_sub == 0:
			# Open Door_Teahouse_L while standing right at doorway edge; must NOT kick/teleport
			var d := player.global_position.distance_to(_swing_anchor)
			var hd := Vector2(player.global_position.x - _swing_anchor.x, player.global_position.z - _swing_anchor.z).length()
			_swing_max_disp = maxf(_swing_max_disp, d)
			_swing_max_hdisp = maxf(_swing_max_hdisp, hd)
			if busy or _swing_ticks < 6:
				if _swing_ticks < 120:
					return false
			_check(not busy, "swing probe: open tween did not finish")
			_check(_swing_max_disp < 0.15 and _swing_max_hdisp < 0.08, "swing probe: opening Door_Teahouse_L kicked/displaced player (disp=%.3f, hdisp=%.3f)" % [_swing_max_disp, _swing_max_hdisp])
			# Now walk freely straight through open Door_Teahouse_L into the teahouse
			_main.set("cam_yaw", 0.0)
			_main.set("cam_pitch", 0.0)
			_main.set("joy_vec", Vector2(0.0, -1.0))
			_swing_ticks = 0
			_swing_sub = 1
			return false

		if _swing_sub == 1:
			if player.global_position.z > -20.5 and _swing_ticks < 120:
				return false
			_main.set("joy_vec", Vector2.ZERO)
			player.velocity = Vector3.ZERO
			_check(player.global_position.z <= -20.5, "swing probe: could not walk freely through open Door_Teahouse_L (z=%.3f, ticks=%d)" % [player.global_position.z, _swing_ticks])
			# Now stand directly on the closing doorway threshold & close Door_Teahouse_L
			_swing_anchor = Vector3(0.15, 0.05, -19.75)
			player.global_position = _swing_anchor
			player.velocity = Vector3.ZERO
			_swing_max_disp = 0.0
			_swing_max_hdisp = 0.0
			_swing_ticks = 0
			_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_L")), "swing probe: failed to close Door_Teahouse_L")
			_swing_sub = 2
			return false

		if _swing_sub == 2:
			var d2 := player.global_position.distance_to(_swing_anchor)
			var hd2 := Vector2(player.global_position.x - _swing_anchor.x, player.global_position.z - _swing_anchor.z).length()
			_swing_max_disp = maxf(_swing_max_disp, d2)
			_swing_max_hdisp = maxf(_swing_max_hdisp, hd2)
			if busy or _swing_ticks < 32:
				if _swing_ticks < 120:
					return false
			_check(not busy, "swing probe: close tween did not finish")
			_check(_swing_max_disp < 0.15 and _swing_max_hdisp < 0.08, "swing probe: closing Door_Teahouse_L kicked/displaced player (disp=%.3f, hdisp=%.3f)" % [_swing_max_disp, _swing_max_hdisp])
			_check(bool(dl.get("pending_solid", false)), "swing probe: Door_Teahouse_L must hold pending_solid while player overlaps threshold")
			_check(dbody != null and dbody.collision_layer == 8, "swing probe: Door_Teahouse_L must remain non-solid (layer=8) while player overlaps threshold, got %s" % str(dbody.collision_layer if dbody else -1))
			# Step out of the doorway and confirm door automatically re-solidifies to layer 1|8
			player.global_position = Vector3(0.15, 0.05, -18.85)
			player.velocity = Vector3.ZERO
			_swing_ticks = 0
			_swing_sub = 3
			return false

		if _swing_sub == 3:
			if _swing_ticks < 4:
				return false
			_check(not bool(dl.get("pending_solid", false)), "swing probe: Door_Teahouse_L failed to clear pending_solid after player exited threshold")
			_check(dbody != null and dbody.collision_layer == (1 | 8), "swing probe: Door_Teahouse_L failed to restore layer 1|8 after player exited threshold, got %s" % str(dbody.collision_layer if dbody else -1))

			# 10a. v3.0/v3.1/v4.0 Hinged door closed raycast blocks + toggle open (Teahouse L/R + SweetShop)
			var dr := _find_door("Door_Teahouse_R")
			var ds := _find_door("Door_SweetShop")
			_check(not dl.is_empty() and not dr.is_empty(), "missing Door_Teahouse_L or Door_Teahouse_R in main.doors")
			_check(not ds.is_empty(), "missing Door_SweetShop in main.doors")
			if not dl.is_empty() and not dr.is_empty():
				var hit_l := _ray_wall(Vector3(0.35, 1.2, -18.6), Vector3(0.35, 1.2, -22.6))
				var hit_r := _ray_wall(Vector3(1.25, 1.2, -18.6), Vector3(1.25, 1.2, -22.6))
				_check(not hit_l.is_empty() and hit_l.get("collider") == dl.get("body"), "closed Door_Teahouse_L failed to block raycast: %s" % str(hit_l))
				_check(not hit_r.is_empty() and hit_r.get("collider") == dr.get("body"), "closed Door_Teahouse_R failed to block raycast: %s" % str(hit_r))
				_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_L")), "failed to toggle Door_Teahouse_L")
				_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_R")), "failed to toggle Door_Teahouse_R")
			if not ds.is_empty():
				var hit_s := _ray_wall(Vector3(-3.6, 1.2, 3.77), Vector3(-6.1, 1.2, 3.77))
				_check(not hit_s.is_empty() and hit_s.get("collider") == ds.get("body"), "closed Door_SweetShop failed to block raycast: %s" % str(hit_s))
				_check(bool(_main.call("_toggle_door_by_name", "Door_SweetShop")), "failed to toggle Door_SweetShop")

			_door_wait = 0
			_door_done_ticks = 0
			_stage = 3
			return false

	if _stage == 3:
		# 10b. Wait for door open tween (~0.38s) + physics server transform sync
		_door_wait += 1
		var dl := _find_door("Door_Teahouse_L")
		var dr := _find_door("Door_Teahouse_R")
		var ds := _find_door("Door_SweetShop")
		var tw_l: Tween = dl.get("tween", null) as Tween
		var tw_r: Tween = dr.get("tween", null) as Tween
		var tw_s: Tween = ds.get("tween", null) as Tween
		var busy := (tw_l != null and tw_l.is_valid() and tw_l.is_running()) or (tw_r != null and tw_r.is_valid() and tw_r.is_running()) or (tw_s != null and tw_s.is_valid() and tw_s.is_running())
		if not busy:
			_door_done_ticks += 1
		if _door_done_ticks < 3 and _door_wait < 140:
			return false
		_check(not busy, "door open tween did not finish within 140 physics ticks")
		var open_l := _ray_wall(Vector3(0.35, 1.2, -18.6), Vector3(0.35, 1.2, -22.6))
		var open_c := _ray_wall(Vector3(0.80, 1.2, -18.6), Vector3(0.80, 1.2, -22.6))
		var open_r := _ray_wall(Vector3(1.25, 1.2, -18.6), Vector3(1.25, 1.2, -22.6))
		_check(open_l.is_empty(), "open Door_Teahouse_L still blocked raycast at x=0.35: %s" % str(open_l))
		_check(open_c.is_empty(), "open teahouse doorway blocked raycast at x=0.80: %s" % str(open_c))
		_check(open_r.is_empty(), "open Door_Teahouse_R still blocked raycast at x=1.25: %s" % str(open_r))

		# 10c. v3.1/v4.0 Door_SweetShop real spacious entry + alcove WalkDeck_wood floor probe
		var player: CharacterBody3D = _main.get("player")
		var p_excl: Array[RID] = [player.get_rid()]
		var sweet_entry := _ray_wall(Vector3(-3.6, 1.2, 3.77), Vector3(-6.1, 1.2, 3.77), p_excl)
		_check(sweet_entry.is_empty(), "open Door_SweetShop blocked ray (-3.6,1.2,3.77)->(-6.1,1.2,3.77): %s" % str(sweet_entry))
		var sweet_floor := _ray_wall(Vector3(-5.6, 1.0, 3.80), Vector3(-5.6, -0.5, 3.80), p_excl)
		var sweet_col: Node = sweet_floor.get("collider", null) as Node
		_check(not sweet_floor.is_empty() and sweet_col != null and sweet_col.name.begins_with("WalkDeck_wood"), "SweetShop alcove downward ray at (-5.6,1.0,3.80) did not hit WalkDeck_wood: %s" % str(sweet_floor))

		# 11. v4.0 Solid props anti-clipping probe (all meta["solid_props"] block >=1 of 4 rays)
		var meta_dict: Dictionary = _main.get("meta")
		var solid_props: Array = meta_dict.get("solid_props", [])
		_check(solid_props.size() >= 25, "expected >=25 meta[solid_props] in v4.0, got %d" % solid_props.size())
		_solid_props_checked = solid_props.size()
		var dirs: Array[Vector3] = [
			Vector3(1.0, 0.0, 0.0),
			Vector3(-1.0, 0.0, 0.0),
			Vector3(0.0, 0.0, 1.0),
			Vector3(0.0, 0.0, -1.0),
		]
		for sp_v in solid_props:
			var sp: Dictionary = sp_v
			var pname := str(sp.get("name", "?"))
			var center := Vector3(float(sp.get("x", 0.0)), float(sp.get("y", 0.0)), float(sp.get("z", 0.0)))
			var blocked := false
			for d in dirs:
				var h := _ray_wall(center + d * 1.8, center, p_excl)
				if not h.is_empty():
					var hpos: Vector3 = h["position"]
					if hpos.distance_to(center) <= 1.35:
						blocked = true
						break
			_check(blocked, "solid_prop '%s' at %s did not block any horizontal ray" % [pname, str(center)])

		# 12. v4.0 Perimeter rail/void leak probe & walkable zone WalkDeck_* coverage
		var map_shapes: Dictionary = meta_dict.get("map_shapes", {})
		var walkways: Array = map_shapes.get("walkways", [])
		for wv in walkways:
			var w: Array = wv
			if w.size() == 4:
				_check(not (float(w[0]) >= 10.0 and float(w[3]) <= -20.0), "dead east_pond_walk still present in map_shapes.walkways: %s" % str(w))

		var rail_rays: Array = [
			{"name": "south_plaza_rail", "from": Vector3(4.0, 0.7, 21.6), "to": Vector3(4.0, 0.7, 23.6)},
			{"name": "east_south_rail", "from": Vector3(7.8, 0.7, 18.8), "to": Vector3(10.2, 0.7, 18.8)},
			{"name": "north_plaza_rail_e", "from": Vector3(7.8, 0.7, -21.55), "to": Vector3(10.2, 0.7, -21.55)},
			{"name": "north_plaza_rail_w", "from": Vector3(-17.4, 0.7, -21.95), "to": Vector3(-19.4, 0.7, -21.95)},
			{"name": "pond_east_rail", "from": Vector3(10.0, 0.7, -33.0), "to": Vector3(12.0, 0.7, -33.0)},
			{"name": "west_backlot_wall_n", "from": Vector3(-11.55, 1.2, -20.8), "to": Vector3(-11.55, 1.2, -18.8)},
			{"name": "west_wall_s_ext", "from": Vector3(-3.7, 1.2, 21.2), "to": Vector3(-5.7, 1.2, 21.2)},
		]
		for rr_v in rail_rays:
			var rr: Dictionary = rr_v
			var rhit := _ray_wall(rr["from"], rr["to"], p_excl)
			_check(not rhit.is_empty(), "perimeter void leak: %s failed to block ray %s -> %s" % [str(rr["name"]), str(rr["from"]), str(rr["to"])])

		var wy := float(meta_dict.get("water_y", -0.55))
		var floor_probes: Array = [
			{"name": "east_pier", "x": 4.4, "z": 18.0, "from_y": 1.5, "prefix": "WalkDeck_"},
			{"name": "courtyard", "x": -10.4, "z": 10.6, "from_y": 1.5, "prefix": "WalkDeck_"},
			{"name": "sweet_outside", "x": -3.55, "z": 3.77, "from_y": 1.5, "prefix": "WalkDeck_"},
			{"name": "sweet_alcove", "x": -5.6, "z": 3.80, "from_y": 1.5, "prefix": "WalkDeck_wood"},
			{"name": "arch_bridge_peak", "x": 0.0, "z": -15.8, "from_y": 1.5, "prefix": "WalkDeck_bridge"},
			{"name": "flat_bridge", "x": 0.0, "z": -4.5, "from_y": 1.5, "prefix": "WalkDeck_bridge"},
			{"name": "teahouse", "x": 0.8, "z": -21.6, "from_y": 1.5, "prefix": "WalkDeck_wood"},
			{"name": "pond_boardwalk", "x": -1.2, "z": -25.15, "from_y": 1.5, "prefix": "WalkDeck_wood"},
			{"name": "boat_pier", "x": -2.8, "z": -27.2, "from_y": 1.5, "prefix": "WalkDeck_wood"},
			{"name": "east_terrace", "x": 6.6, "z": -21.5, "from_y": 1.5, "prefix": "WalkDeck_"},
			{"name": "south_plaza", "x": 2.0, "z": 21.4, "from_y": 1.5, "prefix": "WalkDeck_"},
			{"name": "north_plaza", "x": -9.0, "z": -21.95, "from_y": 1.5, "prefix": "WalkDeck_"},
		]
		for z_v in meta_dict.get("zones", []):
			var zd: Dictionary = z_v
			var zpos: Array = zd.get("pos", [])
			if zpos.size() == 3:
				floor_probes.append({
					"name": "zone_" + str(zd.get("id", "")),
					"x": float(zpos[0]),
					"z": float(zpos[2]),
					"from_y": maxf(1.5, float(zpos[1]) + 1.5),
					"prefix": "WalkDeck_",
				})
		for fp_v in floor_probes:
			var fp: Dictionary = fp_v
			var px := float(fp["x"])
			var pz := float(fp["z"])
			var fy0 := float(fp["from_y"])
			var fhit := _ray_wall(Vector3(px, fy0, pz), Vector3(px, wy, pz), p_excl)
			var fcol: Node = fhit.get("collider", null) as Node
			var ok_deck := (not fhit.is_empty()) and fcol != null and fcol.name.begins_with(str(fp["prefix"]))
			_check(ok_deck, "walkable probe '%s' at (%.2f, %.2f) missed %s: %s" % [str(fp["name"]), px, pz, str(fp["prefix"]), str(fhit)])
			if ok_deck:
				var fy := (fhit["position"] as Vector3).y
				_check(fy >= wy + 0.04, "walkable probe '%s' floor_y=%.3f too close to water_y=%.3f" % [str(fp["name"]), fy, wy])

		# 13. v4.0 2F Courtyard Balcony walkability probe (deck, landing, sloped stairs ramp + fast travel zone 7)
		var bal_deck := _ray_wall(Vector3(-15.0, 4.6, 7.6), Vector3(-15.0, 1.5, 7.6), p_excl)
		var bal_col: Node = bal_deck.get("collider", null) as Node
		_check(not bal_deck.is_empty() and bal_col != null and bal_col.name.begins_with("WalkDeck_wood"), "2F balcony deck ray missed WalkDeck_wood: %s" % str(bal_deck))
		if not bal_deck.is_empty():
			var by := (bal_deck["position"] as Vector3).y
			_check(absf(by - 3.05) < 0.08, "2F balcony deck y=%.3f expected ~3.05m" % by)

		var bal_land := _ray_wall(Vector3(-15.5, 4.6, 10.6), Vector3(-15.5, 1.5, 10.6), p_excl)
		var land_col: Node = bal_land.get("collider", null) as Node
		_check(not bal_land.is_empty() and land_col != null and land_col.name.begins_with("WalkDeck_wood"), "2F balcony landing ray missed WalkDeck_wood: %s" % str(bal_land))
		if not bal_land.is_empty():
			var ly := (bal_land["position"] as Vector3).y
			_check(absf(ly - 3.05) < 0.08, "2F balcony landing y=%.3f expected ~3.05m" % ly)

		var stair_hit := _ray_wall(Vector3(-14.9, 3.8, 13.52), Vector3(-14.9, 0.0, 13.52), p_excl)
		var st_col: Node = stair_hit.get("collider", null) as Node
		_check(not stair_hit.is_empty() and st_col != null and st_col.name.begins_with("WalkDeck_wood"), "2F stairs ramp ray missed WalkDeck_wood: %s" % str(stair_hit))
		if not stair_hit.is_empty():
			var sy := (stair_hit["position"] as Vector3).y
			_check(sy >= 1.1 and sy <= 2.0, "2F stairs ramp mid-height y=%.3f out of range [1.1, 2.0]" % sy)

		var zones_list: Array = meta_dict.get("zones", [])
		var bal_idx := -1
		for zi in range(zones_list.size()):
			if str((zones_list[zi] as Dictionary).get("id", "")) == "courtyard_balcony":
				bal_idx = zi
				var bzp: Array = (zones_list[zi] as Dictionary).get("pos", [])
				if bzp.size() == 3:
					_balcony_target = Vector3(float(bzp[0]), float(bzp[1]), float(bzp[2]))
				break
		_check(bal_idx >= 0, "missing zone 'courtyard_balcony' (7. Lầu Sân Hồng) in meta[zones]")
		if bal_idx >= 0:
			_main.call("hud_fast_travel", bal_idx)
			_balcony_settle = 0
			_stage = 4
		else:
			_stage = 4
			_balcony_settle = 99
		return false

	if _stage == 4:
		var player: CharacterBody3D = _main.get("player")
		_balcony_settle += 1
		if _balcony_settle < 5:
			return false
		if _balcony_target != Vector3.ZERO:
			_check(player.global_position.y >= 3.00 and player.global_position.y <= 3.25, "fast travel to 7. Lầu Sân Hồng settled at unexpected y=%.3f (pos=%s)" % [player.global_position.y, str(player.global_position)])
			_check(Vector2(player.global_position.x - _balcony_target.x, player.global_position.z - _balcony_target.z).length() < 0.5, "fast travel to 7. Lầu Sân Hồng drifted horizontally: %s vs %s" % [str(player.global_position), str(_balcony_target)])

		# 14. Prepare v3.0 Arch bridge elevation walk (x=-2.4 -> 0.0 -> 2.4 at z=-15.8)
		_main.call("_set_view_mode", 0)
		_main.set("world_map_open", false)
		_main.set("reader_open", false)
		_main.set("is_crouching", false)
		_main.set("in_boat", false)
		_main.set("is_seated", false)
		_main.set("touch_sprint_active", false)
		player.global_position = Vector3(-2.4, 0.22, -15.8)
		player.velocity = Vector3.ZERO
		_main.set("cam_yaw", -PI * 0.5)
		_main.set("cam_pitch", 0.0)
		_main.set("joy_vec", Vector2(0.0, -1.0))
		_bridge_ticks = 0
		_bridge_peak_y = -99.0
		_bridge_min_y = 99.0
		_stage = 5
		return false

	if _stage == 5:
		var player: CharacterBody3D = _main.get("player")
		_bridge_ticks += 1
		if _bridge_ticks >= 2:
			_bridge_peak_y = maxf(_bridge_peak_y, player.global_position.y)
			_bridge_min_y = minf(_bridge_min_y, player.global_position.y)
		if player.global_position.x < 2.4 and _bridge_ticks < 240:
			return false
		_main.set("joy_vec", Vector2.ZERO)
		_check(player.global_position.x >= 2.2, "arch bridge walk stalled at x=%.3f (ticks=%d, y=%.3f)" % [player.global_position.x, _bridge_ticks, player.global_position.y])
		_check(_bridge_peak_y > 0.45, "arch bridge deck appears flat (peak_y=%.3f <= 0.45)" % _bridge_peak_y)
		_check(_bridge_min_y > -0.25, "player fell below bridge into canal (min_y=%.3f)" % _bridge_min_y)

		# 15. Prepare v3.1 Canal stone steps no-teleport probe (canal_step_0..4)
		_step_decks.clear()
		var decks: Array = _main.get("meta").get("walk_decks", [])
		for si in range(5):
			var wanted := "canal_step_%d" % si
			var found := false
			for dv in decks:
				var dd: Dictionary = dv
				if str(dd.get("tag", "")) == wanted:
					_step_decks.append(dd)
					found = true
					break
			_check(found, "missing walk_deck '%s' in town_meta.json" % wanted)
		_step_idx = 0
		_step_wait = 0
		if _step_decks.size() == 5:
			var first_d: Dictionary = _step_decks[0]
			var fc: Array = first_d["c"]
			var fs: Array = first_d["s"]
			_step_top_y = float(fc[1]) + float(fs[1]) * 0.5
			_step_start = Vector3(float(fc[0]), _step_top_y + 0.05, float(fc[2]))
			_main.set("joy_vec", Vector2.ZERO)
			player.velocity = Vector3.ZERO
			player.global_position = _step_start
			_stage = 6
		else:
			if _failures.is_empty():
				print("REGRESSION_PROBE_OK (sprint_peak=%.2f, bridge_peak_y=%.3f, solid_props=%d)" % [_sprint_peak_spd, _bridge_peak_y, _solid_props_checked])
			_main.queue_free()
			_main = null
			_stage = 7
		return false

	if _stage == 6:
		var player: CharacterBody3D = _main.get("player")
		_step_wait += 1
		if _step_wait < 6:
			return false
		var wy := float(_main.get("meta").get("water_y", -0.55))
		var cur_p := player.global_position
		var dist := cur_p.distance_to(_step_start)
		_check(dist < 0.70, "canal_step_%d teleported/displaced player %.3fm (%s -> %s)" % [_step_idx, dist, str(_step_start), str(cur_p)])
		_check(absf(cur_p.z - 2.0) < 0.30, "canal_step_%d drifted off z=2.0: %s" % [_step_idx, str(cur_p)])
		_check(cur_p.y >= wy + 0.04 and cur_p.y <= _step_top_y + 0.25, "canal_step_%d y=%.3f out of step range [%.3f, %.3f]" % [_step_idx, cur_p.y, wy + 0.04, _step_top_y + 0.25])

		_step_idx += 1
		if _step_idx < _step_decks.size():
			var next_d: Dictionary = _step_decks[_step_idx]
			var nc: Array = next_d["c"]
			var ns: Array = next_d["s"]
			_step_top_y = float(nc[1]) + float(ns[1]) * 0.5
			_step_start = Vector3(float(nc[0]), _step_top_y + 0.05, float(nc[2]))
			_step_wait = 0
			_main.set("joy_vec", Vector2.ZERO)
			player.velocity = Vector3.ZERO
			player.global_position = _step_start
			return false

		# 16. Prepare v4.1 real continuous walk-loop probe (open courtyard doors too; Teahouse/SweetShop already open)
		_step4_y = player.global_position.y
		_check(bool(_main.call("_toggle_door_by_name", "Door_Courtyard_L")), "walk-loop: failed to open Door_Courtyard_L")
		_check(bool(_main.call("_toggle_door_by_name", "Door_Courtyard_R")), "walk-loop: failed to open Door_Courtyard_R")
		_main.call("_set_view_mode", 0)
		_main.set("world_map_open", false)
		_main.set("reader_open", false)
		_main.set("is_crouching", false)
		_main.set("in_boat", false)
		_main.set("is_seated", false)
		_main.set("joy_vec", Vector2.ZERO)
		_main.set("touch_sprint_active", false)
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(-3.2, 0.05, 9.55)
		if _main.has_method("_reset_actor_interpolation"):
			_main.call("_reset_actor_interpolation", false)
		_walk_door_wait = 0
		_walk_door_done = 0
		_walk_max_hstep = 0.0
		_walk_max_dy = 0.0
		_walk_routes = [
			{"name": "bridge_flat", "start": Vector3(-3.2, 0.05, -4.5), "waypoints": [Vector2(2.8, -4.5)], "sprint": false, "min_final_y": -0.15, "max_final_y": 0.35, "min_peak_y": -0.10, "max_ticks": 300},
			{"name": "bridge_arch", "start": Vector3(-3.2, 0.05, -15.8), "waypoints": [Vector2(2.8, -15.8)], "sprint": false, "min_final_y": -0.15, "max_final_y": 0.45, "min_peak_y": 0.45, "max_ticks": 300},
			{"name": "court_stairs_to_2f_balcony", "start": Vector3(-14.9, 0.05, 16.0), "waypoints": [Vector2(-14.9, 10.6), Vector2(-14.9, 7.6)], "sprint": true, "min_final_y": 2.95, "max_final_y": 3.30, "min_peak_y": 2.95, "max_ticks": 320},
			{"name": "through_Door_Courtyard", "start": Vector3(-3.2, 0.05, 9.55), "waypoints": [Vector2(-6.2, 9.55)], "sprint": false, "min_final_y": -0.10, "max_final_y": 0.30, "min_peak_y": -0.05, "max_ticks": 220},
			{"name": "through_Door_SweetShop", "start": Vector3(-3.2, 0.05, 3.77), "waypoints": [Vector2(-5.6, 3.77)], "sprint": false, "min_final_y": -0.10, "max_final_y": 0.30, "min_peak_y": -0.05, "max_ticks": 220},
			{"name": "through_Door_Teahouse_to_boat_pier", "start": Vector3(0.8, 0.05, -18.5), "waypoints": [Vector2(0.8, -26.15), Vector2(-2.8, -26.15), Vector2(-2.8, -28.0)], "sprint": false, "min_final_y": -0.05, "max_final_y": 0.30, "min_peak_y": -0.05, "max_ticks": 520},
		]
		_walk_idx = 0
		_stage = 7
		return false

	if _stage == 7:
		_walk_door_wait += 1
		var dcl := _find_door("Door_Courtyard_L")
		var dcr := _find_door("Door_Courtyard_R")
		var tw_cl: Tween = dcl.get("tween", null) as Tween
		var tw_cr: Tween = dcr.get("tween", null) as Tween
		var busy := (tw_cl != null and tw_cl.is_valid() and tw_cl.is_running()) or (tw_cr != null and tw_cr.is_valid() and tw_cr.is_running())
		if not busy:
			_walk_door_done += 1
		if _walk_door_done < 3 and _walk_door_wait < 140:
			return false
		_check(not busy, "walk-loop: Door_Courtyard open tween did not finish")
		_start_walk_route(0)
		_stage = 8
		return false

	if _stage == 8:
		var player: CharacterBody3D = _main.get("player")
		var route: Dictionary = _walk_routes[_walk_idx]
		var rname := str(route["name"])
		var wps: Array = route["waypoints"]
		var target_xz: Vector2 = wps[_walk_wp_idx]
		var cur_p := player.global_position
		var to_xz := target_xz - Vector2(cur_p.x, cur_p.z)

		_walk_ticks += 1
		if _walk_ticks >= 2:
			var disp := cur_p - _walk_prev_pos
			var h_step := Vector2(disp.x, disp.z).length()
			var dy := absf(disp.y)
			_walk_max_hstep = maxf(_walk_max_hstep, h_step)
			_walk_max_dy = maxf(_walk_max_dy, dy)
			_walk_peak_y = maxf(_walk_peak_y, cur_p.y)
			_check(h_step <= 0.25, "walk-loop '%s' tick %d horizontal jump/teleport: %.3fm (%s -> %s)" % [rname, _walk_ticks, h_step, str(_walk_prev_pos), str(cur_p)])
			_check(dy <= 0.22, "walk-loop '%s' tick %d vertical jump/drop: %.3fm (%s -> %s)" % [rname, _walk_ticks, dy, str(_walk_prev_pos), str(cur_p)])
			if h_step < 0.004 and to_xz.length() > 0.30:
				_walk_stall += 1
			else:
				_walk_stall = 0
			_check(_walk_stall <= 15, "walk-loop '%s' tick %d stalled/snagged for %d ticks at %s toward %s" % [rname, _walk_ticks, _walk_stall, str(cur_p), str(target_xz)])
			# Penetration check every 3 ticks using slight inset capsule (r=0.36 vs 0.42, bottom +0.14m to clear 37.3 deg stairs)
			if _walk_ticks % 3 == 0:
				var qcap := CapsuleShape3D.new()
				qcap.radius = 0.36
				qcap.height = 1.54
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = qcap
				sq.collision_mask = 1
				sq.transform = Transform3D(Basis.IDENTITY, cur_p + Vector3(0.0, 0.91, 0.0))
				sq.exclude = [player.get_rid()]
				var phits := root.get_world_3d().direct_space_state.intersect_shape(sq, 1)
				_check(phits.is_empty(), "walk-loop '%s' tick %d wall/prop penetration at %s" % [rname, _walk_ticks, str(cur_p)])

		_walk_prev_pos = cur_p

		if to_xz.length() <= 0.28:
			_walk_wp_idx += 1
			if _walk_wp_idx >= wps.size():
				_check(cur_p.y >= float(route["min_final_y"]) and cur_p.y <= float(route["max_final_y"]), "walk-loop '%s' final y=%.3f outside [%.2f, %.2f] at %s" % [rname, cur_p.y, float(route["min_final_y"]), float(route["max_final_y"]), str(cur_p)])
				_check(_walk_peak_y >= float(route["min_peak_y"]), "walk-loop '%s' peak_y=%.3f < %.2f" % [rname, _walk_peak_y, float(route["min_peak_y"])])
				_walk_idx += 1
				if _walk_idx >= _walk_routes.size():
					_main.set("joy_vec", Vector2.ZERO)
					_main.set("touch_sprint_active", false)
					if _failures.is_empty():
						print("REGRESSION_PROBE_OK (sprint_peak=%.2f, bridge_peak_y=%.3f, solid_props=%d, canal_steps=%d, step4_y=%.3f, walk_routes=%d, walk_max_hstep=%.3f, walk_max_dy=%.3f)" % [_sprint_peak_spd, _bridge_peak_y, _solid_props_checked, _step_decks.size(), _step4_y, _walk_routes.size(), _walk_max_hstep, _walk_max_dy])
					_main.queue_free()
					_main = null
					_stage = 9
					return false
				_start_walk_route(_walk_idx)
				return false
			target_xz = wps[_walk_wp_idx]
			to_xz = target_xz - Vector2(cur_p.x, cur_p.z)

		if _walk_ticks >= int(route["max_ticks"]):
			_check(false, "walk-loop '%s' timed out at %s before reaching wp[%d]=%s (ticks=%d)" % [rname, str(cur_p), _walk_wp_idx, str(target_xz), _walk_ticks])
			_walk_idx += 1
			if _walk_idx >= _walk_routes.size():
				_main.set("joy_vec", Vector2.ZERO)
				_main.set("touch_sprint_active", false)
				_main.queue_free()
				_main = null
				_stage = 9
				return false
			_start_walk_route(_walk_idx)
			return false

		var dir_xz := to_xz.normalized()
		_main.set("cam_yaw", atan2(-dir_xz.x, -dir_xz.y))
		_main.set("cam_pitch", 0.0)
		_main.set("joy_vec", Vector2(0.0, -1.0))
		_main.set("touch_sprint_active", bool(route["sprint"]))
		return false

	if _stage == 9:
		_stage = 10
		return false
	if _stage >= 10:
		quit(0 if _failures.is_empty() else 10)
		return true
	return false

func _start_walk_route(idx: int) -> void:
	var route: Dictionary = _walk_routes[idx]
	var player: CharacterBody3D = _main.get("player")
	var start_p: Vector3 = route["start"]
	var wp0: Vector2 = (route["waypoints"] as Array)[0]
	var dir_xz := (wp0 - Vector2(start_p.x, start_p.z)).normalized()
	_main.call("_set_view_mode", 0)
	_main.set("world_map_open", false)
	_main.set("reader_open", false)
	_main.set("is_crouching", false)
	_main.set("in_boat", false)
	_main.set("is_seated", false)
	_main.set("touch_sprint_active", bool(route["sprint"]))
	_main.set("cam_yaw", atan2(-dir_xz.x, -dir_xz.y))
	_main.set("cam_pitch", 0.0)
	_main.set("joy_vec", Vector2(0.0, -1.0))
	player.velocity = Vector3.ZERO
	player.global_position = start_p
	if _main.has_method("_reset_actor_interpolation"):
		_main.call("_reset_actor_interpolation", false)
	_walk_wp_idx = 0
	_walk_ticks = 0
	_walk_stall = 0
	_walk_prev_pos = start_p
	_walk_peak_y = start_p.y
'''


TOUCH_SLIDER_GD = r'''extends SceneTree

var _frames := 0
var _main: Node = null
var _slider: Control = null
var _profile := ""
var _slider_field := ""
var _stage := 0
var _vc_count := 0
var _de_count := 0
var _failures: Array[String] = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("SLIDER_FAIL: " + msg)

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe-profile="):
			_profile = arg.trim_prefix("--probe-profile=")
		elif arg.begins_with("--probe-field="):
			_slider_field = arg.trim_prefix("--probe-field=")
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		push_error("SLIDER_FAIL: cannot load res://scenes/main.tscn")
		quit(2)
		return
	_main = packed.instantiate()
	root.add_child(_main)

func _process(_delta: float) -> bool:
	_frames += 1
	if _stage == 0:
		if _frames < 4:
			return false
		_check(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)) == false, "emulate_mouse_from_touch must be false")
		var hud: Variant = _main.get("active_hud")
		_check(hud != null, "[%s] active_hud is null" % _profile)
		if hud == null:
			_stage = 2
			return false
		_slider = hud.get(_slider_field) as Control
		_check(_slider != null, "[%s] missing TouchSlider field '%s'" % [_profile, _slider_field])
		if _slider == null:
			_stage = 2
			return false
		_check(_slider.has_method("is_dragging") and _slider.has_method("set_value_no_signal"), "[%s] '%s' is not a TouchSlider" % [_profile, _slider_field])
		_main.call("hud_set_night", 0.08)
		hud.call("set_panel_open", true)
		_frames = 0
		_stage = 1
		return false

	if _stage == 1:
		# Wait for HUD container layout to assign non-zero TouchSlider size
		if _slider.size.x < 40.0 and _frames < 20:
			return false
		_check(_slider.size.x >= 40.0 and _slider.size.y >= 24.0, "[%s] TouchSlider collapsed size=%s" % [_profile, str(_slider.size)])
		_check(_slider.is_visible_in_tree(), "[%s] TouchSlider not visible after set_panel_open(true)" % _profile)
		_check(absf(float(_slider.get("value")) - 0.08) < 0.02, "[%s] initial slider value != 0.08: %.3f" % [_profile, float(_slider.get("value"))])
		_check(absf(float(_main.get("night_factor")) - 0.08) < 0.02, "[%s] initial night_factor != 0.08: %.3f" % [_profile, float(_main.get("night_factor"))])

		_vc_count = 0
		_de_count = 0
		_slider.connect("value_changed", func(_v: float): _vc_count += 1)
		_slider.connect("drag_ended", func(_v: float): _de_count += 1)

		var pad := float(_slider.call("_track_pad"))
		var track_w := _slider.size.x - pad * 2.0
		var cy := _slider.size.y * 0.5
		var xform := _slider.get_global_transform_with_canvas()

		var t_down := InputEventScreenTouch.new()
		t_down.index = 0
		t_down.pressed = true
		t_down.position = Vector2(pad + track_w * 0.08, cy)
		_slider.call("_gui_input", t_down)
		_check(bool(_slider.call("is_dragging")) == true, "[%s] TouchSlider failed to enter dragging on raw InputEventScreenTouch" % _profile)

		var prev_v := float(_slider.get("value"))
		var prev_n := float(_main.get("night_factor"))
		var hud: Variant = _main.get("active_hud")
		for frac in [0.20, 0.35, 0.50, 0.65, 0.80, 0.88]:
			var t_drag := InputEventScreenDrag.new()
			t_drag.index = 0
			t_drag.position = xform * Vector2(pad + track_w * frac, cy)
			_slider.call("_input", t_drag)
			var cur_v := float(_slider.get("value"))
			var cur_n := float(_main.get("night_factor"))
			_check(cur_v >= prev_v - 1e-4 and cur_v > prev_v + 0.04, "[%s] frac=%.2f slider did not advance: %.3f -> %.3f" % [_profile, frac, prev_v, cur_v])
			_check(cur_n >= prev_n - 1e-4 and absf(cur_n - cur_v) < 0.025, "[%s] frac=%.2f night_factor out of sync: val=%.3f night=%.3f" % [_profile, frac, cur_v, cur_n])
			if absf(frac - 0.50) < 0.01:
				# Ensure stale sync_state() does NOT clobber slider while dragging
				hud.call("sync_state", {
					"view_mode": 2, "collapsed": false, "show_touch": false, "touch_sprint": false,
					"preset_idx": 0, "preset_name": "test", "caption": "test", "night": 0.08,
					"auto_tour": false, "high_quality": true, "vsync": true, "audio_muted": false,
					"volume": 0.6, "mouse_sens": 0.0025, "render_scale": 1.0, "fps_cap": 60,
					"haptics": true, "stats_visible": false, "mouse_captured": false,
					"is_landscape": true, "interact_prompt": "", "interact_kind": "",
					"is_crouching": false, "is_seated": false, "in_boat": false,
					"world_map_open": false, "active_zone_idx": 0,
				})
				_check(bool(_slider.call("is_dragging")) == true, "[%s] sync_state cleared is_dragging" % _profile)
				_check(absf(float(_slider.get("value")) - cur_v) < 0.02, "[%s] sync_state clobbered slider during drag: %.3f -> %.3f" % [_profile, cur_v, float(_slider.get("value"))])
			prev_v = cur_v
			prev_n = cur_n

		_check(_de_count == 0, "[%s] drag_ended fired before touch release: %d" % [_profile, _de_count])

		# Release outside slider bounds to verify _input() cleanup
		var t_up := InputEventScreenTouch.new()
		t_up.index = 0
		t_up.pressed = false
		t_up.position = Vector2(920.0, -160.0)
		_slider.call("_input", t_up)
		_check(bool(_slider.call("is_dragging")) == false, "[%s] outside touch release left TouchSlider dragging" % _profile)
		var final_v := float(_slider.get("value"))
		var final_n := float(_main.get("night_factor"))
		var final_t := float(_main.get("target_night"))
		_check(final_v > 0.75, "[%s] final slider value=%.3f expected >0.75" % [_profile, final_v])
		_check(final_n > 0.75 and absf(final_n - final_v) < 0.02, "[%s] final night_factor=%.3f mismatch vs slider %.3f" % [_profile, final_n, final_v])
		_check(absf(final_t - final_v) < 0.02, "[%s] final target_night=%.3f mismatch vs slider %.3f" % [_profile, final_t, final_v])
		_check(_vc_count >= 5, "[%s] expected >=5 value_changed signals, got %d" % [_profile, _vc_count])
		_check(_de_count == 1, "[%s] expected exactly 1 drag_ended signal, got %d" % [_profile, _de_count])

		if _failures.is_empty():
			print("TOUCH_SLIDER_PROBE_OK profile=%s field=%s size=%s val=%.2f night=%.2f vc=%d de=%d" % [_profile, _slider_field, str(_slider.size), final_v, final_n, _vc_count, _de_count])
		_main.queue_free()
		_main = null
		_stage = 2
		return false

	if _stage == 2:
		_stage = 3
		return false
	if _stage >= 3:
		quit(0 if _failures.is_empty() else 11)
		return true
	return false
'''


def main() -> int:
    godot_bin = shutil.which("godot")
    if not godot_bin:
        print("FAIL: godot binary not found on PATH", file=sys.stderr)
        return 1

    base = Path("/var/tmp/pctg_regression_probe")
    if base.exists():
        shutil.rmtree(base)
    base.mkdir(parents=True, exist_ok=True)
    sub = base / "sub"
    sub.mkdir()
    escape_dir = base / "escape"
    probe_script = base / "regression_probe.gd"

    try:
        # 1. CLI path traversal rejection with --quit-after 3
        for raw_arg in (f"{base}/../escape", "../../etc", f"{sub}/../../escape"):
            proc = subprocess.run(
                [godot_bin, "--headless", "--path", str(GODOT_DIR), "--quit-after", "3", "--", f"--verify-shots={raw_arg}"],
                cwd=str(REPO_ROOT),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=60,
            )
            if proc.returncode != 0:
                print(f"FAIL: traversal check exited {proc.returncode} for {raw_arg}\n{proc.stdout}")
                return 1
            if "SAVED_SHOT" in proc.stdout or "VERIFY_COMPLETE" in proc.stdout:
                print(f"FAIL: --verify-shots executed for traversal arg {raw_arg}")
                return 1
            if escape_dir.exists():
                print(f"FAIL: traversal created {escape_dir} for {raw_arg}")
                return 1

        # 2. Behavioral SceneTree regression probe
        probe_script.write_text(CHALLENGE_GD, encoding="utf-8")
        proc = subprocess.run(
            [godot_bin, "--headless", "--path", str(GODOT_DIR), "--script", str(probe_script), "--", f"--verify-shots={base}/../escape"],
            cwd=str(REPO_ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=120,
        )
        if proc.returncode != 0 or "REGRESSION_PROBE_OK" not in proc.stdout or escape_dir.exists():
            print(f"FAIL: regression probe rc={proc.returncode}\n{proc.stdout}")
            return 1

        # 3. v4.1 TouchSlider raw touch drag probe across all 3 OS HUDs (emulate_mouse_from_touch=false)
        slider_script = base / "touch_slider_probe.gd"
        slider_script.write_text(TOUCH_SLIDER_GD, encoding="utf-8")
        for ui_profile, field_name in (
            ("android", "sheet_time_sl"),
            ("windows", "insp_time_sl"),
            ("linux", "pop_time_sl"),
        ):
            sproc = subprocess.run(
                [
                    godot_bin, "--headless", "--path", str(GODOT_DIR),
                    "--script", str(slider_script),
                    "--", f"--ui-profile={ui_profile}",
                    f"--probe-profile={ui_profile}",
                    f"--probe-field={field_name}",
                ],
                cwd=str(REPO_ROOT),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=90,
            )
            if sproc.returncode != 0 or "TOUCH_SLIDER_PROBE_OK" not in sproc.stdout:
                print(f"FAIL: TouchSlider probe failed for {ui_profile}.{field_name} rc={sproc.returncode}\n{sproc.stdout}")
                return 1

        print("PASS: All PCTG v4.1 boundary, security, quality-tier, swept-sphere 3P/1P, multi-touch, crouch, fast-travel (7 zones), sprint anti-tunneling (delta=0.05s), AnimatableBody3D door swing safety, SweetShop, 2F balcony, solid-props, canal-steps, perimeter, pier-stay, continuous walk-loop (6 routes incl. 2F stairs sprint & Teahouse->boardwalk->boat_pier), and TouchSlider raw-touch drag (android/windows/linux, emulate_mouse_from_touch=false) regressions passed.")
        return 0
    finally:
        shutil.rmtree(base, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
