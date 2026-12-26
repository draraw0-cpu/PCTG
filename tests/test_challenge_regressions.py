#!/usr/bin/env python3
"""
Deterministic boundary, security, and regression tests for PCTG.
Covers:
  1. --verify-shots= path traversal rejection ('..' before simplify_path())
  2. High -> Low -> High -> Low quality tier toggle idempotence
  3. 3P raycast spring-arm collision near canal, courtyard, bridge, and shop walls
  4. Tour-to-1P CapsuleShape3D overlap & canal/pond fallback safety
  5. Multi-touch (index=0 TouchJoystick drag-outside + index=1 look drag) release order
  6. v3.0 Crouch capsule resize (1.65 <-> 1.05) via hud_toggle_crouch()
  7. v3.0 Fast travel safety across all meta["zones"] (<=0.5m landing + no wall overlap)
  8. v3.0 Hinged door collider open/walk-through (Door_Teahouse_L/R closed blocks, open clears)
  9. v3.0 Arch bridge elevation walk via physics move_and_slide (peak y > 0.45, not flat y=0)
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GODOT_DIR = REPO_ROOT / "godot_project"

CHALLENGE_GD = r'''extends SceneTree

var _frames := 0
var _main: Node = null
var _stage := 0
var _door_wait := 0
var _door_done_ticks := 0
var _bridge_ticks := 0
var _bridge_peak_y := -99.0
var _bridge_min_y := 99.0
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

func _ray_wall(from_p: Vector3, to_p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.collision_mask = 1
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false

	if _stage == 0:
		# 1. --verify-shots=.. rejection
		var vdir: String = str(_main.get("verify_dir"))
		_check(vdir == "", "verify_dir must remain empty for '..' arg, got: %s" % vdir)

		# 2. High -> Low -> High -> Low toggle idempotence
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

		# 3. 3P raycast spring-arm collision checks
		_main.call("_set_view_mode", 1)
		var player: CharacterBody3D = _main.get("player")
		var cam: Camera3D = _main.get("camera")

		player.global_position = Vector3(7.6, 0.05, 0.0)
		_main.set("cam_yaw", PI * 0.5)
		_main.set("cam_pitch", 0.0)
		_main.call("_update_player_movement", 0.016)
		var dist_shop := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.45, 0.0))
		_check(dist_shop < 1.0 and cam.global_position.x < 8.2, "3P east_shops spring-arm clipped: %s" % str(cam.global_position))

		player.global_position = Vector3(2.5, 0.05, 5.0)
		_main.set("cam_yaw", -PI * 0.5)
		_main.set("cam_pitch", 0.35)
		_main.call("_update_player_movement", 0.016)
		var dist_canal := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.45, 0.0))
		_check(dist_canal < 1.0 and cam.global_position.x > 1.92, "3P canal wall spring-arm clipped: %s" % str(cam.global_position))

		player.global_position = Vector3(-11.8, 0.05, 4.9)
		_main.set("cam_yaw", PI)
		_main.set("cam_pitch", 0.0)
		_main.call("_update_player_movement", 0.016)
		var dist_court := cam.global_position.distance_to(player.global_position + Vector3(0.0, 1.45, 0.0))
		_check(dist_court < 1.0 and cam.global_position.z > 4.45, "3P courtyard wall spring-arm clipped: %s" % str(cam.global_position))

		player.global_position = Vector3(0.0, 0.25, -15.8)
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch", 0.35)
		_main.call("_update_player_movement", 0.016)
		_check(cam.global_position.y >= 0.20, "3P arch bridge spring-arm clipped below deck: %s" % str(cam.global_position))

		# 4. Tour-to-1P overlap & exclusion checks
		var sp_arr: Array = _main.get("meta").get("spawn_1p", [4.4, 0.1, 18.0])
		var sp_vec := Vector3(float(sp_arr[0]), float(sp_arr[1]), float(sp_arr[2]))
		for bad_pos in [
			Vector3(3.2, 1.5, -21.0),   # inside teahouse_body (tests CapsuleShape3D intersect_shape)
			Vector3(-11.8, 1.5, 4.1),   # inside court_north
			Vector3(-1.5, 2.0, 0.0),    # over canal
			Vector3(-6.0, 2.2, -32.0),  # over lotus pond
			Vector3(-6.4, 4.55, 16.0),  # high elevation
		]:
			_main.call("_set_view_mode", 2)
			cam.global_position = bad_pos
			_main.call("_set_view_mode", 0)
			_check(player.global_position.distance_to(sp_vec) < 0.05, "Tour-to-1P failed fallback from %s -> %s" % [str(bad_pos), str(player.global_position)])

		_main.call("_set_view_mode", 2)
		cam.global_position = Vector3(5.0, 1.8, 5.0)
		_main.call("_set_view_mode", 0)
		_check(absf(player.global_position.x - 5.0) < 0.05 and absf(player.global_position.z - 5.0) < 0.05, "Tour-to-1P rejected safe street pos")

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

		# 6. v3.0 Crouch capsule resize (1.65 <-> 1.05)
		_main.call("hud_fast_travel", 0)
		var cap: CapsuleShape3D = _main.get("player_cap") as CapsuleShape3D
		_check(cap != null, "player_cap must exist")
		if cap != null:
			_check(absf(cap.height - 1.65) < 0.05, "initial standing capsule height mismatch: %.3f" % cap.height)
			_main.call("hud_toggle_crouch")
			_check(bool(_main.get("is_crouching")) == true, "hud_toggle_crouch failed to enter crouch")
			_check(absf(cap.height - 1.05) < 0.05, "crouch capsule height mismatch: %.3f" % cap.height)
			_main.call("hud_toggle_crouch")
			_check(bool(_main.get("is_crouching")) == false, "hud_toggle_crouch failed to restore stand")
			_check(absf(cap.height - 1.65) < 0.05, "restored capsule height mismatch: %.3f" % cap.height)

		# 7. v3.0 Fast travel safety for every zone in meta["zones"]
		var zones_arr: Array = _main.get("meta").get("zones", [])
		_check(zones_arr.size() >= 6, "expected >=6 fast-travel zones, got %d" % zones_arr.size())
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
			qcap.radius = 0.35
			qcap.height = 1.65
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = qcap
			sq.collision_mask = 1
			sq.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 0.95, 0.0))
			sq.exclude = [player.get_rid()]
			var hits := space.intersect_shape(sq, 1)
			_check(hits.is_empty(), "zone[%d] (%s) overlaps wall collider at %s" % [zidx, str(z.get("id", "")), str(player.global_position)])

		# 8a. v3.0 Hinged door collider check (closed blocks raycast across z=-19.8 into z=-22.6)
		var all_doors: Array = _main.get("doors")
		_check(all_doors.size() == 6, "expected 6 hinged doors, got %d" % all_doors.size())
		var dl := _find_door("Door_Teahouse_L")
		var dr := _find_door("Door_Teahouse_R")
		_check(not dl.is_empty() and not dr.is_empty(), "missing Door_Teahouse_L or Door_Teahouse_R in main.doors")
		if not dl.is_empty() and not dr.is_empty():
			var hit_l := _ray_wall(Vector3(0.35, 1.2, -18.6), Vector3(0.35, 1.2, -22.6))
			var hit_r := _ray_wall(Vector3(1.25, 1.2, -18.6), Vector3(1.25, 1.2, -22.6))
			_check(not hit_l.is_empty() and hit_l.get("collider") == dl.get("body"), "closed Door_Teahouse_L failed to block raycast: %s" % str(hit_l))
			_check(not hit_r.is_empty() and hit_r.get("collider") == dr.get("body"), "closed Door_Teahouse_R failed to block raycast: %s" % str(hit_r))
			_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_L")), "failed to toggle Door_Teahouse_L")
			_check(bool(_main.call("_toggle_door_by_name", "Door_Teahouse_R")), "failed to toggle Door_Teahouse_R")

		_door_wait = 0
		_door_done_ticks = 0
		_stage = 1
		return false

	if _stage == 1:
		# 8b. Wait for door open tween (~0.42s) + physics server transform sync
		_door_wait += 1
		var dl := _find_door("Door_Teahouse_L")
		var dr := _find_door("Door_Teahouse_R")
		var tw_l: Tween = dl.get("tween", null) as Tween
		var tw_r: Tween = dr.get("tween", null) as Tween
		var busy := (tw_l != null and tw_l.is_valid() and tw_l.is_running()) or (tw_r != null and tw_r.is_valid() and tw_r.is_running())
		if not busy:
			_door_done_ticks += 1
		if _door_done_ticks < 3 and _door_wait < 140:
			return false
		_check(not busy, "teahouse door open tween did not finish within 140 physics ticks")
		var open_l := _ray_wall(Vector3(0.35, 1.2, -18.6), Vector3(0.35, 1.2, -22.6))
		var open_c := _ray_wall(Vector3(0.80, 1.2, -18.6), Vector3(0.80, 1.2, -22.6))
		var open_r := _ray_wall(Vector3(1.25, 1.2, -18.6), Vector3(1.25, 1.2, -22.6))
		_check(open_l.is_empty(), "open Door_Teahouse_L still blocked raycast at x=0.35: %s" % str(open_l))
		_check(open_c.is_empty(), "open teahouse doorway blocked raycast at x=0.80: %s" % str(open_c))
		_check(open_r.is_empty(), "open Door_Teahouse_R still blocked raycast at x=1.25: %s" % str(open_r))

		# 9. Prepare v3.0 Arch bridge elevation walk (x=-2.4 -> 0.0 -> 2.4 at z=-15.8)
		var player: CharacterBody3D = _main.get("player")
		_main.call("_set_view_mode", 0)
		_main.set("world_map_open", false)
		_main.set("reader_open", false)
		_main.set("is_crouching", false)
		_main.set("in_boat", false)
		_main.set("is_seated", false)
		player.global_position = Vector3(-2.4, 0.22, -15.8)
		player.velocity = Vector3.ZERO
		_main.set("cam_yaw", -PI * 0.5)
		_main.set("cam_pitch", 0.0)
		_main.set("joy_vec", Vector2(0.0, -1.0))
		_bridge_ticks = 0
		_bridge_peak_y = -99.0
		_bridge_min_y = 99.0
		_stage = 2
		return false

	if _stage == 2:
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

		if _failures.is_empty():
			print("REGRESSION_PROBE_OK (bridge_peak_y=%.3f)" % _bridge_peak_y)
		_main.queue_free()
		_main = null
		_stage = 3
		return false

	if _stage == 3:
		_stage = 4
		return false
	if _stage >= 4:
		quit(0 if _failures.is_empty() else 10)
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

        print("PASS: All PCTG v3.0 boundary, security, quality-tier, 3P/1P collision, multi-touch, crouch, fast-travel, door, and arch-bridge regressions passed.")
        return 0
    finally:
        shutil.rmtree(base, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
