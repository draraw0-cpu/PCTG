#!/usr/bin/env python3
"""High-Craft Texture Pipeline for Huizhou Ancient Water Town (Wunvzhou-inspired).

Verifies 20/20 Poly Haven CC0 1K PBR map MD5 checksums against manifest.json, then
synthesizes mobile-ready (<=1024px power-of-two friendly) PBR maps, weathered plaster,
charcoal-slate roof tiles, brick lattice, ink-grey Huizhou stucco medallions & friezes,
Noto Sans CJK SC calligraphy signage, luminous carp lanterns, cupped lotus pads & blooms,
high-density willow/leaf/flower sprays, climbing autumn ivy vines, and glowing fretwork.
"""
import hashlib
import json
import math
import os
import pathlib
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "assets_src" / "polyhaven"
OUT = ROOT / "godot_project" / "assets" / "textures"
OUT.mkdir(parents=True, exist_ok=True)

CJK_FONT_PATH = os.environ.get(
    "CJK_FONT_PATH",
    os.path.expanduser("~/.local/share/fonts/NotoSansCJK/NotoSansCJK-Regular.ttc"),
)


def safe_src_path(fname: str) -> str:
    base = SRC.resolve()
    full = (base / fname).resolve()
    if not full.is_relative_to(base):
        raise ValueError(f"Unsafe manifest path: {fname}")
    return str(full)


def verify_polyhaven_md5(manifest: dict) -> int:
    """Verify all Poly Haven source textures against manifest.json MD5 checksums (fail fast)."""
    verified = 0
    for group_name, group in manifest.items():
        files = group.get("files", {})
        for map_key, meta in files.items():
            fname = meta["file"]
            expected_md5 = meta["md5"].lower()
            expected_size = meta.get("size")
            fpath = pathlib.Path(safe_src_path(fname))
            if not fpath.is_file():
                raise FileNotFoundError(f"Missing Poly Haven texture ({group_name}/{map_key}): {fpath}")
            if expected_size is not None and fpath.stat().st_size != expected_size:
                raise RuntimeError(
                    f"Size mismatch for {fname}: got {fpath.stat().st_size}, expected {expected_size}"
                )
            h = hashlib.md5()
            with open(fpath, "rb") as fh:
                for chunk in iter(lambda: fh.read(65536), b""):
                    h.update(chunk)
            actual_md5 = h.hexdigest().lower()
            if actual_md5 != expected_md5:
                raise RuntimeError(
                    f"MD5 mismatch for {fname}: got {actual_md5}, expected {expected_md5}"
                )
            verified += 1
    if verified < 20:
        raise RuntimeError(f"Expected at least 20 Poly Haven files, verified {verified}")
    print(f"[OK] Verified {verified}/20 Poly Haven MD5 checksums against manifest.json")
    return verified


def load_cjk_font(size: int) -> ImageFont.FreeTypeFont:
    for idx in (2, 3, 0):
        try:
            return ImageFont.truetype(CJK_FONT_PATH, size=size, index=idx)
        except Exception:
            continue
    return ImageFont.load_default()


def tileable_fbm(size: int, seed: int, min_freq: int = 2, max_freq: int = 32, octaves: int = 5) -> np.ndarray:
    """Generate seamless periodic multi-octave noise in [0, 1] via FFT band synthesis."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(size, d=1.0 / size)
    fx = np.fft.rfftfreq(size, d=1.0 / size)
    gx, gy = np.meshgrid(fx, fy)
    freq = np.hypot(gx, gy)
    spec = (rng.standard_normal(freq.shape) + 1j * rng.standard_normal(freq.shape))
    # Smooth 1/f^1.15 power spectrum within [min_freq, max_freq]
    amp = np.where((freq >= min_freq) & (freq <= max_freq), 1.0 / np.maximum(freq, 1.0) ** 1.15, 0.0)
    amp[0, 0] = 0.0
    field = np.fft.irfft2(spec * amp, s=(size, size)).astype(np.float32)
    fmin, fmax = float(field.min()), float(field.max())
    return (field - fmin) / max(fmax - fmin, 1e-6)


def clean_alpha_scissor(im: Image.Image, thresh: int = 100) -> Image.Image:
    """Ensure crisp alpha edges without dark/white semi-transparent fringe for alpha_scissor."""
    arr = np.asarray(im.convert("RGBA"), dtype=np.uint8).copy()
    a = arr[:, :, 3]
    # Harden transitional alpha cleanly while keeping slight anti-aliased interior
    a_bin = np.where(a >= thresh, 255, 0).astype(np.uint8)
    arr[:, :, 3] = a_bin
    # Zero RGB in fully transparent pixels to prevent texture-bleed halos under mipmapping
    mask_zero = a_bin == 0
    if np.any(~mask_zero):
        # Dilate nearest valid RGB into immediate 1-px transparent border for clean bilinear/mipmap sampling
        rgb = arr[:, :, :3].astype(np.float32)
        valid = (~mask_zero).astype(np.float32)
        for _ in range(2):
            acc_rgb = np.zeros_like(rgb)
            acc_w = np.zeros(a.shape, dtype=np.float32)
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                sr = np.roll(np.roll(rgb, dy, axis=0), dx, axis=1)
                sw = np.roll(np.roll(valid, dy, axis=0), dx, axis=1)
                acc_rgb += sr * sw[:, :, None]
                acc_w += sw
            fill = (acc_w > 0) & (valid == 0)
            rgb[fill] = acc_rgb[fill] / acc_w[fill, None]
            valid[fill] = 1.0
        arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, mode="RGBA")


def save_rgb(arr, name, quality=90):
    img = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="RGB")
    path = OUT / name
    if name.lower().endswith(".jpg"):
        img.save(path, quality=quality, optimize=True)
    else:
        img.save(path, optimize=True)


def resize_save_rgb(src_path, dst_name, size=512, tint=(1.0, 1.0, 1.0), sat=1.0, contrast=1.0, quality=88):
    im = Image.open(src_path).convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    arr = np.asarray(im, dtype=np.float32) / 255.0
    if sat != 1.0:
        lum = arr.mean(axis=2, keepdims=True)
        arr = lum + (arr - lum) * sat
    if contrast != 1.0:
        arr = (arr - 0.5) * contrast + 0.5
    arr *= np.array(tint, dtype=np.float32)[None, None, :]
    save_rgb(arr, dst_name, quality=quality)
    return arr


def build_huizhou_plaster(manifest):
    files = manifest["plaster"]["files"]
    p_diff = safe_src_path(files["diffuse"]["file"])
    p_nor = safe_src_path(files["nor_gl"]["file"])
    p_arm = safe_src_path(files["arm"]["file"])

    S = 512
    raw = np.asarray(Image.open(p_diff).convert("RGB").resize((S, S), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    lum = raw.mean(axis=2, keepdims=True)
    rng = np.random.default_rng(42)

    # Organic tileable multi-scale lime plaster mottling (avoids repetitive grid banding)
    fbm_macro = tileable_fbm(S, seed=101, min_freq=1, max_freq=8)
    fbm_mid = tileable_fbm(S, seed=102, min_freq=4, max_freq=24)
    fbm_fine = tileable_fbm(S, seed=103, min_freq=16, max_freq=64)

    speck = rng.normal(0.0, 0.012, (S, S, 1)).astype(np.float32)
    lime_ivory = np.array([0.89, 0.85, 0.78], dtype=np.float32)[None, None, :]
    ash_cool = np.array([0.74, 0.73, 0.70], dtype=np.float32)[None, None, :]
    plaster_tone = lime_ivory * (0.72 + 0.28 * fbm_macro[:, :, None]) + ash_cool * (0.28 * (1.0 - fbm_macro[:, :, None]))
    base = lum * 0.52 + 0.48 * plaster_tone
    base = base * (0.86 + 0.18 * fbm_mid[:, :, None] + 0.08 * fbm_fine[:, :, None]) + speck
    save_rgb(base, "plaster_huizhou_albedo.jpg", quality=90)

    nor = np.asarray(Image.open(p_nor).convert("RGB").resize((S, S), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    save_rgb(nor, "plaster_huizhou_nor.jpg", quality=88)
    resize_save_rgb(p_arm, "plaster_huizhou_arm.jpg", size=S, quality=86)

    # 4.1.1 Stronger weathered plaster_aged_albedo.jpg (f_12 courtyard back wall & damp plinths)
    stain_macro = tileable_fbm(S, seed=201, min_freq=1, max_freq=7)
    stain_mid = tileable_fbm(S, seed=202, min_freq=5, max_freq=28)
    stain_cracks = np.abs(tileable_fbm(S, seed=203, min_freq=10, max_freq=48) - 0.5) * 2.0
    moss_patch = np.clip((stain_macro - 0.52) * 2.4, 0.0, 1.0) * (0.4 + 0.6 * stain_mid)
    ochre_wash = np.clip((0.54 - stain_macro) * 2.2, 0.0, 1.0) * (0.5 + 0.5 * fbm_fine)
    water_streak = tileable_fbm(S, seed=204, min_freq=2, max_freq=14)
    # Subtle vertical rain-drip modulation without harsh stripes
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    streak_v = 0.5 + 0.5 * np.sin(2 * np.pi * xx * 7.0 + 3.2 * water_streak)
    drip = np.clip((stain_mid * 0.65 + streak_v * 0.35) - 0.48, 0.0, 1.0)

    aged = base * np.array([0.62, 0.59, 0.54], dtype=np.float32)[None, None, :]
    aged *= (0.76 + 0.34 * stain_mid[:, :, None]) * (0.90 + 0.12 * stain_cracks[:, :, None])
    # Warm ochre soot/mud stains + damp olive-charcoal moss weathering
    aged += ochre_wash[:, :, None] * np.array([0.09, 0.06, 0.015], dtype=np.float32)[None, None, :]
    aged -= drip[:, :, None] * np.array([0.11, 0.10, 0.09], dtype=np.float32)[None, None, :]
    aged = aged * (1.0 - 0.28 * moss_patch[:, :, None]) + moss_patch[:, :, None] * np.array([0.16, 0.18, 0.12], dtype=np.float32)[None, None, :]
    # Subtle chalky lime efflorescence speckles
    effl = np.clip((fbm_fine - 0.72) * 3.5, 0.0, 1.0)[:, :, None]
    aged += effl * 0.10
    save_rgb(np.clip(aged, 0.08, 0.85), "plaster_aged_albedo.jpg", quality=90)


def build_roof_tile(manifest):
    files = manifest["roof"]["files"]
    p_diff = safe_src_path(files["diffuse"]["file"])
    p_nor = safe_src_path(files["nor_gl"]["file"])
    p_arm = safe_src_path(files["arm"]["file"])

    S = 512
    raw = np.asarray(Image.open(p_diff).convert("RGB").resize((S, S), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    lum = raw.mean(axis=2)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    cols = 12.0  # Jiangnan half-cylinder clay ribs (xiaoqingwa)
    rows = 10.0  # overlapping tile courses
    rib_u = np.cos(2 * np.pi * xx * cols)
    rib_h = 0.5 + 0.5 * rib_u
    row_p = (yy * rows) % 1.0
    course_sh = 0.36 + 0.64 * np.clip(row_p * 2.2, 0.0, 1.0)
    lip = np.exp(-((row_p - 0.045) / 0.032) ** 2) * 0.34

    rng = np.random.default_rng(9)
    tile_var = rng.uniform(0.82, 1.18, (int(rows), int(cols))).astype(np.float32)
    idx_c = np.floor(xx * cols).astype(int) % int(cols)
    idx_r = np.floor(yy * rows).astype(int) % int(rows)
    tv = tile_var[idx_r, idx_c]

    noise_micro = tileable_fbm(S, seed=301, min_freq=8, max_freq=48)
    noise_patch = tileable_fbm(S, seed=302, min_freq=2, max_freq=10)

    # 4.1.4 Deeper weathered charcoal-slate clay ribs with moss/ochre dust variation (f_12 & f_22)
    val = (0.085 + 0.215 * (rib_h ** 0.85)) * course_sh * tv * (0.72 + 0.38 * lum + 0.14 * noise_micro) - lip * 0.085
    rgb = np.stack([val * 0.91, val * 0.94, val * 1.02], axis=2)

    # Subtle weathered lime-mortar traces right along overlap courses on random tiles
    mortar_line = np.exp(-((row_p - 0.07) / 0.025) ** 2) * np.clip(noise_patch * 1.6 - 0.55, 0.0, 1.0)
    rgb += mortar_line[:, :, None] * np.array([0.13, 0.12, 0.10], dtype=np.float32)[None, None, :]

    # Olive-green moss & warm ochre-earth dust settling into concave tile valleys
    valley = (1.0 - rib_h) ** 1.3
    moss = np.clip(valley * (0.35 + 0.85 * noise_patch) - 0.36, 0.0, 1.0)
    ochre = np.clip(valley * (0.35 + 0.85 * (1.0 - noise_patch)) - 0.42, 0.0, 1.0)
    rgb[:, :, 0] += moss * 0.032 + ochre * 0.055
    rgb[:, :, 1] += moss * 0.056 + ochre * 0.040
    rgb[:, :, 2] += moss * 0.012 + ochre * 0.016
    save_rgb(np.clip(rgb, 0.035, 0.54), "roof_tile_albedo.jpg", quality=90)

    ph_nor = np.asarray(Image.open(p_nor).convert("RGB").resize((S, S), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0 * 2.0 - 1.0
    nx = np.sin(2 * np.pi * xx * cols) * 0.84 + ph_nor[:, :, 0] * 0.24
    ny = -np.where(row_p < 0.16, 0.70 * (1.0 - row_p / 0.16), 0.05) + ph_nor[:, :, 1] * 0.24
    nz = np.sqrt(np.clip(1.0 - 0.5 * (nx * nx + ny * ny), 0.15, 1.0))
    n = np.stack([nx, ny, nz], axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6
    save_rgb(np.clip(n * 0.5 + 0.5, 0.0, 1.0), "roof_tile_nor.jpg", quality=88)
    resize_save_rgb(p_arm, "roof_tile_arm.jpg", size=S, quality=86)


def build_paving_wood_stone_bark(manifest):
    # Bluestone flagstone paving
    f = manifest["paving"]["files"]
    resize_save_rgb(safe_src_path(f["diffuse"]["file"]), "paving_bluestone_albedo.jpg", size=512, tint=(1.18, 1.10, 0.99), sat=0.58, contrast=1.10, quality=90)
    resize_save_rgb(safe_src_path(f["nor_gl"]["file"]), "paving_bluestone_nor.jpg", size=512, quality=88)
    resize_save_rgb(safe_src_path(f["arm"]["file"]), "paving_bluestone_arm.jpg", size=512, quality=86)

    # Organic aged timber grain (dark & warm honey cedar)
    S = 512
    f = manifest["wood"]["files"]
    w_src = np.asarray(Image.open(safe_src_path(f["diffuse"]["file"])).convert("RGB").resize((S, S), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    grain = (
        0.74
        + 0.11 * np.sin(2 * np.pi * yy * 8.0 + 0.9 * np.sin(2 * np.pi * xx * 2.0))
        + 0.06 * np.sin(2 * np.pi * yy * 23.0 + 0.35 * np.cos(2 * np.pi * xx * 3.0))
        + 0.04 * np.cos(2 * np.pi * xx * 3.0)
    )
    w_lum = np.clip(w_src.mean(axis=2) * 1.25, 0.38, 1.0)
    mix_g = np.clip((0.76 * grain + 0.24 * w_lum), 0.35, 1.0)[:, :, None]
    save_rgb(mix_g * np.array([0.32, 0.19, 0.12])[None, None, :], "wood_dark_albedo.jpg", quality=90)
    save_rgb(mix_g * np.array([0.70, 0.39, 0.19])[None, None, :], "wood_warm_albedo.jpg", quality=90)
    nx = np.zeros((S, S), dtype=np.float32)
    ny = np.cos(2 * np.pi * yy * 8.0 + 0.9 * np.sin(2 * np.pi * xx * 2.0)) * 0.22 + np.cos(2 * np.pi * yy * 23.0) * 0.12
    nz = np.sqrt(np.clip(1.0 - ny * ny, 0.4, 1.0))
    save_rgb(np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=2), "wood_dark_nor.jpg", quality=86)
    resize_save_rgb(safe_src_path(f["arm"]["file"]), "wood_dark_arm.jpg", size=S, quality=84)

    # Mossy stone canal embankment masonry
    f = manifest["stone"]["files"]
    resize_save_rgb(safe_src_path(f["diffuse"]["file"]), "stone_moss_albedo.jpg", size=512, tint=(0.94, 0.96, 0.88), sat=0.86, contrast=1.14, quality=90)
    resize_save_rgb(safe_src_path(f["nor_gl"]["file"]), "stone_moss_nor.jpg", size=512, quality=88)
    resize_save_rgb(safe_src_path(f["arm"]["file"]), "stone_moss_arm.jpg", size=512, quality=86)

    # Craggy dark-brown gnarled bark texture + normal map
    rng = np.random.default_rng(77)
    ridge = (
        0.5
        + 0.26 * np.sin(2 * np.pi * xx * 14.0 + 1.8 * np.sin(2 * np.pi * yy * 3.0))
        + 0.14 * np.cos(2 * np.pi * xx * 29.0 + 1.2 * np.cos(2 * np.pi * yy * 7.0))
        + rng.normal(0.0, 0.05, (S, S)).astype(np.float32)
    )
    ridge = np.clip(ridge, 0.12, 1.0)
    bark = np.stack([ridge * 0.28, ridge * 0.21, ridge * 0.16], axis=2)
    save_rgb(bark, "wood_bark_albedo.jpg", quality=88)
    bnx = np.cos(2 * np.pi * xx * 14.0 + 1.8 * np.sin(2 * np.pi * yy * 3.0)) * 0.55
    bny = np.sin(2 * np.pi * yy * 7.0) * 0.20
    bnz = np.sqrt(np.clip(1.0 - 0.5 * (bnx * bnx + bny * bny), 0.2, 1.0))
    save_rgb(np.clip(np.stack([bnx, bny, bnz], axis=2) * 0.5 + 0.5, 0.0, 1.0), "wood_bark_nor.jpg", quality=86)

    # 4.1.3 Darker weathered grey-charcoal brick_lattice.png (512x512 RGBA, authentic Huizhou cutouts, f_17!)
    bw = 512
    brick_noise = tileable_fbm(bw, seed=409, min_freq=6, max_freq=48)
    brick_macro = tileable_fbm(bw, seed=410, min_freq=2, max_freq=10)
    arr = np.zeros((bw, bw, 4), dtype=np.float32)
    base_val = 0.23 + 0.07 * brick_noise + 0.05 * brick_macro
    arr[:, :, 0] = base_val * 0.96
    arr[:, :, 1] = base_val * 0.95
    arr[:, :, 2] = base_val * 0.93
    arr[:, :, 3] = 1.0
    im = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8), mode="RGBA")
    d = ImageDraw.Draw(im)

    cell = bw // 4  # 128px per lattice brick unit
    rng_b = random.Random(517)
    for row in range(4):
        for col in range(4):
            x0, y0 = col * cell, row * cell
            cx, cy = x0 + cell // 2, y0 + cell // 2
            # Subtle per-brick weathered charcoal tone overlay
            shade = rng_b.randint(60, 82)
            d.rectangle([x0 + 3, y0 + 3, x0 + cell - 3, y0 + cell - 3],
                        fill=(shade + 3, shade + 1, shade - 2, 255),
                        outline=(48, 46, 43, 255), width=2)
            # Recessed dark mortar joints between tiles
            d.line([(0, y0), (bw, y0)], fill=(52, 50, 48, 255), width=5)
            d.line([(x0, 0), (x0, bw)], fill=(52, 50, 48, 255), width=4)
            # Authentic Huizhou carved quatrefoil + diamond cutout + beveled inner stone lip
            # Outer chamfered ring bevel
            d.polygon([
                (cx, cy - 38), (cx + 16, cy - 16), (cx + 38, cy),
                (cx + 16, cy + 16), (cx, cy + 38), (cx - 16, cy + 16),
                (cx - 38, cy), (cx - 16, cy - 16)
            ], fill=(46, 44, 41, 255))
            # Quatrefoil / four-petal coin hole cutout (alpha = 0)
            r_lobe = 17
            off_lobe = 15
            for dx_l, dy_l in ((0, -off_lobe), (off_lobe, 0), (0, off_lobe), (-off_lobe, 0)):
                d.ellipse([cx + dx_l - r_lobe, cy + dy_l - r_lobe, cx + dx_l + r_lobe, cy + dy_l + r_lobe], fill=(0, 0, 0, 0))
            d.polygon([
                (cx, cy - 28), (cx + 28, cy), (cx, cy + 28), (cx - 28, cy)
            ], fill=(0, 0, 0, 0))
    # Re-apply subtle stone grain over opaque pixels
    im_arr = np.asarray(im, dtype=np.float32) / 255.0
    grain_mod = 0.86 + 0.28 * brick_noise[:, :, None]
    im_arr[:, :, :3] = np.clip(im_arr[:, :, :3] * grain_mod, 0.0, 1.0)
    im = clean_alpha_scissor(Image.fromarray((im_arr * 255).astype(np.uint8), mode="RGBA"), thresh=128)
    im.save(OUT / "brick_lattice.png")


def draw_sign_border(draw, w, h, color, inset=10, width=4):
    draw.rectangle([inset, inset, w - inset, h - inset], outline=color, width=width)
    draw.rectangle([inset + 8, inset + 8, w - inset - 8, h - inset - 8], outline=color, width=2)
    for cx, cy, sx, sy in [(inset, inset, 1, 1), (w - inset, inset, -1, 1), (inset, h - inset, 1, -1), (w - inset, h - inset, -1, -1)]:
        x0, x1 = sorted((cx, cx + sx * 18))
        y0, y1 = sorted((cy, cy + sy * 18))
        draw.rectangle([x0, y0, x1, y1], outline=color, width=2)


def build_signage_and_props():
    # 1) Teahouse horizontal wooden signboard: 茶 决 决
    w, h = 512, 160
    im = Image.new("RGB", (w, h), (42, 26, 16))
    em = Image.new("RGB", (w, h), (0, 0, 0))
    d = ImageDraw.Draw(im)
    de = ImageDraw.Draw(em)
    for y in range(h):
        sh = int(34 + 8 * math.sin(y * 0.22) + 4 * math.sin(y * 0.8))
        d.line([(0, y), (w, y)], fill=(sh + 8, max(0, sh - 2), max(0, sh - 10)))
    draw_sign_border(d, w, h, (218, 168, 78), inset=10, width=4)
    font = load_cjk_font(94)
    for ch, cx in zip(["茶", "决", "决"], [w * 0.22, w * 0.50, w * 0.78]):
        bb = d.textbbox((0, 0), ch, font=font)
        tx, ty = cx - (bb[2] - bb[0]) / 2 - bb[0], h / 2 - (bb[3] - bb[1]) / 2 - bb[1]
        d.text((tx + 2, ty + 2), ch, font=font, fill=(22, 12, 6))
        d.text((tx, ty), ch, font=font, fill=(255, 218, 118))
        de.text((tx, ty), ch, font=font, fill=(255, 188, 70))
    im.save(OUT / "sign_chajuejue_h.png")
    em.filter(ImageFilter.GaussianBlur(1.2)).save(OUT / "sign_chajuejue_h_emit.png")

    # 2) Teahouse vertical hanging banner: 茶 / 决 / 决
    w, h = 256, 512
    im = Image.new("RGB", (w, h), (242, 206, 122))
    d = ImageDraw.Draw(im)
    d.rectangle([10, 10, w - 10, h - 10], outline=(104, 58, 22), width=6)
    d.rectangle([18, 18, w - 18, h - 18], outline=(168, 112, 46), width=2)
    font_v = load_cjk_font(106)
    for i, ch in enumerate(["茶", "决", "决"]):
        bb = d.textbbox((0, 0), ch, font=font_v)
        d.text((w / 2 - (bb[2] - bb[0]) / 2 - bb[0], 96 + i * 150 - (bb[3] - bb[1]) / 2 - bb[1]), ch, font=font_v, fill=(36, 20, 10))
    im.save(OUT / "sign_chajuejue_v.png")

    # 3) Night canal glowing vertical shop sign: 甜 / 颜 / 蜜 / 屿 (f_26)
    w, h = 256, 640
    im = Image.new("RGB", (w, h), (250, 180, 44))
    em = Image.new("RGB", (w, h), (255, 164, 30))
    d, de = ImageDraw.Draw(im), ImageDraw.Draw(em)
    d.rectangle([8, 8, w - 8, h - 8], outline=(104, 36, 8), width=10)
    de.rectangle([8, 8, w - 8, h - 8], outline=(72, 24, 4), width=10)
    font_s = load_cjk_font(112)
    for i, ch in enumerate(["甜", "颜", "蜜", "屿"]):
        bb = d.textbbox((0, 0), ch, font=font_s)
        tx, ty = w / 2 - (bb[2] - bb[0]) / 2 - bb[0], 94 + i * 148 - (bb[3] - bb[1]) / 2 - bb[1]
        d.text((tx, ty), ch, font=font_s, fill=(68, 16, 6))
        de.text((tx, ty), ch, font=font_s, fill=(26, 6, 2))
    im.save(OUT / "sign_tianyan_v.png")
    em.save(OUT / "sign_tianyan_v_emit.png")

    # 4) Courtyard red cloth banner: 如 意 (f_12)
    w, h = 256, 512
    rng = np.random.default_rng(7)
    arr = np.full((h, w, 3), [184, 20, 24], dtype=np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    weave = 0.88 + 0.08 * np.sin(yy * 1.4) * np.sin(xx * 1.4) + 0.05 * np.sin(xx * 0.05) + rng.normal(0.0, 0.02, (h, w))
    im = Image.fromarray(np.clip(arr * weave[:, :, None], 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    d.rectangle([10, 10, w - 10, h - 10], outline=(128, 12, 16), width=5)
    font_r = load_cjk_font(178)
    for i, ch in enumerate(["如", "意"]):
        bb = d.textbbox((0, 0), ch, font=font_r)
        d.text((w / 2 - (bb[2] - bb[0]) / 2 - bb[0], 148 + i * 214 - (bb[3] - bb[1]) / 2 - bb[1]), ch, font=font_r, fill=(18, 12, 12))
    im.save(OUT / "banner_ruyi.png")

    # 5) Red doorway spring couplets
    for side, chars in [("left", "吉星高照"), ("right", "万事如意")]:
        w, h = 128, 512
        im = Image.new("RGB", (w, h), (176, 20, 26))
        d = ImageDraw.Draw(im)
        d.rectangle([6, 6, w - 6, h - 6], outline=(232, 182, 72), width=3)
        fc = load_cjk_font(78)
        for i, ch in enumerate(chars):
            bb = d.textbbox((0, 0), ch, font=fc)
            d.text((w / 2 - (bb[2] - bb[0]) / 2 - bb[0], 78 + i * 116 - (bb[3] - bb[1]) / 2 - bb[1]), ch, font=fc, fill=(22, 12, 10))
        im.save(OUT / f"couplet_{side}.png")

    # 6) Street shop signboards
    for fname, text in [("sign_shop_tea.png", "云间茶舍"), ("sign_shop_craft.png", "徽韵手作")]:
        w, h = 512, 144
        im = Image.new("RGB", (w, h), (44, 26, 15))
        d = ImageDraw.Draw(im)
        draw_sign_border(d, w, h, (214, 168, 78), inset=8, width=3)
        ft = load_cjk_font(72)
        bb = d.textbbox((0, 0), text, font=ft)
        d.text((w / 2 - (bb[2] - bb[0]) / 2 - bb[0], h / 2 - (bb[3] - bb[1]) / 2 - bb[1]), text, font=ft, fill=(252, 210, 104))
        im.save(OUT / fname)

    # 6b) Courtyard chalkboard easel menu (f_12 right edge)
    w, h = 256, 512
    im = Image.new("RGB", (w, h), (26, 28, 30))
    d = ImageDraw.Draw(im)
    d.rectangle([6, 6, w - 6, h - 6], outline=(78, 52, 32), width=10)
    d.rectangle([20, 20, w - 20, h - 20], outline=(185, 178, 162), width=2)
    f_cb_title = load_cjk_font(44)
    f_cb_item = load_cjk_font(34)
    for txt, ty, fnt, col in [
        ("柿子小院", 58, f_cb_title, (242, 224, 186)),
        ("桂花乌龙", 145, f_cb_item, (224, 224, 220)),
        ("徽州毛峰", 215, f_cb_item, (224, 224, 220)),
        ("红糖糍粑", 285, f_cb_item, (224, 224, 220)),
        ("晚风茶歇", 370, f_cb_item, (236, 176, 134)),
    ]:
        bb = d.textbbox((0, 0), txt, font=fnt)
        d.text((w / 2 - (bb[2] - bb[0]) / 2 - bb[0], ty), txt, font=fnt, fill=col)
    im.save(OUT / "chalkboard_menu.png")

    # 7) 4.1.2 Crisp ink-grey Huizhou carved stucco relief medallion (256x256 RGB, f_17/f_20)
    w, h = 256, 256
    noise_m = tileable_fbm(w, seed=601, min_freq=4, max_freq=32)
    bg = np.stack([
        0.79 - 0.05 * noise_m,
        0.76 - 0.05 * noise_m,
        0.70 - 0.05 * noise_m,
    ], axis=2)
    im = Image.fromarray(np.clip(bg * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    cx, cy = w / 2, h / 2
    ink_dark = (74, 70, 66)
    ink_mid = (102, 96, 90)
    ink_light = (224, 218, 206)
    # Recessed outer concentric carved stone/stucco rings
    d.ellipse([14, 14, w - 14, h - 14], outline=ink_dark, width=6)
    d.ellipse([22, 22, w - 22, h - 22], outline=ink_light, width=2)
    d.ellipse([28, 28, w - 28, h - 28], outline=ink_mid, width=4)
    # Key-fret / pearl bead ring (16 beads)
    for k in range(16):
        ang = k * 2 * math.pi / 16.0
        bx, by = cx + math.cos(ang) * 86, cy + math.sin(ang) * 86
        d.ellipse([bx - 5, by - 5, bx + 5, by + 5], fill=ink_mid, outline=ink_dark, width=1)
    d.ellipse([48, 48, w - 48, h - 48], outline=ink_dark, width=3)
    # 8 carved lotus petals with highlight & ink shadow relief
    for k in range(8):
        ang = k * math.pi / 4.0
        ang_l = ang - 0.24
        ang_r = ang + 0.24
        p_tip = (cx + math.cos(ang) * 72, cy + math.sin(ang) * 72)
        p_l = (cx + math.cos(ang_l) * 44, cy + math.sin(ang_l) * 44)
        p_r = (cx + math.cos(ang_r) * 44, cy + math.sin(ang_r) * 44)
        p_base = (cx + math.cos(ang) * 24, cy + math.sin(ang) * 24)
        d.polygon([p_base, p_l, p_tip, p_r], fill=(176, 168, 156), outline=ink_dark)
        d.line([p_base, p_tip], fill=ink_mid, width=2)
    # 4 corner scroll flourishes tucked cleanly in square spandrels outside circle
    for sx_c, sy_c, a0, a1 in [
        (30, 30, 0, 270), (w - 30, 30, 90, 360),
        (w - 30, h - 30, 180, 90), (30, h - 30, 270, 180),
    ]:
        d.arc([sx_c - 14, sy_c - 14, sx_c + 14, sy_c + 14], a0, a1, fill=ink_mid, width=3)
        d.ellipse([sx_c - 3, sy_c - 3, sx_c + 3, sy_c + 3], fill=ink_dark)
    # Central auspicious Shou / peony heart
    d.ellipse([cx - 26, cy - 26, cx + 26, cy + 26], fill=(186, 178, 164), outline=ink_dark, width=4)
    d.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], outline=ink_mid, width=3)
    d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=ink_dark)
    im.filter(ImageFilter.GaussianBlur(0.35)).save(OUT / "huizhou_medallion.png")

    # 7b) Crisp ink-grey Huizhou carved stucco gable/lunette frieze (512x256 RGB, f_17/f_20/f_26)
    fw, fh = 512, 256
    f_noise = tileable_fbm(512, seed=605, min_freq=4, max_freq=32)[:fh, :fw]
    f_bg = np.stack([0.81 - 0.06 * f_noise, 0.78 - 0.06 * f_noise, 0.73 - 0.06 * f_noise], axis=2)
    fim = Image.fromarray(np.clip(f_bg * 255, 0, 255).astype(np.uint8))
    fd = ImageDraw.Draw(fim)
    # Traditional Hui-style border frame
    fd.rectangle([8, 8, fw - 9, fh - 9], outline=(76, 72, 68), width=5)
    fd.rectangle([18, 18, fw - 19, fh - 19], outline=(108, 102, 95), width=2)
    # Smooth organic ink-wash layered Jiangnan misty mountain silhouettes
    far_ridge = []
    for ix in range(24, fw - 23, 8):
        t = (ix - 24) / float(fw - 48)
        y_r = 166 - 68 * math.sin(t * math.pi) - 24 * math.sin(t * math.pi * 3.0 - 0.5) - 10 * math.cos(t * math.pi * 7.0)
        far_ridge.append((ix, y_r))
    fd.polygon(far_ridge + [(fw - 24, 232), (24, 232)], fill=(170, 164, 154))
    fd.line(far_ridge, fill=(104, 98, 92), width=3)

    near_ridge = []
    for ix in range(24, fw - 23, 8):
        t = (ix - 24) / float(fw - 48)
        y_r = min(226.0, 192 - 28 * math.sin(t * math.pi * 2.2 + 0.4) - 12 * math.cos(t * math.pi * 5.0))
        near_ridge.append((ix, y_r))
    fd.polygon(near_ridge + [(fw - 24, 232), (24, 232)], fill=(142, 136, 128))
    fd.line(near_ridge, fill=(76, 72, 68), width=3)

    # Stylized cloud scrolls
    for cx_s, cy_s, r_s in [(116, 62, 22), (392, 56, 20), (256, 46, 18)]:
        fd.arc([cx_s - r_s, cy_s - r_s // 2, cx_s + r_s, cy_s + r_s // 2], 180, 360, fill=(104, 98, 92), width=3)
        fd.arc([cx_s - r_s * 1.4, cy_s - 4, cx_s - 2, cy_s + r_s // 2], 160, 350, fill=(112, 106, 98), width=2)
    # Gnarled plum branches & carved 5-petal stucco blossoms on left/right corners
    fd.line([(28, 212), (76, 174), (118, 154), (154, 146)], fill=(66, 62, 58), width=4)
    fd.line([(90, 166), (110, 132)], fill=(66, 62, 58), width=3)
    fd.line([(fw - 28, 210), (fw - 78, 170), (fw - 122, 150), (fw - 154, 142)], fill=(66, 62, 58), width=4)
    fd.line([(fw - 92, 162), (fw - 114, 128)], fill=(66, 62, 58), width=3)
    for bx, by in [(112, 130), (138, 148), (156, 144), (fw - 116, 126), (fw - 138, 146), (fw - 156, 140)]:
        for pk in range(5):
            pa = pk * 2 * math.pi / 5.0
            fd.ellipse([bx + math.cos(pa) * 5 - 3, by + math.sin(pa) * 5 - 3,
                        bx + math.cos(pa) * 5 + 3, by + math.sin(pa) * 5 + 3], fill=(166, 160, 150), outline=(74, 70, 66), width=1)
        fd.ellipse([bx - 2, by - 2, bx + 2, by + 2], fill=(82, 78, 72))
    fim.filter(ImageFilter.GaussianBlur(0.4)).save(OUT / "huizhou_frieze.png")

    # 8) Authentic bamboo oiled-paper umbrella texture (f_12!) — 28 radiating bamboo ribs
    w, h = 512, 512
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32) - w / 2
    rad = np.sqrt(xx * xx + yy * yy) / (w / 2)
    base_u = np.clip(0.92 - rad * 0.24, 0.45, 1.0)
    arr = np.stack([base_u * 0.88, base_u * 0.68, base_u * 0.38], axis=2)
    ring = np.exp(-((rad - 0.78) / 0.045) ** 2)
    arr[:, :, 0] = arr[:, :, 0] * (1 - ring * 0.4) + ring * 0.52
    arr[:, :, 1] *= (1 - ring * 0.55)
    arr[:, :, 2] *= (1 - ring * 0.60)
    im = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for k in range(28):
        ang = k * 2 * math.pi / 28.0
        d.line([(w / 2, h / 2), (w / 2 + math.cos(ang) * 254, h / 2 + math.sin(ang) * 254)], fill=(96, 62, 32), width=3)
    d.ellipse([w / 2 - 28, h / 2 - 28, w / 2 + 28, h / 2 + 28], fill=(118, 42, 24), outline=(72, 38, 18), width=4)
    im.save(OUT / "umbrella_oilpaper.png")

    # 9) 4.1.10 Hanging glowing cloud/flower poem pendant + vertical 江南夜色 calligraphy (256x512 RGBA, f_26!)
    w, h = 256, 512
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = w / 2
    # Auspicious cloud / lotus finial cap at top
    d.line([(cx, 4), (cx, 38)], fill=(180, 134, 68, 255), width=4)
    d.ellipse([cx - 34, 24, cx + 34, 62], fill=(255, 244, 210, 255), outline=(224, 178, 98, 255), width=4)
    d.ellipse([cx - 52, 38, cx - 14, 72], fill=(255, 244, 210, 255), outline=(224, 178, 98, 255), width=3)
    d.ellipse([cx + 14, 38, cx + 52, 72], fill=(255, 244, 210, 255), outline=(224, 178, 98, 255), width=3)
    # Main luminous scalloped cloud-scroll lantern body
    d.rounded_rectangle([42, 46, w - 42, h - 56], radius=56, fill=(255, 242, 204, 255), outline=(226, 178, 96, 255), width=5)
    # Bottom flower-petal cloud tail
    d.ellipse([cx - 46, h - 86, cx - 8, h - 46], fill=(255, 242, 204, 255), outline=(226, 178, 96, 255), width=3)
    d.ellipse([cx + 8, h - 86, cx + 46, h - 46], fill=(255, 242, 204, 255), outline=(226, 178, 96, 255), width=3)
    d.ellipse([cx - 26, h - 78, cx + 26, h - 28], fill=(255, 242, 204, 255), outline=(226, 178, 96, 255), width=4)
    # Fill interior clean to hide overlapping inner outlines + add radial warm paper glow
    d.rounded_rectangle([47, 51, w - 47, h - 61], radius=51, fill=(255, 246, 218, 255))
    arr_p = np.asarray(im, dtype=np.float32)
    yy_p, xx_p = np.mgrid[0:h, 0:w].astype(np.float32)
    glow_r = np.hypot((xx_p - cx) / 90.0, (yy_p - h * 0.48) / 210.0)
    warm_fall = np.clip(1.0 - 0.14 * (glow_r ** 1.6), 0.78, 1.0)
    arr_p[:, :, 0] = np.clip(arr_p[:, :, 0] * np.where(arr_p[:, :, 3] > 0, 1.0, 1.0), 0, 255)
    arr_p[:, :, 1] = np.clip(arr_p[:, :, 1] * warm_fall, 0, 255)
    arr_p[:, :, 2] = np.clip(arr_p[:, :, 2] * (warm_fall ** 1.5), 0, 255)
    im = Image.fromarray(arr_p.astype(np.uint8), mode="RGBA")
    d = ImageDraw.Draw(im)
    # Inner gold hairline border
    d.rounded_rectangle([54, 62, w - 54, h - 72], radius=44, outline=(214, 166, 86, 230), width=2)
    # Bottom hanging silk tassel
    d.line([(cx, h - 28), (cx, h - 2)], fill=(214, 72, 48, 255), width=4)
    # Crisp calligraphy: 江南夜色
    fp = load_cjk_font(62)
    for i, ch in enumerate(["江", "南", "夜", "色"]):
        bb = d.textbbox((0, 0), ch, font=fp)
        d.text((cx - (bb[2] - bb[0]) / 2 - bb[0], 112 + i * 80 - (bb[3] - bb[1]) / 2 - bb[1]),
               ch, font=fp, fill=(84, 44, 18, 255))
    # Tiny vermilion artist seal stamp at bottom-right of text
    d.rectangle([cx + 28, h - 102, cx + 46, h - 84], fill=(188, 36, 28, 255))
    im = clean_alpha_scissor(im, thresh=110)
    im.save(OUT / "poem_pendant.png")


def build_botanical_and_lanterns():
    rng = random.Random(303)

    # 1) 4.1.6 High-density feathery weeping willow curtain (512x1024 RGBA — alpha_scissor clean, f_24!)
    w, h = 512, 1024
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for stem_i in range(22):
        sx = 14 + stem_i * 23 + rng.randint(-7, 7)
        sway = rng.uniform(-18, 18)
        end_y = int(h * rng.uniform(0.68, 0.99))
        pts = []
        for s in range(42):
            t = s / 41.0
            px = sx + math.sin(t * math.pi * 1.65 + stem_i * 0.58) * sway
            py = 2 + t * end_y
            pts.append((px, py))
        d.line(pts, fill=(64, 74, 34, 255), width=2)
        for s in range(1, 40):
            px, py = pts[s]
            for side in (-1, 1):
                if rng.random() < 0.14:
                    continue
                llen = rng.uniform(24, 48)
                ang = math.pi * 0.5 + side * rng.uniform(0.15, 0.44)
                ex = px + math.cos(ang) * llen
                ey = py + math.sin(ang) * llen
                nx, ny = -math.sin(ang), math.cos(ang)
                lw = rng.uniform(2.5, 4.0)
                poly = [
                    (px, py),
                    (px + (ex - px) * 0.28 + nx * lw, py + (ey - py) * 0.28 + ny * lw),
                    (ex, ey),
                    (px + (ex - px) * 0.28 - nx * lw, py + (ey - py) * 0.28 - ny * lw),
                ]
                tone = rng.random()
                if tone < 0.45:
                    # Deep olive sage
                    col = (rng.randint(62, 88), rng.randint(86, 118), rng.randint(28, 44), 255)
                elif tone < 0.82:
                    # Fresh willow green
                    col = (rng.randint(84, 114), rng.randint(112, 146), rng.randint(34, 54), 255)
                else:
                    # Warm sunlit autumn-gold willow tips
                    col = (rng.randint(122, 156), rng.randint(128, 156), rng.randint(38, 56), 255)
                d.polygon(poly, fill=col)
    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "willow_frond.png")

    # 2) 4.1.6 High-density botanically layered leaf cluster (512x512 RGBA — alpha_scissor clean)
    rng = random.Random(404)
    w, h = 512, 512
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(280):
        ar = rng.uniform(0, 2 * math.pi)
        rad = (rng.random() ** 0.58) * 214
        cx, cy = w / 2 + math.cos(ar) * rad, h / 2 + math.sin(ar) * rad
        ang = rng.uniform(0, 2 * math.pi)
        llen = rng.uniform(28, 58)
        lw = rng.uniform(11, 21)
        ex, ey = cx + math.cos(ang) * llen, cy + math.sin(ang) * llen
        nx, ny = -math.sin(ang), math.cos(ang)
        poly = [
            (cx - (ex - cx) * 0.25, cy - (ey - cy) * 0.25),
            (cx + (ex - cx) * 0.22 + nx * lw, cy + (ey - cy) * 0.22 + ny * lw),
            (ex, ey),
            (cx + (ex - cx) * 0.22 - nx * lw, cy + (ey - cy) * 0.22 - ny * lw),
        ]
        depth_shade = 0.56 + 0.62 * (rad / 214.0) * rng.uniform(0.75, 1.18)
        warm_gold = 1.0 + (0.28 if (rad > 140 and rng.random() < 0.25) else 0.0)
        col = (
            int(np.clip(52 * depth_shade * warm_gold, 16, 148)),
            int(np.clip(84 * depth_shade * (0.95 + 0.08 * warm_gold), 28, 174)),
            int(np.clip(34 * depth_shade, 10, 76)),
            255,
        )
        d.polygon(poly, fill=col)
        # Midrib leaf vein
        d.line([(cx, cy), (ex * 0.85 + cx * 0.15, ey * 0.85 + cy * 0.15)],
               fill=(min(255, col[0] + 18), min(255, col[1] + 22), min(255, col[2] + 10), 255), width=1)
    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "leaf_cluster.png")

    # 3) 4.1.7 Lush botanical crimson/rose/peach 5-petal blossom cluster (512x512 RGBA, f_24 & f_26!)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Dense dark green foliage backing leaves
    for _ in range(115):
        ar = rng.uniform(0, 2 * math.pi)
        rad = (rng.random() ** 0.65) * 204
        cx, cy = w / 2 + math.cos(ar) * rad, h / 2 + math.sin(ar) * rad
        ang = rng.uniform(0, 2 * math.pi)
        llen = rng.uniform(28, 46)
        lw = rng.uniform(12, 19)
        ex, ey = cx + math.cos(ang) * llen, cy + math.sin(ang) * llen
        nx, ny = -math.sin(ang), math.cos(ang)
        lcol = (rng.randint(24, 46), rng.randint(52, 82), rng.randint(20, 36), 255)
        d.polygon([
            (cx - (ex - cx) * 0.3, cy - (ey - cy) * 0.3),
            (cx + (ex - cx) * 0.25 + nx * lw, cy + (ey - cy) * 0.25 + ny * lw),
            (ex, ey),
            (cx + (ex - cx) * 0.25 - nx * lw, cy + (ey - cy) * 0.25 - ny * lw),
        ], fill=lcol)
    # Layered 5-petal crimson, rose, and peach blossoms
    for _ in range(135):
        ar = rng.uniform(0, 2 * math.pi)
        rad = (rng.random() ** 0.62) * 202
        cx, cy = w / 2 + math.cos(ar) * rad, h / 2 + math.sin(ar) * rad
        pr = rng.uniform(13, 25)
        tone = rng.random()
        if tone < 0.45:
            pcol = (rng.randint(196, 236), rng.randint(20, 48), rng.randint(46, 78), 255)
            p_in = (min(255, pcol[0] + 20), min(255, pcol[1] + 34), min(255, pcol[2] + 30), 255)
        elif tone < 0.78:
            pcol = (rng.randint(226, 252), rng.randint(68, 114), rng.randint(94, 138), 255)
            p_in = (255, min(255, pcol[1] + 38), min(255, pcol[2] + 36), 255)
        else:
            pcol = (rng.randint(244, 255), rng.randint(128, 168), rng.randint(132, 168), 255)
            p_in = (255, 206, 200, 255)
        rot_p = rng.uniform(0, 2 * math.pi)
        for k in range(5):
            pa = rot_p + k * 2 * math.pi / 5.0 + rng.uniform(-0.1, 0.1)
            px, py = cx + math.cos(pa) * pr * 0.56, cy + math.sin(pa) * pr * 0.56
            d.ellipse([px - pr * 0.48, py - pr * 0.48, px + pr * 0.48, py + pr * 0.48], fill=pcol)
            # Inner petal highlight
            px2, py2 = cx + math.cos(pa) * pr * 0.34, cy + math.sin(pa) * pr * 0.34
            d.ellipse([px2 - pr * 0.25, py2 - pr * 0.25, px2 + pr * 0.25, py2 + pr * 0.25], fill=p_in)
        d.ellipse([cx - 4.5, cy - 4.5, cx + 4.5, cy + 4.5], fill=(248, 204, 78, 255))
        d.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=(214, 122, 24, 255))
    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "flower_cluster_red.png")

    # 4) 4.1.8 Cupped radial-veined dusty-sage lotus pad (512x512 RGBA, f_24!)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = w / 2, h / 2
    pts = []
    for k in range(96):
        ang = k * 2 * math.pi / 96.0
        if abs(ang) < 0.11 or abs(ang - 2 * math.pi) < 0.11:
            r = 26
        else:
            r = 226 + 13 * math.sin(ang * 12.0) + 6 * math.cos(ang * 23.0)
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    d.polygon(pts, fill=(64, 92, 50, 255))
    # Radial cupped shading (darker center hollow, sunlit sage outer curl, russet rim)
    arr_l = np.asarray(im, dtype=np.float32)
    yy_l, xx_l = np.mgrid[0:h, 0:w].astype(np.float32)
    dist_l = np.hypot(xx_l - cx, yy_l - cy) / 236.0
    cup_shade = 0.72 + 0.36 * (dist_l ** 1.15)
    mottle_l = tileable_fbm(w, seed=701, min_freq=3, max_freq=18)
    arr_l[:, :, 0] = np.clip(arr_l[:, :, 0] * cup_shade * (0.86 + 0.28 * mottle_l), 0, 255)
    arr_l[:, :, 1] = np.clip(arr_l[:, :, 1] * cup_shade * (0.88 + 0.24 * mottle_l), 0, 255)
    arr_l[:, :, 2] = np.clip(arr_l[:, :, 2] * cup_shade * (0.84 + 0.20 * mottle_l), 0, 255)
    im = Image.fromarray(arr_l.astype(np.uint8), mode="RGBA")
    d = ImageDraw.Draw(im)
    d.line(pts + [pts[0]], fill=(98, 92, 52, 255), width=5)
    for k in range(22):
        ang = 0.24 + k * (2 * math.pi - 0.48) / 21.0
        vx, vy = cx + math.cos(ang) * 198, cy + math.sin(ang) * 198
        d.line([(cx, cy), (vx, vy)], fill=(106, 134, 80, 255), width=3)
        # Forked secondary veins staying well inside pad perimeter
        for s_ang in (-0.09, 0.09):
            a_f = max(0.18, min(2 * math.pi - 0.18, ang + s_ang))
            mx, my = cx + math.cos(ang) * 132, cy + math.sin(ang) * 132
            fx, fy = cx + math.cos(a_f) * 192, cy + math.sin(a_f) * 192
            d.line([(mx, my), (fx, fy)], fill=(96, 122, 72, 255), width=2)
    d.ellipse([cx - 18, cy - 18, cx + 18, cy + 18], fill=(124, 144, 88, 255), outline=(88, 106, 62, 255), width=2)
    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "lotus_leaf.png")

    # 4b) 4.1.8 NEW Delicate multi-petal crimson/rose lotus bloom card (512x512 RGBA, f_24!)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    bcx, bcy = w / 2, int(h * 0.78)
    # Short green receptacle / stem base
    d.polygon([(bcx - 16, bcy + 8), (bcx + 16, bcy + 8), (bcx + 8, h - 10), (bcx - 8, h - 10)], fill=(68, 94, 48, 255))
    d.ellipse([bcx - 36, bcy - 14, bcx + 36, bcy + 20], fill=(76, 104, 52, 255))

    def draw_petal(ang_deg, length, width, col_base, col_tip, col_edge):
        rad_a = math.radians(ang_deg)
        ux, uy = math.sin(rad_a), -math.cos(rad_a)
        nx, ny = math.cos(rad_a), math.sin(rad_a)
        pts_p = []
        steps = 16
        for i in range(steps + 1):
            t = i / steps
            w_t = math.sin(t * math.pi) ** 0.78 * width * (1.0 - 0.18 * t)
            pts_p.append((bcx + ux * length * t + nx * w_t, bcy + uy * length * t + ny * w_t))
        for i in range(steps, -1, -1):
            t = i / steps
            w_t = math.sin(t * math.pi) ** 0.78 * width * (1.0 - 0.18 * t)
            pts_p.append((bcx + ux * length * t - nx * w_t, bcy + uy * length * t - ny * w_t))
        d.polygon(pts_p, fill=col_base, outline=col_edge)
        # Inner luminous gradient petal core + delicate tip tint
        pts_in = []
        for i in range(steps + 1):
            t = i / steps
            w_t = math.sin(t * math.pi) ** 0.85 * width * 0.56
            pts_in.append((bcx + ux * length * (0.12 + 0.82 * t) + nx * w_t, bcy + uy * length * (0.12 + 0.82 * t) + ny * w_t))
        for i in range(steps, -1, -1):
            t = i / steps
            w_t = math.sin(t * math.pi) ** 0.85 * width * 0.56
            pts_in.append((bcx + ux * length * (0.12 + 0.82 * t) - nx * w_t, bcy + uy * length * (0.12 + 0.82 * t) - ny * w_t))
        d.polygon(pts_in, fill=col_tip)
        # Delicate vertical petal veins
        d.line([(bcx + ux * 20, bcy + uy * 20), (bcx + ux * (length * 0.88), bcy + uy * (length * 0.88))],
               fill=col_edge, width=2)

    # Back/outer wide splayed crimson petals
    for a_deg, ln, wd in [(-56, 225, 62), (56, 225, 62), (-36, 265, 66), (36, 265, 66)]:
        draw_petal(a_deg, ln, wd, (196, 36, 72, 255), (228, 68, 102, 255), (154, 22, 54, 255))
    # Golden stamen crown peeking behind inner cup
    for s_i in range(-5, 6):
        sa = math.radians(s_i * 5.2)
        sx, sy = bcx + math.sin(sa) * 195, bcy - math.cos(sa) * 195
        d.line([(bcx, bcy - 40), (sx, sy)], fill=(238, 186, 52, 255), width=3)
        d.ellipse([sx - 6, sy - 6, sx + 6, sy + 6], fill=(255, 218, 78, 255))
    # Mid-layer rose-pink petals
    for a_deg, ln, wd in [(-22, 290, 64), (22, 290, 64), (-9, 312, 62), (9, 312, 62)]:
        draw_petal(a_deg, ln, wd, (226, 74, 110, 255), (246, 134, 162, 255), (186, 44, 80, 255))
    # Center foreground cupped blush-rose petal
    draw_petal(0, 285, 68, (238, 102, 136, 255), (255, 178, 198, 255), (206, 62, 98, 255))
    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "lotus_bloom.png")

    # 5) 4.1.5 Richer carp_lantern.png (512x256 RGB)
    # UV layout in build_huizhou_town.py:
    #   u = x/512: 0=nose, 1=tail
    #   v_blender = 1 - y/256 = iv/8:
    #     y=256/0 -> a=0 (right flank), y=192 -> a=pi/2 (TOP dorsal),
    #     y=128   -> a=pi (left flank), y=64  -> a=3pi/2 (BOTTOM white belly!)
    cw, ch = 512, 256
    yy_c, xx_c = np.mgrid[0:ch, 0:cw].astype(np.float32)
    u_c = xx_c / cw
    v_bl = 1.0 - (yy_c / ch)
    a_circ = v_bl * (2.0 * math.pi)
    # sin(a_circ) = +1 at dorsal (y=192), -1 at belly (y=64), 0 on flanks (y=128 and y=0/256)
    s_elev = np.sin(a_circ)
    belly_w = np.clip((-s_elev - 0.35) / 0.65, 0.0, 1.0) ** 1.35
    dorsal_w = np.clip((s_elev + 0.15) / 1.15, 0.0, 1.0)

    # Crimson dorsal -> fiery orange-gold flanks -> crisp cream-white belly
    r_ch = 0.96 - 0.14 * dorsal_w + 0.04 * belly_w
    g_ch = 0.56 - 0.38 * dorsal_w + 0.42 * belly_w
    b_ch = 0.16 - 0.10 * dorsal_w + 0.78 * belly_w

    # Subtle internal lantern paper warm glow along body core
    core_glow = np.exp(-((u_c - 0.42) / 0.36) ** 2) * 0.08
    arr_c = np.stack([r_ch + core_glow, g_ch + core_glow * 0.85, b_ch + core_glow * 0.4], axis=2)
    im = Image.fromarray(np.clip(arr_c * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)

    # Layered gold-edged crimson scales overlapping continuously across body (u in 0.24..0.96)
    for col in range(5, 22):
        rx = col * 23
        for row in range(16):
            ry = int((row + 0.5 * (col % 2)) * ch / 16)
            # Check vertical angle at ry to soften scales on white belly
            va = (1.0 - ry / ch) * 2.0 * math.pi
            if math.sin(va) < -0.64:
                continue
            d.arc([rx - 18, ry - 14, rx + 18, ry + 14], 275, 85, fill=(255, 224, 128), width=3)
            d.arc([rx - 16, ry - 12, rx + 16, ry + 12], 280, 80, fill=(138, 28, 14), width=1)

    # Head details (u < 0.24): crimson face, gill curve, expressive eyes & flowing gold whiskers on BOTH flanks!
    # Left flank at y=128 (a=pi), Right flank wraps at y=0 and y=256 (a=0/2pi)
    for flank_y, sign_dorsal in [(128, +1), (0, -1), (256, -1)]:
        # Note: near y=128, increasing y decreases v_bl -> moves toward dorsal (+64? wait: y=192 is dorsal, so +y is dorsal!)
        # Near y=0/256, decreasing y from 256 (toward 192) moves toward dorsal (-y is dorsal!).
        eye_y = flank_y + sign_dorsal * 16
        # Curved gill plate line separating head from scaled torso
        d.arc([78, flank_y - 44, 126, flank_y + 44], 285, 75, fill=(116, 22, 12), width=4)
        d.arc([82, flank_y - 42, 128, flank_y + 42], 290, 70, fill=(255, 214, 108), width=2)
        # Expressive painted carp eye
        d.ellipse([48, eye_y - 16, 80, eye_y + 16], fill=(252, 246, 228), outline=(32, 14, 10), width=3)
        d.ellipse([56, eye_y - 9, 72, eye_y + 9], fill=(20, 12, 12))
        d.ellipse([60, eye_y - 5, 65, eye_y], fill=(255, 255, 255))
        # Flowing golden-amber whiskers curling back from snout
        d.line([(16, flank_y - sign_dorsal * 6), (34, flank_y - sign_dorsal * 18), (64, flank_y - sign_dorsal * 24)],
               fill=(255, 216, 102), width=3)
        d.line([(14, flank_y + sign_dorsal * 2), (38, flank_y - sign_dorsal * 6), (72, flank_y - sign_dorsal * 12)],
               fill=(136, 30, 14), width=2)

    # Dark bamboo structural lantern ribs (circumferential bands along u)
    for rx in range(36, cw, 44):
        d.line([(rx, 0), (rx, ch)], fill=(112, 24, 14), width=2)
    im.save(OUT / "carp_lantern.png")

    # 6) 4.1.9 Richer warm tea-room fretwork window screen (512x512 RGB, f_22!)
    w, h = 512, 512
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32) / 511.0
    # Layered warm glowing paper/lantern interior depth
    dist_c = np.hypot((xx - 0.50) * 1.0, (yy - 0.44) * 1.1)
    # Soft warm interior hanging lantern orb glow + warm ceiling wash
    orb1 = np.exp(-(((xx - 0.50) / 0.16) ** 2 + ((yy - 0.34) / 0.16) ** 2)) * 0.25
    orb2 = np.exp(-(((xx - 0.24) / 0.13) ** 2 + ((yy - 0.38) / 0.13) ** 2)) * 0.12
    orb3 = np.exp(-(((xx - 0.76) / 0.13) ** 2 + ((yy - 0.38) / 0.13) ** 2)) * 0.12
    r = np.clip(0.98 - dist_c * 0.34 + orb1 + orb2 + orb3, 0.54, 1.0)
    g = np.clip(0.76 - dist_c * 0.46 + (orb1 + orb2 + orb3) * 0.85, 0.32, 0.94)
    b = np.clip(0.32 - dist_c * 0.30 + orb1 * 0.45, 0.08, 0.52)
    # Soft interior furniture / tea-counter & vertical pillar silhouettes for realistic room depth
    sil = np.ones((h, w), dtype=np.float32)
    sil = np.where((yy > 0.70) & (np.abs(xx - 0.5) < 0.38), 0.62, sil)
    sil = np.where((yy > 0.54) & (yy <= 0.70) & (np.abs(xx - 0.28) < 0.08), 0.74, sil)
    sil = np.where((yy > 0.54) & (yy <= 0.70) & (np.abs(xx - 0.72) < 0.08), 0.74, sil)
    arr = np.stack([r, g, b], axis=2) * sil[:, :, None]
    im = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    wc = (38, 20, 12)
    wc_hi = (74, 42, 22)
    # Outer heavy Huizhou door stiles & rails
    d.rectangle([0, 0, w - 1, h - 1], outline=wc, width=22)
    d.rectangle([16, 16, w - 17, h - 17], outline=wc_hi, width=3)
    # Central double-door meeting stile
    d.line([(w // 2, 0), (w // 2, h)], fill=wc, width=16)
    # Fine grid mullions
    for step in range(64, w, 64):
        d.line([(step, 0), (step, h)], fill=wc, width=7)
        d.line([(0, step), (w, step)], fill=wc, width=7)
    # Intricate traditional Huizhou interlocking 回字纹 / diamond lattice in each half-door panel
    for half_x0 in (24, w // 2 + 12):
        pw = w // 2 - 36
        d.rectangle([half_x0, 28, half_x0 + pw, h - 28], outline=wc, width=10)
        d.rectangle([half_x0 + 36, 72, half_x0 + pw - 36, h - 72], outline=wc, width=8)
        d.rectangle([half_x0 + 72, 128, half_x0 + pw - 72, h - 128], outline=wc, width=7)
        # Corner stepped Hui-fret notches
        for cy_c in (28, h - 76):
            for cx_c in (half_x0, half_x0 + pw - 48):
                d.rectangle([cx_c, cy_c, cx_c + 48, cy_c + 48], outline=wc, width=6)
    im.save(OUT / "window_glow_fret.png")

    # 7) Rich crimson silk lantern rib texture (256x128 RGB)
    w, h = 256, 128
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rib = 0.82 + 0.18 * np.abs(np.sin(xx / w * math.pi * 18.0))
    vfade = 0.68 + 0.32 * np.sin(yy / h * math.pi)
    arr = np.stack([np.clip(0.96 * rib * vfade, 0, 1), np.clip(0.14 * rib * vfade + 0.08 * (1 - np.abs(yy / h - 0.5) * 2), 0, 1), np.clip(0.08 * rib * vfade, 0, 1)], axis=2)
    save_rgb(arr, "lantern_red.png")

    # 8) 4.1.11 NEW Climbing autumn crimson/olive courtyard ivy & window vines (512x512 RGBA, f_09 & f_12!)
    rng_ivy = random.Random(818)
    iw, ih = 512, 512
    im = Image.new("RGBA", (iw, ih), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def draw_ivy_leaf(cx, cy, ang, sz, col_fill, col_vein):
        # 3-lobed Boston ivy / 爬山虎 leaf silhouette
        c, s = math.cos(ang), math.sin(ang)
        pts_rel = [
            (0.0, -0.15), (-0.55, -0.35), (-0.85, 0.10), (-0.42, 0.28),
            (-0.48, 0.62), (0.0, 1.00), (0.48, 0.62), (0.42, 0.28),
            (0.85, 0.10), (0.55, -0.35),
        ]
        pts = [(cx + (px * c - py * s) * sz, cy + (px * s + py * c) * sz) for px, py in pts_rel]
        d.polygon(pts, fill=col_fill)
        d.line([(cx, cy), (cx - s * sz * 0.82, cy + c * sz * 0.82)], fill=col_vein, width=2)
        d.line([(cx, cy), (cx + (-0.62 * c - 0.10 * s) * sz, cy + (-0.62 * s + 0.10 * c) * sz)], fill=col_vein, width=1)
        d.line([(cx, cy), (cx + (0.62 * c - 0.10 * s) * sz, cy + (0.62 * s + 0.10 * c) * sz)], fill=col_vein, width=1)

    # Branching woody trailing tendrils radiating from top/left
    tendrils = []
    for t_i in range(11):
        sx = 48 + t_i * 40 + rng_ivy.randint(-18, 18)
        sy = rng_ivy.randint(8, 72)
        cur_x, cur_y = float(sx), float(sy)
        ang_t = math.pi * 0.5 + rng_ivy.uniform(-0.42, 0.42)
        pts_stem = [(cur_x, cur_y)]
        for seg in range(16):
            ang_t += rng_ivy.uniform(-0.28, 0.28)
            step = rng_ivy.uniform(18, 30)
            cur_x += math.cos(ang_t) * step
            cur_y += math.sin(ang_t) * step
            pts_stem.append((cur_x, cur_y))
            tendrils.append((cur_x, cur_y, ang_t))
        d.line(pts_stem, fill=(74, 48, 32, 255), width=3)

    # Dense autumn crimson, burnt-sienna, russet & olive-green ivy leaves along tendrils
    for lx, ly, lang in tendrils:
        for _ in range(rng_ivy.randint(2, 4)):
            ox = lx + rng_ivy.uniform(-22, 22)
            oy = ly + rng_ivy.uniform(-18, 18)
            if not (16 < ox < iw - 16 and 16 < oy < ih - 16):
                continue
            sz = rng_ivy.uniform(18, 34)
            leaf_ang = lang + rng_ivy.uniform(-1.1, 1.1) - math.pi * 0.5
            tone = rng_ivy.random()
            if tone < 0.46:
                # Autumn crimson / scarlet 爬山虎
                col = (rng_ivy.randint(172, 224), rng_ivy.randint(32, 62), rng_ivy.randint(28, 46), 255)
                vcol = (232, 108, 72, 255)
            elif tone < 0.72:
                # Burnt orange / amber-russet
                col = (rng_ivy.randint(186, 226), rng_ivy.randint(76, 118), rng_ivy.randint(26, 44), 255)
                vcol = (242, 152, 74, 255)
            else:
                # Deep olive / moss green
                col = (rng_ivy.randint(58, 92), rng_ivy.randint(76, 108), rng_ivy.randint(30, 48), 255)
                vcol = (112, 134, 62, 255)
            draw_ivy_leaf(ox, oy, leaf_ang, sz, col, vcol)

    # Accent hanging red vine blossoms (for f_09 window frame & courtyard vine!)
    for _ in range(18):
        fx, fy, _ = rng_ivy.choice(tendrils)
        fx += rng_ivy.uniform(-16, 16)
        fy += rng_ivy.uniform(-16, 16)
        if not (24 < fx < iw - 24 and 24 < fy < ih - 24):
            continue
        pr = rng_ivy.uniform(10, 17)
        for k in range(5):
            pa = k * 2 * math.pi / 5.0
            px, py = fx + math.cos(pa) * pr * 0.52, fy + math.sin(pa) * pr * 0.52
            d.ellipse([px - pr * 0.45, py - pr * 0.45, px + pr * 0.45, py + pr * 0.45],
                      fill=(rng_ivy.randint(205, 240), rng_ivy.randint(24, 52), rng_ivy.randint(36, 62), 255))
        d.ellipse([fx - 3, fy - 3, fx + 3, fy + 3], fill=(246, 198, 64, 255))

    im = clean_alpha_scissor(im, thresh=100)
    im.save(OUT / "ivy_vine.png")


def main():
    with open(SRC / "manifest.json", "r", encoding="utf-8") as f:
        manifest = json.load(f)
    verify_polyhaven_md5(manifest)
    build_huizhou_plaster(manifest)
    build_roof_tile(manifest)
    build_paving_wood_stone_bark(manifest)
    build_signage_and_props()
    build_botanical_and_lanterns()
    files = [x for x in sorted(os.listdir(OUT)) if not x.endswith(".import")]
    total_kb = sum(os.path.getsize(OUT / x) for x in files) // 1024
    print(f"Prepared {len(files)} textures ({total_kb} KB total) in {OUT}")


if __name__ == "__main__":
    main()
