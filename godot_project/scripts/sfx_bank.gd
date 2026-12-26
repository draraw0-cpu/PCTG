class_name SfxBank
extends RefCounted

## Lightweight procedural AudioStreamWAV synthesizer (16-bit mono 22050 Hz, <350 KB RAM total).
## Zero external downloads or disk bloat; delivers tactile footsteps, door creaks, wind chime,
## lantern toggle, water splash, seat rustle, and fast-travel breeze whoosh.

const SAMPLE_RATE := 22050

var streams: Dictionary = {}


func build_all() -> void:
	streams["step_stone"] = _gen_footstep(0.085, 290.0, 1450.0, 0.24)
	streams["step_wood"] = _gen_footstep(0.105, 165.0, 620.0, 0.28)
	streams["step_bridge"] = _gen_footstep(0.12, 130.0, 480.0, 0.30)
	streams["door_open"] = _gen_door_creak(true)
	streams["door_close"] = _gen_door_creak(false)
	streams["lantern"] = _gen_soft_pop()
	streams["chime"] = _gen_wind_chime()
	streams["splash"] = _gen_splash()
	streams["warp"] = _gen_whoosh()
	streams["sit"] = _gen_footstep(0.14, 110.0, 320.0, 0.16)
	streams["oar"] = _gen_splash()


func get_stream(key: String) -> AudioStreamWAV:
	return streams.get(key, null) as AudioStreamWAV


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampi(int(round(clampf(samples[i], -0.98, 0.98) * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _gen_footstep(dur: float, body_hz: float, noise_hz: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(body_hz * 13.0)
	var lp := 0.0
	var alpha := clampf(noise_hz / float(SAMPLE_RATE), 0.02, 0.85)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 36.0) * smoothstep(0.0, 0.004, t)
		var body := sin(TAU * body_hz * t * (1.0 - t * 2.5)) * exp(-t * 48.0) * 0.65
		lp += alpha * (rng.randf_range(-1.0, 1.0) - lp)
		buf[i] = (body + lp * 0.72) * env * amp
	return _make_wav(buf)


func _gen_door_creak(opening: bool) -> AudioStreamWAV:
	var dur := 0.42
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 409 if opening else 811
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var u := float(i) / float(n)
		var t := float(i) / float(SAMPLE_RATE)
		var freq := lerpf(155.0, 265.0, u) if opening else lerpf(240.0, 130.0, u)
		freq += sin(t * 34.0) * 18.0
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := sin(PI * u) * (0.65 + 0.35 * sin(t * 42.0))
		var creak := (sin(phase) * 0.55 + sin(phase * 2.02) * 0.25) * env * 0.14
		lp += 0.14 * (rng.randf_range(-1.0, 1.0) - lp)
		var thud := 0.0
		if not opening and u > 0.80:
			var tt := (u - 0.80) * dur
			thud = sin(TAU * 92.0 * tt) * exp(-tt * 40.0) * 0.36
		buf[i] = creak + lp * env * 0.08 + thud
	return _make_wav(buf)


func _gen_soft_pop() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 22.0) * smoothstep(0.0, 0.005, t)
		var tone := sin(TAU * lerpf(520.0, 880.0, minf(1.0, t * 8.0)) * t)
		buf[i] = tone * env * 0.22
	return _make_wav(buf)


func _gen_wind_chime() -> AudioStreamWAV:
	# Pentatonic bronze bell chord (D5, F#5, A5, B5 shimmer)
	var dur := 1.65
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var freqs: Array[float] = [587.33, 739.99, 880.0, 1174.66]
	var offsets: Array[float] = [0.0, 0.11, 0.23, 0.38]
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var acc := 0.0
		for k in range(freqs.size()):
			var lt: float = t - offsets[k]
			if lt > 0.0:
				var f: float = freqs[k]
				var e := exp(-lt * (2.6 + float(k) * 0.35)) * smoothstep(0.0, 0.006, lt)
				acc += (sin(TAU * f * lt) * 0.55 + sin(TAU * f * 2.01 * lt) * 0.22 + sin(TAU * f * 3.98 * lt) * 0.08) * e
		buf[i] = acc * 0.20
	return _make_wav(buf)


func _gen_splash() -> AudioStreamWAV:
	var dur := 0.36
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 8.5) * smoothstep(0.0, 0.015, t)
		var cutoff := lerpf(0.28, 0.05, minf(1.0, t / dur))
		lp += cutoff * (rng.randf_range(-1.0, 1.0) - lp)
		buf[i] = lp * env * 0.32
	return _make_wav(buf)


func _gen_whoosh() -> AudioStreamWAV:
	var dur := 0.38
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1024
	var lp := 0.0
	for i in range(n):
		var u := float(i) / float(n)
		var env := sin(PI * u)
		var cutoff := 0.04 + 0.16 * env
		lp += cutoff * (rng.randf_range(-1.0, 1.0) - lp)
		buf[i] = lp * env * 0.24
	return _make_wav(buf)
