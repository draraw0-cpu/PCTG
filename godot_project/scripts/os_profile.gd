class_name OsProfile
extends RefCounted

## Detects host OS, display server, and GPU tier to supply tailored
## UI geometry, input defaults, and real rendering optimizations per platform.

enum Kind { WINDOWS, LINUX, ANDROID }

var kind: int = Kind.LINUX
var os_name: String = "Linux"
var display_server: String = "X11"
var gpu_name: String = "Unknown GPU"
var is_integrated_gpu: bool = false
var is_mobile_ui: bool = false
var is_simulated: bool = false

# Real per-OS tuning defaults
var refl_scale: float = 0.40
var refl_cap: int = 448
var refl_interval: int = 4
var shadow_size: int = 1024
var render_scale: float = 1.0
var msaa_default: int = Viewport.MSAA_DISABLED
var firefly_count: int = 48
var petal_count: int = 24
var water_tier: int = 2  # 0=Android ultra-light, 1=desktop iGPU balanced, 2=desktop dGPU high
var max_fps_default: int = 60
var vsync_default: bool = true
var mouse_sens_default: float = 0.0046
var haptics_supported: bool = false


static func detect(override_name: String = "", force_mobile: bool = false) -> OsProfile:
	var p := OsProfile.new()
	p.display_server = DisplayServer.get_name()
	p.gpu_name = RenderingServer.get_video_adapter_name()
	var gl := p.gpu_name.to_lower()
	p.is_integrated_gpu = (
		(gl.contains("intel") and not gl.contains("arc"))
		or gl.contains("hd graphics")
		or gl.contains("uhd")
		or gl.contains("radeon(tm) graphics")
		or gl.contains("radeon graphics")
		or gl.contains("llvmpipe")
		or gl.contains("software")
		or gl.contains("swiftshader")
		or gl.contains("mali")
		or gl.contains("adreno")
		or gl.contains("powervr")
		or gl.contains("xclipse")
	)

	var ov := override_name.strip_edges().to_lower()
	if ov == "windows" or ov == "win":
		p.kind = Kind.WINDOWS
		p.is_simulated = true
	elif ov == "linux":
		p.kind = Kind.LINUX
		p.is_simulated = true
	elif ov == "android" or ov == "mobile" or force_mobile:
		p.kind = Kind.ANDROID
		p.is_simulated = true
	elif OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile"):
		p.kind = Kind.ANDROID
	elif OS.has_feature("windows"):
		p.kind = Kind.WINDOWS
	else:
		p.kind = Kind.LINUX

	p._apply_defaults()
	return p


func _apply_defaults() -> void:
	match kind:
		Kind.WINDOWS:
			os_name = "Windows"
			is_mobile_ui = false
			haptics_supported = false
			# Desktop PC headroom: crisper shadows, smoother planar mirror, full particles
			refl_scale = 0.42 if is_integrated_gpu else 0.50
			refl_cap = 512 if is_integrated_gpu else 640
			refl_interval = 3 if is_integrated_gpu else 2
			shadow_size = 2048
			render_scale = 0.85 if is_integrated_gpu else 1.0
			msaa_default = Viewport.MSAA_DISABLED if is_integrated_gpu else Viewport.MSAA_2X
			firefly_count = 48 if is_integrated_gpu else 64
			petal_count = 24 if is_integrated_gpu else 34
			water_tier = 1 if is_integrated_gpu else 2
			max_fps_default = 0
			vsync_default = true
			mouse_sens_default = 0.0044
		Kind.LINUX:
			os_name = "Linux"
			is_mobile_ui = false
			haptics_supported = false
			# Wayland/X11 + Intel/Mesa iGPU adaptive balance
			var is_wl := display_server.to_lower().contains("wayland") or not OS.get_environment("WAYLAND_DISPLAY").is_empty()
			if not is_simulated:
				display_server = "Wayland" if is_wl else "X11"
			elif display_server.to_lower().contains("headless"):
				display_server = "Wayland"
			refl_scale = 0.36 if is_integrated_gpu else 0.44
			refl_cap = 448 if is_integrated_gpu else 576
			refl_interval = 4 if is_integrated_gpu else 2
			shadow_size = 1024 if is_integrated_gpu else 2048
			render_scale = 0.85 if is_integrated_gpu else 1.0
			msaa_default = Viewport.MSAA_DISABLED if is_integrated_gpu else Viewport.MSAA_2X
			firefly_count = 40 if is_integrated_gpu else 58
			petal_count = 20 if is_integrated_gpu else 30
			water_tier = 1 if is_integrated_gpu else 2
			max_fps_default = 60
			vsync_default = true
			mouse_sens_default = 0.0046
		Kind.ANDROID:
			os_name = "Android"
			is_mobile_ui = true
			haptics_supported = OS.has_feature("mobile") or OS.has_feature("android")
			if is_simulated:
				display_server = "Touch"
			# Mobile TBDR thermal & battery optimization
			refl_scale = 0.30
			refl_cap = 360
			refl_interval = 5
			shadow_size = 1024
			render_scale = 0.85
			msaa_default = Viewport.MSAA_DISABLED
			firefly_count = 28
			petal_count = 16
			water_tier = 0
			max_fps_default = 60
			vsync_default = true
			mouse_sens_default = 0.0062


func short_hw_label() -> String:
	var g := gpu_name
	if g.length() > 26:
		g = g.substr(0, 25) + "…"
	return "%s · %s" % [display_server, g]
