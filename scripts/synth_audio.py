#!/usr/bin/env python3
"""Synthesize clean, seamless looping ambient audio (gentle canal water + dusk breeze + distant soft chimes)."""
import os
import subprocess
import wave
import numpy as np

import pathlib
OUT_DIR = str(pathlib.Path(__file__).resolve().parents[1] / "godot_project/assets/audio")
os.makedirs(OUT_DIR, exist_ok=True)
SR = 22050
DUR = 12.0  # seconds, exact seamless loop via circular FFT filtering + crossfade
N = int(SR * DUR)


def make_pink_loop(rng, low_hz, high_hz):
    # Generate periodic spectrum so loop boundary is mathematically seamless
    freqs = np.fft.rfftfreq(N, 1.0 / SR)
    spec = (rng.standard_normal(len(freqs)) + 1j * rng.standard_normal(len(freqs)))
    mag = np.where((freqs >= low_hz) & (freqs <= high_hz), 1.0 / np.maximum(freqs, 1.0) ** 0.55, 0.0)
    # Smooth band edges
    mag *= np.exp(-0.5 * ((np.log(np.maximum(freqs, 1.0) / np.sqrt(low_hz * high_hz))) / 0.85) ** 2)
    mag[0] = 0.0
    y = np.fft.irfft(spec * mag, n=N)
    y /= np.max(np.abs(y)) + 1e-6
    return y


def write_wav_and_ogg(path_base, stereo_data):
    pcm = np.clip(stereo_data * 32767.0, -32768, 32767).astype(np.int16)
    wav_path = path_base + ".wav"
    ogg_path = path_base + ".ogg"
    with wave.open(wav_path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    subprocess.run(
        ["ffmpeg", "-y", "-v", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "3", ogg_path],
        check=True,
    )
    os.remove(wav_path)
    return ogg_path


def main():
    rng = np.random.default_rng(2026)
    t = np.arange(N, dtype=np.float64) / SR

    # 1) Gentle flowing canal water + soft breeze (stereo decorrelated)
    w_l = make_pink_loop(rng, 180.0, 2600.0)
    w_r = make_pink_loop(rng, 180.0, 2600.0)
    # Gentle lapping amplitude modulation (integer cycles over 12s -> seamless!)
    mod_l = 0.72 + 0.18 * np.sin(2 * np.pi * t * 3.0 / DUR) + 0.10 * np.sin(2 * np.pi * t * 7.0 / DUR + 0.9)
    mod_r = 0.72 + 0.18 * np.sin(2 * np.pi * t * 3.0 / DUR + 1.2) + 0.10 * np.sin(2 * np.pi * t * 5.0 / DUR + 2.1)
    breeze_l = make_pink_loop(rng, 90.0, 480.0) * (0.65 + 0.35 * np.sin(2 * np.pi * t * 1.0 / DUR))
    breeze_r = make_pink_loop(rng, 90.0, 480.0) * (0.65 + 0.35 * np.sin(2 * np.pi * t * 1.0 / DUR + 0.7))

    # Very subtle distant pentatonic water-town wind chimes (D major pentatonic)
    chime_l = np.zeros(N, dtype=np.float64)
    chime_r = np.zeros(N, dtype=np.float64)
    events = [(1.1, 587.33, -0.3), (3.4, 739.99, 0.35), (5.8, 880.00, -0.2), (8.2, 659.25, 0.25), (10.3, 1174.66, -0.15)]
    for t0, freq, pan in events:
        idx0 = int(t0 * SR)
        ln = int(2.6 * SR)
        lt = np.arange(ln, dtype=np.float64) / SR
        env = (1.0 - np.exp(-lt * 45.0)) * np.exp(-lt * 2.1)
        sig = (np.sin(2 * np.pi * freq * lt) + 0.28 * np.sin(2 * np.pi * freq * 2.01 * lt)) * env * 0.045
        for k in range(ln):
            j = (idx0 + k) % N
            chime_l[j] += sig[k] * (0.5 - 0.35 * pan)
            chime_r[j] += sig[k] * (0.5 + 0.35 * pan)

    # Soft evening cricket trill bed (subtle, high freq amplitude-modulated sine burst)
    cricket_env = 0.5 + 0.5 * np.sin(2 * np.pi * t * 2.0 / DUR)
    cricket_pulse = np.maximum(0.0, np.sin(2 * np.pi * t * 28.0)) ** 3
    cricket = np.sin(2 * np.pi * 4120.0 * t) * cricket_pulse * cricket_env * 0.007

    left = w_l * mod_l * 0.16 + breeze_l * 0.12 + chime_l + cricket * 0.7
    right = w_r * mod_r * 0.16 + breeze_r * 0.12 + chime_r + cricket * 1.0
    stereo = np.stack([left, right], axis=1)
    peak = np.max(np.abs(stereo))
    if peak > 0.85:
        stereo *= 0.85 / peak
    out_ogg = write_wav_and_ogg(os.path.join(OUT_DIR, "ambient_huizhou"), stereo)
    print(f"Synthesized {out_ogg} ({os.path.getsize(out_ogg)//1024} KB)")


if __name__ == "__main__":
    main()
