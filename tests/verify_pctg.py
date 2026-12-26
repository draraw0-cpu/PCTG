#!/usr/bin/env python3
"""
Black-box acceptance & technical integrity verification suite for PCTG
(Huizhou Ancient Water Town — Blender 5.3.1 + Godot 4.8 GL Compatibility).

Strictly adheres to ORIGINAL_REQUEST.md and SPEC.md:
  - Default (--static): Checks 1-4 (Poly Haven 1K MD5 & custom textures, mobile VRAM
    .import settings, GLSL pow()/lerpf()/Vulkan-only audit, GDScript/input/security/meta).
  - --run-runtime: Also runs Check 5 sequentially (godot --import, High 960x540
    --verify-shots, Low 960x540 --quality=low --verify-shots, perf & render checks).
  - --run-probe: Also runs Check 6 (lightweight headless SceneTree behavioral probe
    for 1P/3P/Tour modes, Sunset<->Night, TouchJoystick/_input release, Tour-to-1P safety;
    probe script lives only in /var/tmp and is removed on exit).
  - --all: Runs Checks 1-6 sequentially.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from typing import Any

from PIL import Image, ImageStat

REPO_ROOT = Path(__file__).resolve().parent.parent
GODOT_DIR = REPO_ROOT / "godot_project"
POLYHAVEN_DIR = REPO_ROOT / "assets_src" / "polyhaven"
MANIFEST_PATH = POLYHAVEN_DIR / "manifest.json"
TEXTURES_DIR = GODOT_DIR / "assets" / "textures"
MODELS_DIR = GODOT_DIR / "assets" / "models"
SHADERS_DIR = GODOT_DIR / "shaders"
SCRIPTS_DIR = GODOT_DIR / "scripts"
PROJECT_GODOT = GODOT_DIR / "project.godot"
TOWN_META_PATH = MODELS_DIR / "town_meta.json"
GLB_PATH = MODELS_DIR / "huizhou_town.glb"
DEFAULT_OUT_DIR = Path("/var/tmp/pctg_verify")

IMAGE_EXTS = {".png", ".jpg", ".jpeg"}

VULKAN_SHADER_PATTERNS = [
    (re.compile(r"\bsubpassLoad\b"), "subpassLoad (Vulkan-only)"),
    (re.compile(r"\bimageLoad\b"), "imageLoad (compute/Vulkan-only)"),
    (re.compile(r"\bimageStore\b"), "imageStore (compute/Vulkan-only)"),
    (re.compile(r"\b(image2D|uimage2D|iimage2D)\b"), "image2D (compute/Vulkan-only)"),
    (re.compile(r"\bgl_(GlobalInvocationID|LocalInvocationID|WorkGroupID|Subgroup\w*)\b"), "compute/subgroup builtin"),
    (re.compile(r"\blocal_size_[xyz]\b"), "compute local_size"),
    (re.compile(r"layout\s*\([^)]*\bstd430\b"), "std430 SSBO layout"),
    (re.compile(r"\b(groupMemoryBarrier|memoryBarrierBuffer|memoryBarrierShared)\b"), "compute barrier"),
]

VULKAN_GDSCRIPT_PATTERNS = [
    (re.compile(r"\bRenderingDevice\b"), "RenderingDevice (Vulkan-only)"),
    (re.compile(r"\bCompositor\b"), "Compositor (Vulkan/RD-only)"),
    (re.compile(r"\bFogVolume\b"), "FogVolume (Forward+/RD-only)"),
    (re.compile(r"\bSDFGI\b"), "SDFGI (Forward+/RD-only)"),
    (re.compile(r"\bVoxelGI\b"), "VoxelGI (Forward+/RD-only)"),
    (re.compile(r"\.ssao_enabled\s*=\s*true\b"), "ssao_enabled=true (RD-only)"),
    (re.compile(r"\.ssil_enabled\s*=\s*true\b"), "ssil_enabled=true (RD-only)"),
    (re.compile(r"\.ssr_enabled\s*=\s*true\b"), "ssr_enabled=true (RD-only)"),
]

GODOT_ERROR_PATTERNS = [
    re.compile(r"SHADER ERROR", re.IGNORECASE),
    re.compile(r"SCRIPT ERROR", re.IGNORECASE),
    re.compile(r"Parse Error:", re.IGNORECASE),
    re.compile(r"Failed to compile", re.IGNORECASE),
    re.compile(r"^\s*ERROR:", re.MULTILINE),
]

FLOAT_LIT_RE = re.compile(r"^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$")
IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


class CheckResult:
    def __init__(self, name: str) -> None:
        self.name = name
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.notes: list[str] = []

    def fail(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def info(self, msg: str) -> None:
        self.notes.append(msg)

    @property
    def passed(self) -> bool:
        return len(self.errors) == 0


# ---------------------------------------------------------------------------
# Helpers: Comments, Balanced-Paren GLSL pow() Parser, Path & Image Checks
# ---------------------------------------------------------------------------

def md5_file(path: Path) -> str:
    h = hashlib.md5()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def safe_under(base: Path, rel_path: str) -> Path | None:
    if not rel_path or ".." in Path(rel_path).parts:
        return None
    resolved = (base / rel_path).resolve()
    try:
        resolved.relative_to(base.resolve())
    except ValueError:
        return None
    return resolved


def check_image_header_and_decode(path: Path) -> tuple[bool, int, int, str]:
    try:
        head = path.read_bytes()[:16]
    except OSError as exc:
        return False, 0, 0, f"unreadable: {exc}"

    ext = path.suffix.lower()
    if ext == ".png":
        if not head.startswith(b"\x89PNG\r\n\x1a\n"):
            return False, 0, 0, "invalid PNG magic header"
    elif ext in (".jpg", ".jpeg"):
        if not head.startswith(b"\xff\xd8\xff"):
            return False, 0, 0, "invalid JPEG magic header"

    try:
        with Image.open(path) as img:
            w, h = img.size
            img.verify()
        return True, w, h, ""
    except Exception as exc:  # noqa: BLE001
        return False, 0, 0, f"Pillow decode failed: {exc}"


def strip_glsl_comments_preserve_lines(src: str) -> str:
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        if i + 1 < n and src[i] == "/" and src[i + 1] == "/":
            while i < n and src[i] != "\n":
                i += 1
        elif i + 1 < n and src[i] == "/" and src[i + 1] == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                if src[i] == "\n":
                    out.append("\n")
                i += 1
            i += 2
        else:
            out.append(src[i])
            i += 1
    return "".join(out)


def strip_gdscript_comments(src: str) -> str:
    lines: list[str] = []
    for line in src.splitlines():
        in_single = False
        in_double = False
        escaped = False
        cut = len(line)
        for idx, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if ch == "\\":
                escaped = True
                continue
            if ch == '"' and not in_single:
                in_double = not in_double
            elif ch == "'" and not in_double:
                in_single = not in_single
            elif ch == "#" and not in_single and not in_double:
                cut = idx
                break
        lines.append(line[:cut])
    return "\n".join(lines)


def strip_outer_parens(expr: str) -> str:
    s = expr.strip()
    while s.startswith("(") and s.endswith(")"):
        depth = 0
        encloses_all = True
        for idx, ch in enumerate(s):
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0 and idx < len(s) - 1:
                    encloses_all = False
                    break
        if encloses_all and depth == 0:
            s = s[1:-1].strip()
        else:
            break
    return s


def split_top_level(expr: str, sep: str) -> list[str]:
    parts: list[str] = []
    depth = 0
    start = 0
    for idx, ch in enumerate(expr):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        elif ch == sep and depth == 0:
            parts.append(expr[start:idx].strip())
            start = idx + 1
    parts.append(expr[start:].strip())
    return parts


def parse_call(expr: str) -> tuple[str, list[str]] | None:
    s = strip_outer_parens(expr)
    m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*\((.*)\)$", s, re.DOTALL)
    if not m:
        return None
    name = m.group(1)
    inner = m.group(2)
    # Verify outer parens actually match the first '(' to the final ')'
    open_idx = s.find("(")
    depth = 0
    for idx in range(open_idx, len(s)):
        if s[idx] == "(":
            depth += 1
        elif s[idx] == ")":
            depth -= 1
            if depth == 0:
                if idx != len(s) - 1:
                    return None
                break
    return name, split_top_level(inner, ",")


def is_non_negative_expr(expr: str, env: dict[str, bool]) -> bool:
    s = strip_outer_parens(expr)
    if not s:
        return False
    if is_strictly_positive_expr(s, env):
        return True
    if FLOAT_LIT_RE.match(s):
        return float(s) >= 0.0
    call = parse_call(s)
    if call:
        fn, args = call
        if fn in ("abs", "length", "distance", "smoothstep") and len(args) >= 1:
            return True
        if fn == "max" and any(is_non_negative_expr(a, env) for a in args):
            return True
        if fn == "clamp" and len(args) == 3 and is_non_negative_expr(args[1], env):
            return True
        if fn in ("vec2", "vec3", "vec4") and all(is_non_negative_expr(a, env) for a in args):
            return True
    mul_parts = split_top_level(s, "*")
    if len(mul_parts) == 2 and mul_parts[0] == mul_parts[1]:
        return True
    return False


def is_strictly_positive_expr(expr: str, env: dict[str, bool]) -> bool:
    s = strip_outer_parens(expr)
    if not s:
        return False
    if FLOAT_LIT_RE.match(s):
        return float(s) > 0.0
    if IDENT_RE.match(s):
        return env.get(s, False)

    call = parse_call(s)
    if call:
        fn, args = call
        if fn == "max" and len(args) >= 2:
            return any(is_strictly_positive_expr(a, env) for a in args)
        if fn == "clamp" and len(args) == 3:
            return is_strictly_positive_expr(args[1], env)
        if fn in ("exp", "exp2") and len(args) == 1:
            return True
        if fn in ("vec2", "vec3", "vec4") and args:
            return all(is_strictly_positive_expr(a, env) for a in args)
        if fn == "pow" and len(args) == 2:
            return is_strictly_positive_expr(args[0], env)

    plus_parts = split_top_level(s, "+")
    if len(plus_parts) > 1:
        has_pos = False
        all_nonneg = True
        for p in plus_parts:
            if is_strictly_positive_expr(p, env):
                has_pos = True
            elif not is_non_negative_expr(p, env):
                all_nonneg = False
                break
        if has_pos and all_nonneg:
            return True

    mul_parts = split_top_level(s, "*")
    if len(mul_parts) > 1 and all(is_strictly_positive_expr(p, env) for p in mul_parts):
        return True

    div_parts = split_top_level(s, "/")
    if len(div_parts) == 2 and is_strictly_positive_expr(div_parts[0], env) and is_strictly_positive_expr(div_parts[1], env):
        return True

    return False


def audit_shader_pow_calls(cleaned_src: str) -> list[tuple[int, str, str]]:
    """
    Balanced-parenthesis scan for every pow(base, exp) call in GLSL,
    with simple scoped local-variable tracking for guarded bases such as:
      float ry = max(clamp(R.y, 0.0, 1.0), 1e-4);
      pow(ry, 0.7);
    Returns list of (line_no, base_expr, full_call) for unguarded pow() calls.
    """
    unguarded: list[tuple[int, str, str]] = []
    scope_stack: list[dict[str, bool]] = [{}]

    def current_env() -> dict[str, bool]:
        merged: dict[str, bool] = {}
        for frame in scope_stack:
            merged.update(frame)
        return merged

    # Tokenize into statements & brace transitions while preserving line numbers
    i = 0
    n = len(cleaned_src)
    stmt_buf: list[str] = []
    stmt_start_line = 1
    cur_line = 1
    paren_depth = 0

    def process_statement(stmt: str, line_no: int) -> None:
        s = stmt.strip()
        if not s:
            return
        env = current_env()

        # Check all pow(...) calls inside this statement first
        for m in re.finditer(r"\bpow\s*\(", s):
            open_idx = m.end() - 1
            depth = 0
            close_idx = -1
            for k in range(open_idx, len(s)):
                if s[k] == "(":
                    depth += 1
                elif s[k] == ")":
                    depth -= 1
                    if depth == 0:
                        close_idx = k
                        break
            if close_idx == -1:
                unguarded.append((line_no, "<unbalanced>", s[m.start():]))
                continue
            inner = s[open_idx + 1:close_idx]
            args = split_top_level(inner, ",")
            call_line = line_no + s[:m.start()].count("\n")
            if len(args) != 2:
                unguarded.append((call_line, f"<expected 2 args, got {len(args)}>", s[m.start():close_idx + 1]))
                continue
            base_expr = args[0]
            if not is_strictly_positive_expr(base_expr, env):
                unguarded.append((call_line, base_expr, s[m.start():close_idx + 1]))

        # Update local variable guard knowledge for simple declarations/assignments
        decl_m = re.match(
            r"^(?:const\s+|highp\s+|mediump\s+|lowp\s+)*(?:float|vec2|vec3|vec4)\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$",
            s,
            re.DOTALL,
        )
        assign_m = None if decl_m else re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(?!=)(.+)$", s, re.DOTALL)
        target_m = decl_m or assign_m
        if target_m:
            var_name = target_m.group(1)
            rhs = target_m.group(2).strip()
            scope_stack[-1][var_name] = is_strictly_positive_expr(rhs, env)

    while i < n:
        ch = cleaned_src[i]
        if ch == "\n":
            cur_line += 1
        if ch == "(":
            paren_depth += 1
        elif ch == ")":
            paren_depth = max(0, paren_depth - 1)

        if ch == "{" and paren_depth == 0:
            process_statement("".join(stmt_buf), stmt_start_line)
            stmt_buf.clear()
            stmt_start_line = cur_line
            scope_stack.append({})
        elif ch == "}" and paren_depth == 0:
            process_statement("".join(stmt_buf), stmt_start_line)
            stmt_buf.clear()
            stmt_start_line = cur_line
            if len(scope_stack) > 1:
                scope_stack.pop()
        elif ch == ";" and paren_depth == 0:
            process_statement("".join(stmt_buf), stmt_start_line)
            stmt_buf.clear()
            stmt_start_line = cur_line
        else:
            if not stmt_buf and not ch.isspace():
                stmt_start_line = cur_line
            stmt_buf.append(ch)
        i += 1

    process_statement("".join(stmt_buf), stmt_start_line)
    return unguarded


# ---------------------------------------------------------------------------
# Check 1: Poly Haven 1K MD5 & Custom Textures
# ---------------------------------------------------------------------------

def check_polyhaven_and_textures() -> CheckResult:
    res = CheckResult("Check 1: Poly Haven 1K MD5 & Texture Dimensions")

    if not MANIFEST_PATH.is_file():
        res.fail(f"Missing manifest: {MANIFEST_PATH}")
        return res

    try:
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        res.fail(f"Invalid manifest JSON: {exc}")
        return res

    total_ph = 0
    for category, cat_data in manifest.items():
        files_map = cat_data.get("files", {}) if isinstance(cat_data, dict) else {}
        for kind, entry in files_map.items():
            total_ph += 1
            rel_name = str(entry.get("file", ""))
            expected_md5 = str(entry.get("md5", "")).lower()
            target = safe_under(POLYHAVEN_DIR, rel_name)
            if target is None or not target.is_file():
                res.fail(f"Missing Poly Haven file ({category}.{kind}): {rel_name}")
                continue
            actual_md5 = md5_file(target).lower()
            if actual_md5 != expected_md5:
                res.fail(f"MD5 mismatch for {rel_name}: expected {expected_md5}, got {actual_md5}")
            if "size" in entry and target.stat().st_size != int(entry["size"]):
                res.fail(f"Size mismatch for {rel_name}: expected {entry['size']}, got {target.stat().st_size}")
            ok, w, h, err = check_image_header_and_decode(target)
            if not ok:
                res.fail(f"Corrupt Poly Haven image {rel_name}: {err}")
            elif w > 1024 or h > 1024:
                res.fail(f"Poly Haven texture {rel_name} exceeds 1K limit: {w}x{h}")

    if total_ph != 20:
        res.fail(f"Expected 20 Poly Haven files in manifest.json, found {total_ph}")
    else:
        res.info(f"Poly Haven 1K MD5 verified: {total_ph}/20 files <= 1024px")

    if not TEXTURES_DIR.is_dir():
        res.fail(f"Missing textures directory: {TEXTURES_DIR}")
        return res

    tex_files = sorted(p for p in TEXTURES_DIR.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTS)
    if not tex_files:
        res.fail(f"No PNG/JPG textures found in {TEXTURES_DIR}")
        return res

    required_custom = [
        "plaster_aged_albedo.jpg",
        "brick_lattice.png",
        "roof_tile_albedo.jpg",
        "roof_tile_nor.jpg",
        "carp_lantern.png",
        "willow_frond.png",
        "leaf_cluster.png",
        "flower_cluster_red.png",
        "lotus_leaf.png",
        "lotus_bloom.png",
        "ivy_vine.png",
        "poem_pendant.png",
        "window_glow_fret.png",
        "huizhou_medallion.png",
        "huizhou_frieze.png",
        "sign_chajuejue_h.png",
        "sign_chajuejue_v.png",
        "sign_tianyan_v.png",
        "banner_ruyi.png",
        "couplet_left.png",
        "couplet_right.png",
    ]
    tex_names = {p.name for p in tex_files}
    for req in required_custom:
        if req not in tex_names:
            res.fail(f"Missing required custom/processed texture: {req}")

    for p in tex_files:
        ok, w, h, err = check_image_header_and_decode(p)
        if not ok:
            res.fail(f"Invalid texture {p.name}: {err}")
        elif w <= 0 or h <= 0:
            res.fail(f"Zero-dimension texture {p.name}: {w}x{h}")

    res.info(f"Custom/runtime textures verified: {len(tex_files)} image files valid in {TEXTURES_DIR.relative_to(REPO_ROOT)}")
    return res


# ---------------------------------------------------------------------------
# Check 2: Mobile VRAM Compression Import Check
# ---------------------------------------------------------------------------

def check_vram_imports() -> CheckResult:
    res = CheckResult("Check 2: Mobile VRAM Compression (.import)")

    checked_count = 0
    for directory in (TEXTURES_DIR, MODELS_DIR):
        if not directory.is_dir():
            res.fail(f"Missing asset directory: {directory}")
            continue

        # Every PNG/JPG image should have a .import sidecar
        for img_path in sorted(directory.iterdir()):
            if img_path.is_file() and img_path.suffix.lower() in IMAGE_EXTS:
                imp = Path(str(img_path) + ".import")
                if not imp.is_file():
                    res.fail(f"Missing .import sidecar for {img_path.relative_to(REPO_ROOT)}")

        for imp_path in sorted(directory.glob("*.import")):
            name = imp_path.name
            if name.endswith((".glb.import", ".gltf.import", ".blend.import", ".ogg.import")):
                continue
            checked_count += 1
            text = imp_path.read_text(encoding="utf-8", errors="replace")
            rel = imp_path.relative_to(REPO_ROOT)

            mode_m = re.search(r"^compress/mode\s*=\s*(\d+)", text, re.MULTILINE)
            if not mode_m:
                res.fail(f"{rel}: missing compress/mode")
            elif mode_m.group(1) != "2":
                res.fail(f"{rel}: compress/mode={mode_m.group(1)} (expected 2 for VRAM compression)")

            mip_m = re.search(r"^mipmaps/generate\s*=\s*(\w+)", text, re.MULTILINE)
            if not mip_m or mip_m.group(1).lower() != "true":
                res.fail(f"{rel}: mipmaps/generate={mip_m.group(1) if mip_m else 'missing'} (expected true)")

            det_m = re.search(r"^detect_3d/compress_to\s*=\s*(\d+)", text, re.MULTILINE)
            if not det_m or det_m.group(1) != "1":
                res.fail(f"{rel}: detect_3d/compress_to={det_m.group(1) if det_m else 'missing'} (expected 1)")

    if checked_count == 0:
        res.fail("No image .import files found under assets/textures or assets/models")
    else:
        res.info(f"Verified {checked_count} image .import files (compress/mode=2, mipmaps/generate=true, detect_3d/compress_to=1)")
    return res


# ---------------------------------------------------------------------------
# Check 3: GL Compatibility Shader Static Audit
# ---------------------------------------------------------------------------

def check_shaders() -> CheckResult:
    res = CheckResult("Check 3: GL Compatibility Shader Static Audit")

    if not SHADERS_DIR.is_dir():
        res.fail(f"Missing shaders directory: {SHADERS_DIR}")
        return res

    shader_files = sorted(SHADERS_DIR.glob("*.gdshader"))
    if not shader_files:
        res.fail("No .gdshader files found")
        return res

    for sf in shader_files:
        raw = sf.read_text(encoding="utf-8", errors="replace")
        cleaned = strip_glsl_comments_preserve_lines(raw)
        rel = sf.relative_to(REPO_ROOT)

        for m in re.finditer(r"\blerpf\s*\(", cleaned):
            line_no = cleaned[:m.start()].count("\n") + 1
            res.fail(f"{rel}:{line_no}: forbidden GLSL lerpf() call (use mix())")

        for pat, desc in VULKAN_SHADER_PATTERNS:
            for m in pat.finditer(cleaned):
                line_no = cleaned[:m.start()].count("\n") + 1
                res.fail(f"{rel}:{line_no}: forbidden Vulkan-only shader token: {desc}")

        unguarded = audit_shader_pow_calls(cleaned)
        for line_no, base_expr, full_call in unguarded:
            res.fail(f"{rel}:{line_no}: unguarded pow() base '{base_expr}' in `{full_call}`")

    res.info(f"Audited {len(shader_files)} .gdshader files (0 lerpf, 0 Vulkan tokens, all pow() bases guarded)")
    return res


# ---------------------------------------------------------------------------
# Check 4: GDScript, Input, Security & GL Compatibility Audit
# ---------------------------------------------------------------------------

def extract_gd_func_body(src: str, func_name: str) -> str | None:
    m = re.search(rf"^func\s+{re.escape(func_name)}\s*\([^\n]*\)\s*(?:->\s*[^:\n]+)?:\s*$", src, re.MULTILINE)
    if not m:
        return None
    start = m.end()
    next_func = re.search(r"^(?:func|static\s+func)\s+\w+\s*\(", src[start:], re.MULTILINE)
    end = start + next_func.start() if next_func else len(src)
    return src[start:end]


def check_gdscript_and_config() -> CheckResult:
    res = CheckResult("Check 4: GDScript, Input, Security, Config & Meta Audit")

    # 4a. project.godot
    if not PROJECT_GODOT.is_file():
        res.fail(f"Missing {PROJECT_GODOT}")
    else:
        pg = PROJECT_GODOT.read_text(encoding="utf-8", errors="replace")
        if not re.search(r"^pointing/emulate_mouse_from_touch\s*=\s*false\b", pg, re.MULTILINE):
            res.fail("project.godot missing pointing/emulate_mouse_from_touch=false")
        if not re.search(r'^renderer/rendering_method\s*=\s*"gl_compatibility"', pg, re.MULTILINE):
            res.fail('project.godot missing renderer/rendering_method="gl_compatibility"')
        if not re.search(r'^renderer/rendering_method\.mobile\s*=\s*"gl_compatibility"', pg, re.MULTILINE):
            res.fail('project.godot missing renderer/rendering_method.mobile="gl_compatibility"')
        if not re.search(r"^textures/vram_compression/import_etc2_astc\s*=\s*true\b", pg, re.MULTILINE):
            res.fail("project.godot missing textures/vram_compression/import_etc2_astc=true")

    # 4b. GDScript Vulkan-only scan across all scripts/*.gd
    gd_files = sorted(SCRIPTS_DIR.glob("*.gd")) if SCRIPTS_DIR.is_dir() else []
    if not gd_files:
        res.fail(f"No .gd scripts found in {SCRIPTS_DIR}")
        return res

    for gf in gd_files:
        cleaned = strip_gdscript_comments(gf.read_text(encoding="utf-8", errors="replace"))
        rel = gf.relative_to(REPO_ROOT)
        for pat, desc in VULKAN_GDSCRIPT_PATTERNS:
            for m in pat.finditer(cleaned):
                line_no = cleaned[:m.start()].count("\n") + 1
                res.fail(f"{rel}:{line_no}: forbidden Vulkan-only API: {desc}")

    # 4c. touch_joystick.gd release handling in _input()
    tj_path = SCRIPTS_DIR / "touch_joystick.gd"
    if not tj_path.is_file():
        res.fail("Missing godot_project/scripts/touch_joystick.gd")
    else:
        tj_clean = strip_gdscript_comments(tj_path.read_text(encoding="utf-8", errors="replace"))
        tj_input = extract_gd_func_body(tj_clean, "_input")
        if tj_input is None:
            res.fail("touch_joystick.gd missing func _input()")
        else:
            if "InputEventScreenTouch" not in tj_input or "InputEventMouseButton" not in tj_input:
                res.fail("touch_joystick.gd _input() must handle both InputEventScreenTouch and InputEventMouseButton")
            if "not " not in tj_input or ".pressed" not in tj_input or "_reset()" not in tj_input:
                res.fail("touch_joystick.gd _input() must detect release (not ...pressed) and call _reset()")

    # 4d. main.gd checks
    main_path = SCRIPTS_DIR / "main.gd"
    if not main_path.is_file():
        res.fail("Missing godot_project/scripts/main.gd")
    else:
        main_clean = strip_gdscript_comments(main_path.read_text(encoding="utf-8", errors="replace"))

        main_input = extract_gd_func_body(main_clean, "_input")
        if main_input is None:
            res.fail("main.gd missing func _input()")
        else:
            if "InputEventMouseButton" not in main_input or "InputEventScreenTouch" not in main_input:
                res.fail("main.gd _input() must handle mouse and touch release")
            if "not " not in main_input or ".pressed" not in main_input:
                res.fail("main.gd _input() must clear drag state on release (not ...pressed)")

        # --verify-shots= & --quality=low gated on OS.is_debug_build(), with '..' check before simplify_path()
        parse_body = extract_gd_func_body(main_clean, "_parse_user_args")
        if parse_body is None:
            res.fail("main.gd missing _parse_user_args() for CLI verification arg parsing")
        else:
            if "OS.is_debug_build()" not in parse_body:
                res.fail("main.gd _parse_user_args() must gate --verify-shots= / --quality=low on OS.is_debug_build()")
            else:
                debug_pos = parse_body.find("OS.is_debug_build()")
                vs_pos = parse_body.find("--verify-shots=")
                ql_pos = parse_body.find("--quality=low")
                if vs_pos == -1:
                    res.fail("main.gd _parse_user_args() missing --verify-shots= handling")
                elif vs_pos < debug_pos:
                    res.fail("main.gd _parse_user_args() handles --verify-shots= before OS.is_debug_build() check")
                if ql_pos == -1:
                    res.fail("main.gd _parse_user_args() missing --quality=low handling")
                elif ql_pos < debug_pos:
                    res.fail("main.gd _parse_user_args() handles --quality=low before OS.is_debug_build() check")

            dotdot_match = re.search(r'contains\s*\(\s*"\.\."\s*\)', parse_body)
            simp_match = re.search(r"simplify_path\s*\(", parse_body)
            if not dotdot_match:
                res.fail('main.gd _parse_user_args() must explicitly reject ".." in --verify-shots=')
            elif simp_match and dotdot_match.start() > simp_match.start():
                res.fail('main.gd _parse_user_args() must reject ".." BEFORE calling simplify_path()')

        # Tour-to-1P physics overlap check & spawn_1p fallback
        svm_body = extract_gd_func_body(main_clean, "_set_view_mode")
        if svm_body is None:
            res.fail("main.gd missing _set_view_mode()")
        else:
            has_physics_query = (
                "PhysicsShapeQueryParameters3D" in svm_body
                or "intersect_shape(" in svm_body
                or "intersect_point(" in svm_body
            )
            if not has_physics_query:
                res.fail("main.gd _set_view_mode() missing physics overlap query on Tour-to-1P transition")
            if "spawn_1p" not in svm_body:
                res.fail("main.gd _set_view_mode() missing spawn_1p fallback")

        # Town_Soil reflection unocclusion
        if "Town_Soil" not in main_clean or not re.search(r"layers\s*=\s*2\b", main_clean):
            res.fail("main.gd must isolate Town_Soil on layers = 2 to avoid occluding planar reflection camera")

    # 4e. town_meta.json
    if not TOWN_META_PATH.is_file():
        res.fail(f"Missing {TOWN_META_PATH}")
    else:
        try:
            meta = json.loads(TOWN_META_PATH.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            res.fail(f"Invalid town_meta.json: {exc}")
            return res

        presets = meta.get("presets", [])
        if not isinstance(presets, list) or len(presets) != 6:
            res.fail(f"town_meta.json must have exactly 6 presets, found {len(presets) if isinstance(presets, list) else 'non-list'}")
        else:
            for idx, p in enumerate(presets):
                for key in ("id", "name", "pos", "target", "fov", "night"):
                    if key not in p:
                        res.fail(f"town_meta.json preset[{idx}] missing key '{key}'")

        lights_warm = meta.get("lights_warm", [])
        if not isinstance(lights_warm, list):
            res.fail("town_meta.json lights_warm must be a list")
        elif len(lights_warm) > 7:
            res.fail(f"town_meta.json lights_warm has {len(lights_warm)} lights (> 7 cap; +1 player lantern would exceed GLES3 8-OmniLight limit)")

        for key in ("water_y", "spawn_1p", "colliders", "boat_origin"):
            if key not in meta:
                res.fail(f"town_meta.json missing required key '{key}'")

        # Regression: Preset 5 framing distance & Preset 6 collider clearance
        if isinstance(presets, list) and len(presets) == 6:
            p5 = next((p for p in presets if p.get("id") == "teahouse_chajuejue"), presets[4])
            p5_pos = p5.get("pos", [])
            if not isinstance(p5_pos, list) or len(p5_pos) != 3:
                res.fail("town_meta.json Preset 5 (teahouse_chajuejue) invalid pos")
            elif float(p5_pos[2]) < -15.0:
                res.fail(
                    f"town_meta.json Preset 5 (teahouse_chajuejue) pos[2]={p5_pos[2]} < -15.0 "
                    "(too close to frame full 2-story teahouse + dusk clouds)"
                )

            p6 = next((p for p in presets if p.get("id") == "lotus_pond"), presets[5])
            p6_pos = p6.get("pos", [])
            if not isinstance(p6_pos, list) or len(p6_pos) != 3:
                res.fail("town_meta.json Preset 6 (lotus_pond) invalid pos")
            else:
                px, py, pz = float(p6_pos[0]), float(p6_pos[1]), float(p6_pos[2])
                for col in meta.get("colliders", []):
                    c = col.get("c", [0, 0, 0])
                    s = col.get("s", [0, 0, 0])
                    if len(c) == 3 and len(s) == 3:
                        margin = 0.05
                        if (
                            abs(px - float(c[0])) <= float(s[0]) * 0.5 + margin
                            and abs(py - float(c[1])) <= float(s[1]) * 0.5 + margin
                            and abs(pz - float(c[2])) <= float(s[2]) * 0.5 + margin
                        ):
                            res.fail(
                                f"town_meta.json Preset 6 (lotus_pond) pos={p6_pos} clips/inside collider "
                                f"'{col.get('tag', '?')}' (c={c}, s={s})"
                            )

    # 4f. GLB Town_Plaster & Town_PlasterAged outward normal regression check
    check_glb_plaster_normals(res)

    res.info("GDScript, input release, CLI debug/path security, GL Compatibility config, town_meta.json, and GLB plaster normals verified")
    return res


def _mat4_mul(a: list[float], b: list[float]) -> list[float]:
    # Column-major 4x4 matrix multiplication (glTF convention)
    out = [0.0] * 16
    for col in range(4):
        for row in range(4):
            out[col * 4 + row] = sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
    return out


def _node_local_mat4(node: dict[str, Any]) -> list[float]:
    if "matrix" in node and len(node["matrix"]) == 16:
        return [float(x) for x in node["matrix"]]
    tx, ty, tz = [float(x) for x in node.get("translation", [0.0, 0.0, 0.0])]
    qx, qy, qz, qw = [float(x) for x in node.get("rotation", [0.0, 0.0, 0.0, 1.0])]
    sx, sy, sz = [float(x) for x in node.get("scale", [1.0, 1.0, 1.0])]
    xx, yy, zz = qx * qx, qy * qy, qz * qz
    xy, xz, yz = qx * qy, qx * qz, qy * qz
    wx, wy, wz = qw * qx, qw * qy, qw * qz
    # Column-major R * S + T
    return [
        (1.0 - 2.0 * (yy + zz)) * sx, (2.0 * (xy + wz)) * sx, (2.0 * (xz - wy)) * sx, 0.0,
        (2.0 * (xy - wz)) * sy, (1.0 - 2.0 * (xx + zz)) * sy, (2.0 * (yz + wx)) * sy, 0.0,
        (2.0 * (xz + wy)) * sz, (2.0 * (yz - wx)) * sz, (1.0 - 2.0 * (xx + yy)) * sz, 0.0,
        tx, ty, tz, 1.0,
    ]


def _mat3_inv_transpose(m4: list[float]) -> list[float]:
    # Upper-left 3x3 from column-major 4x4: a[r][c] = m4[c*4 + r]
    a00, a10, a20 = m4[0], m4[1], m4[2]
    a01, a11, a21 = m4[4], m4[5], m4[6]
    a02, a12, a22 = m4[8], m4[9], m4[10]
    c00 = a11 * a22 - a12 * a21
    c01 = -(a10 * a22 - a12 * a20)
    c02 = a10 * a21 - a11 * a20
    c10 = -(a01 * a22 - a02 * a21)
    c11 = a00 * a22 - a02 * a20
    c12 = -(a00 * a21 - a01 * a20)
    c20 = a01 * a12 - a02 * a11
    c21 = -(a00 * a12 - a02 * a10)
    c22 = a00 * a11 - a01 * a10
    det = a00 * c00 + a01 * c01 + a02 * c02
    if abs(det) < 1e-12:
        return [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]
    inv_det = 1.0 / det
    # Cofactor matrix / det IS already (M^-1)^T in row-major!
    return [
        c00 * inv_det, c01 * inv_det, c02 * inv_det,
        c10 * inv_det, c11 * inv_det, c12 * inv_det,
        c20 * inv_det, c21 * inv_det, c22 * inv_det,
    ]


def _read_glb_vec3_accessor(gltf: dict[str, Any], bin_blob: bytes, acc_idx: int) -> list[tuple[float, float, float]]:
    acc = gltf["accessors"][acc_idx]
    if acc.get("componentType") != 5126 or acc.get("type") != "VEC3":
        raise ValueError(f"Unsupported accessor {acc_idx}: componentType={acc.get('componentType')}, type={acc.get('type')}")
    bv = gltf["bufferViews"][acc["bufferView"]]
    base_off = int(bv.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
    stride = int(bv.get("byteStride", 12))
    count = int(acc["count"])
    vecs: list[tuple[float, float, float]] = []
    for i in range(count):
        off = base_off + i * stride
        vecs.append(struct.unpack_from("<fff", bin_blob, off))
    return vecs


def check_glb_plaster_normals(res: CheckResult) -> None:
    if not GLB_PATH.is_file():
        res.fail(f"Missing {GLB_PATH}")
        return
    try:
        raw = GLB_PATH.read_bytes()
        if len(raw) < 12 or raw[:4] != b"glTF":
            res.fail(f"{GLB_PATH.name}: invalid glTF binary magic header")
            return
        version, total_len = struct.unpack_from("<II", raw, 4)
        if version != 2 or total_len > len(raw):
            res.fail(f"{GLB_PATH.name}: invalid glTF header (version={version}, len={total_len})")
            return

        gltf: dict[str, Any] | None = None
        bin_blob: bytes | None = None
        pos = 12
        while pos + 8 <= total_len:
            chunk_len, chunk_type = struct.unpack_from("<II", raw, pos)
            chunk_data = raw[pos + 8:pos + 8 + chunk_len]
            if chunk_type == 0x4E4F534A:
                gltf = json.loads(chunk_data.decode("utf-8"))
            elif chunk_type == 0x004E4942:
                bin_blob = chunk_data
            pos += 8 + chunk_len

        if gltf is None or bin_blob is None:
            res.fail(f"{GLB_PATH.name}: missing JSON or BIN chunk")
            return

        nodes = gltf.get("nodes", [])
        meshes = gltf.get("meshes", [])
        materials = gltf.get("materials", [])
        scenes = gltf.get("scenes", [])
        ident = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]

        node_world_mats: dict[int, list[float]] = {}

        def walk_node(ni: int, parent_m: list[float]) -> None:
            wm = _mat4_mul(parent_m, _node_local_mat4(nodes[ni]))
            node_world_mats[ni] = wm
            for ci in nodes[ni].get("children", []):
                walk_node(ci, wm)

        if scenes:
            s_idx = int(gltf.get("scene", 0))
            for root_ni in scenes[s_idx].get("nodes", []):
                walk_node(root_ni, ident)
        for ni in range(len(nodes)):
            if ni not in node_world_mats:
                walk_node(ni, ident)

        counts: dict[str, dict[str, int]] = {
            "Town_Plaster": {"nx_pos": 0, "nx_neg": 0, "nz_pos": 0, "nz_neg": 0, "total": 0},
            "Town_PlasterAged": {"nx_pos": 0, "nx_neg": 0, "nz_pos": 0, "nz_neg": 0, "total": 0},
        }
        west_canal_facing_pos_x = 0
        east_canal_facing_neg_x = 0

        for ni, wm in node_world_mats.items():
            node = nodes[ni]
            if "mesh" not in node:
                continue
            mesh = meshes[int(node["mesh"])]
            node_base = str(node.get("name", "")).split(".")[0]
            mesh_base = str(mesh.get("name", "")).split(".")[0]
            nm3 = _mat3_inv_transpose(wm)

            for prim in mesh.get("primitives", []):
                mat_base = ""
                if "material" in prim:
                    mat_base = str(materials[int(prim["material"])].get("name", "")).split(".")[0]
                target = None
                for cand in (node_base, mesh_base, mat_base):
                    if cand in counts:
                        target = cand
                        break
                if target is None:
                    continue

                attrs = prim.get("attributes", {})
                if "NORMAL" not in attrs:
                    res.fail(f"{GLB_PATH.name}: {target} primitive missing NORMAL attribute")
                    continue
                normals = _read_glb_vec3_accessor(gltf, bin_blob, int(attrs["NORMAL"]))
                positions = _read_glb_vec3_accessor(gltf, bin_blob, int(attrs["POSITION"])) if "POSITION" in attrs else None

                c_map = counts[target]
                for idx, (nx0, ny0, nz0) in enumerate(normals):
                    nx = nm3[0] * nx0 + nm3[1] * ny0 + nm3[2] * nz0
                    ny = nm3[3] * nx0 + nm3[4] * ny0 + nm3[5] * nz0
                    nz = nm3[6] * nx0 + nm3[7] * ny0 + nm3[8] * nz0
                    nlen = math.sqrt(nx * nx + ny * ny + nz * nz)
                    if nlen > 1e-6:
                        nx /= nlen
                        ny /= nlen
                        nz /= nlen
                    c_map["total"] += 1
                    if nx > 0.5:
                        c_map["nx_pos"] += 1
                    elif nx < -0.5:
                        c_map["nx_neg"] += 1
                    if nz > 0.5:
                        c_map["nz_pos"] += 1
                    elif nz < -0.5:
                        c_map["nz_neg"] += 1

                    if positions is not None and idx < len(positions):
                        px0, py0, pz0 = positions[idx]
                        px = wm[0] * px0 + wm[4] * py0 + wm[8] * pz0 + wm[12]
                        py = wm[1] * px0 + wm[5] * py0 + wm[9] * pz0 + wm[13]
                        pz = wm[2] * px0 + wm[6] * py0 + wm[10] * pz0 + wm[14]
                        if -20.0 <= pz <= 20.0 and 0.2 <= py <= 6.0:
                            if -4.6 <= px <= -3.7 and nx > 0.5:
                                west_canal_facing_pos_x += 1
                            elif 3.7 <= px <= 10.2 and nx < -0.5:
                                east_canal_facing_neg_x += 1

        for target, c_map in counts.items():
            if c_map["total"] == 0:
                res.fail(f"{GLB_PATH.name}: missing plaster normals for {target}")
                continue
            min_req = 50 if target == "Town_Plaster" else 20
            min_ratio = 0.15 if target == "Town_Plaster" else 0.10
            for axis, pos_k, neg_k in (("X", "nx_pos", "nx_neg"), ("Z", "nz_pos", "nz_neg")):
                vp, vn = c_map[pos_k], c_map[neg_k]
                if vp < min_req or vn < min_req:
                    res.fail(
                        f"{GLB_PATH.name}: {target} unbalanced {axis} normals "
                        f"(+{axis}={vp}, -{axis}={vn}, expected >= {min_req} each)"
                    )
                elif min(vp, vn) / max(vp, vn) < min_ratio:
                    res.fail(
                        f"{GLB_PATH.name}: {target} severely skewed {axis} normals "
                        f"(+{axis}={vp}, -{axis}={vn}, ratio < {min_ratio:.2f}; possible flipped wall sheet)"
                    )
            res.info(
                f"{GLB_PATH.name} {target} normals: +X={c_map['nx_pos']}, -X={c_map['nx_neg']}, "
                f"+Z={c_map['nz_pos']}, -Z={c_map['nz_neg']}"
            )

        if west_canal_facing_pos_x < 20:
            res.fail(
                f"{GLB_PATH.name}: west canal plaster wall has only {west_canal_facing_pos_x} +X normals "
                "facing canal (expected >= 20; check add_subdiv_wall / recalc_face_normals)"
            )
        if east_canal_facing_neg_x < 20:
            res.fail(
                f"{GLB_PATH.name}: east canal plaster wall has only {east_canal_facing_neg_x} -X normals "
                "facing canal (expected >= 20; check add_subdiv_wall / recalc_face_normals)"
            )
    except Exception as exc:  # noqa: BLE001
        res.fail(f"{GLB_PATH.name}: failed GLB normal inspection: {exc}")


# ---------------------------------------------------------------------------
# Check 5: Sequential Godot Runtime Verification & Tier Benchmark
# ---------------------------------------------------------------------------

def run_subprocess_checked(cmd: list[str], cwd: Path, timeout_s: int = 240) -> tuple[int, str, list[str]]:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout_s,
    )
    output = proc.stdout or ""
    found_errors: list[str] = []
    for line in output.splitlines():
        for pat in GODOT_ERROR_PATTERNS:
            if pat.search(line):
                found_errors.append(line.strip())
                break
    return proc.returncode, output, found_errors


def build_display_cmd(godot_args: list[str]) -> list[str]:
    has_display = bool(os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"))
    if not has_display and shutil.which("xvfb-run"):
        return ["xvfb-run", "-a", *godot_args]
    return godot_args


def validate_rendered_png(path: Path) -> tuple[str | None, tuple[int, int]]:
    if not path.is_file():
        return f"missing image {path.name}", (0, 0)
    if path.stat().st_size < 4096:
        return f"{path.name} suspiciously small ({path.stat().st_size} bytes)", (0, 0)
    try:
        with Image.open(path) as img:
            w, h = img.size
            if w < 480 or h < 480:
                return f"{path.name} resolution {w}x{h} unexpectedly small (< 480px)", (w, h)
            rgb = img.convert("RGB")
            stat = ImageStat.Stat(rgb)
            # Non-blank check: mean std deviation across R/G/B must be > 4.0
            mean_std = sum(stat.stddev) / 3.0
            if mean_std < 4.0:
                return f"{path.name} appears blank/uniform (RGB stddev={mean_std:.2f})", (w, h)
            return None, (w, h)
    except Exception as exc:  # noqa: BLE001
        return f"{path.name} failed image validation: {exc}", (0, 0)


def validate_shot_set(shot_dir: Path, label: str, res: CheckResult) -> dict[str, Any] | None:
    pngs = sorted(shot_dir.glob("*.png"))
    if len(pngs) < 9:
        res.fail(f"{label}: expected >= 9 rendered PNGs in {shot_dir}, found {len(pngs)}")
        return None

    names = [p.name for p in pngs]
    for prefix in ("01_", "02_", "03_", "04_", "05_", "06_"):
        if not any(n.startswith(prefix) for n in names):
            res.fail(f"{label}: missing preset render starting with '{prefix}'")
    if not any("sunset" in n.lower() for n in names):
        res.fail(f"{label}: missing Sunset verification render")
    if not any("night" in n.lower() for n in names):
        res.fail(f"{label}: missing Night/Blue-Hour verification render")
    if not any("hud" in n.lower() for n in names):
        res.fail(f"{label}: missing HUD preview render")

    sizes: set[tuple[int, int]] = set()
    for p in pngs:
        err, sz = validate_rendered_png(p)
        if err:
            res.fail(f"{label}: {err}")
        elif sz != (0, 0):
            sizes.add(sz)
    if len(sizes) > 1:
        res.fail(f"{label}: inconsistent render dimensions across shots: {sorted(sizes)}")
    elif sizes:
        w, h = next(iter(sizes))
        res.info(f"{label}: {len(pngs)} PNGs rendered at {w}x{h} (requested 960x540)")
        if (w, h) != (960, 540):
            res.warn(f"{label}: compositor/WM resized window from 960x540 to {w}x{h}")

    perf_path = shot_dir / "perf_stats.json"
    if not perf_path.is_file():
        res.fail(f"{label}: missing {perf_path}")
        return None

    try:
        perf = json.loads(perf_path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        res.fail(f"{label}: invalid perf_stats.json: {exc}")
        return None

    for key in ("fps", "draw_calls", "vram_mb"):
        if key not in perf:
            res.fail(f"{label}: perf_stats.json missing '{key}'")
    if "triangles" not in perf and "primitives" not in perf:
        res.fail(f"{label}: perf_stats.json missing 'triangles' or 'primitives'")
    return perf


def run_runtime_checks(out_dir: Path) -> CheckResult:
    res = CheckResult("Check 5: Sequential Godot Runtime, Shots & Tier Performance")

    godot_bin = shutil.which("godot")
    if not godot_bin:
        res.fail("godot binary not found on PATH")
        return res

    # Keep runtime artifacts strictly outside godot_project/
    try:
        out_dir.resolve().relative_to(GODOT_DIR.resolve())
        res.fail(f"Refusing out_dir inside godot_project/: {out_dir}")
        return res
    except ValueError:
        pass

    high_dir = out_dir / "high"
    low_dir = out_dir / "low"
    for d in (high_dir, low_dir):
        if d.exists():
            shutil.rmtree(d)
        d.mkdir(parents=True, exist_ok=True)

    # 5a. Sequential headless import
    rc, _, errs = run_subprocess_checked(
        [godot_bin, "--headless", "--path", str(GODOT_DIR), "--import", "--quit"],
        REPO_ROOT,
        timeout_s=180,
    )
    if rc != 0:
        res.fail(f"godot --import exited with code {rc}")
    for e in errs[:10]:
        res.fail(f"godot --import error: {e}")

    # Re-check VRAM compression after --import
    vram_post = check_vram_imports()
    if not vram_post.passed:
        for e in vram_post.errors:
            res.fail(f"Post-import VRAM check failed: {e}")

    # 5b. High mode (960x540)
    cmd_high = build_display_cmd([
        godot_bin, "--path", str(GODOT_DIR), "--resolution", "960x540",
        "--", f"--verify-shots={high_dir}",
    ])
    rc, _, errs = run_subprocess_checked(cmd_high, REPO_ROOT, timeout_s=240)
    if rc != 0:
        res.fail(f"High mode --verify-shots exited with code {rc}")
    for e in errs[:10]:
        res.fail(f"High mode log error: {e}")

    perf_high = validate_shot_set(high_dir, "High", res)
    if perf_high:
        h_fps = float(perf_high.get("fps", 0.0))
        h_draws = int(perf_high.get("draw_calls", 999999))
        h_tris = int(perf_high.get("triangles", perf_high.get("primitives", 9999999)))
        h_vram = float(perf_high.get("vram_mb", 0.0))
        res.info(f"High (960x540): fps={h_fps:.1f}, draw_calls={h_draws}, tris={h_tris}, vram_mb={h_vram:.2f}")
        if h_draws > 130:
            res.fail(f"High mode draw_calls={h_draws} exceeds guardrail (<= 130)")
        if h_tris > 210000:
            res.fail(f"High mode triangles={h_tris} exceeds guardrail (<= 210,000)")
        if h_fps <= 0.0:
            res.fail(f"High mode reported non-positive fps={h_fps}")
        elif h_fps < 24.0:
            res.warn(f"High mode fps={h_fps:.1f} below 24-30+ FPS reference target")

    # 5c. Low mode (960x540 --quality=low)
    cmd_low = build_display_cmd([
        godot_bin, "--path", str(GODOT_DIR), "--resolution", "960x540",
        "--", "--quality=low", f"--verify-shots={low_dir}",
    ])
    rc, _, errs = run_subprocess_checked(cmd_low, REPO_ROOT, timeout_s=240)
    if rc != 0:
        res.fail(f"Low mode --quality=low --verify-shots exited with code {rc}")
    for e in errs[:10]:
        res.fail(f"Low mode log error: {e}")

    perf_low = validate_shot_set(low_dir, "Low", res)
    if perf_low and perf_high:
        l_fps = float(perf_low.get("fps", 0.0))
        l_draws = int(perf_low.get("draw_calls", 999999))
        l_tris = int(perf_low.get("triangles", perf_low.get("primitives", 9999999)))
        l_vram = float(perf_low.get("vram_mb", 0.0))
        h_fps = float(perf_high.get("fps", 0.0))
        h_draws = int(perf_high.get("draw_calls", 0))
        h_tris = int(perf_high.get("triangles", perf_high.get("primitives", 0)))
        res.info(f"Low  (960x540): fps={l_fps:.1f}, draw_calls={l_draws}, tris={l_tris}, vram_mb={l_vram:.2f}")

        if l_draws >= h_draws:
            res.fail(f"Low mode draw_calls ({l_draws}) must be lower than High ({h_draws})")
        if l_tris >= h_tris:
            res.fail(f"Low mode triangles ({l_tris}) must be lower than High ({h_tris}) via shadow/reflection reductions")
        if l_fps <= 0.0:
            res.fail(f"Low mode reported non-positive fps={l_fps}")
        elif h_fps < 55.0 and l_fps <= h_fps:
            res.fail(f"Low mode fps ({l_fps:.1f}) must exceed High mode fps ({h_fps:.1f})")

    return res


# ---------------------------------------------------------------------------
# Check 6: Lightweight Behavioral & Input Probe (Temp Script in /var/tmp)
# ---------------------------------------------------------------------------

PROBE_GD_SCRIPT = r'''extends SceneTree

var _frames := 0
var _main: Node = null
var _stage := 0

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		push_error("PROBE_FAIL: cannot load res://scenes/main.tscn")
		quit(2)
		return
	_main = packed.instantiate()
	root.add_child(_main)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false

	if _stage == 0:
		if _main == null:
			quit(2)
			return true
		# 1. Verify presets & lighting switching
		var presets: Array = _main.get("presets")
		if presets.size() != 6:
			push_error("PROBE_FAIL: expected 6 presets, got %d" % presets.size())
			quit(3)
			return true
		for i in range(6):
			_main.call("apply_preset", i, true)
			if int(_main.get("active_preset_idx")) != i:
				push_error("PROBE_FAIL: apply_preset(%d) did not update active_preset_idx" % i)
				quit(4)
				return true

		_main.set("night_factor", 0.96)
		_main.set("target_night", 0.96)
		_main.call("_apply_lighting_state")
		_main.set("night_factor", 0.06)
		_main.set("target_night", 0.06)
		_main.call("_apply_lighting_state")

		# 2. Verify 3P mode & player lantern + visual
		_main.call("_set_view_mode", 1) # THIRD_PERSON
		if int(_main.get("view_mode")) != 1:
			push_error("PROBE_FAIL: failed to enter THIRD_PERSON")
			quit(5)
			return true
		var pv: Node3D = _main.get("player_visual")
		if pv == null or not pv.visible:
			push_error("PROBE_FAIL: player_visual not visible in 3P")
			quit(6)
			return true

		# 3. Verify Tour-to-1P over canal water falls back safely out of canal/pond
		_main.call("_set_view_mode", 2) # TOUR
		var cam: Camera3D = _main.get("camera")
		cam.global_position = Vector3(0.0, 2.5, 0.0)
		_main.call("_set_view_mode", 0) # FIRST_PERSON
		var player: CharacterBody3D = _main.get("player")
		var ppos: Vector3 = player.global_position
		if absf(ppos.x) < 2.0 and ppos.z > -24.0:
			push_error("PROBE_FAIL: Tour-to-1P spawned inside canal at %s" % str(ppos))
			quit(7)
			return true

		# 4. Verify TouchJoystick press + _input() release reset
		var joy: Control = _main.get("joystick")
		if joy == null:
			push_error("PROBE_FAIL: missing joystick")
			quit(8)
			return true
		var t_down := InputEventScreenTouch.new()
		t_down.index = 4
		t_down.pressed = true
		t_down.position = joy.size * 0.5 + Vector2(28.0, 0.0)
		joy.call("_gui_input", t_down)
		var out_down: Vector2 = joy.get("output")
		if out_down.length() <= 0.05:
			push_error("PROBE_FAIL: TouchJoystick did not respond to touch down")
			quit(9)
			return true
		var t_up := InputEventScreenTouch.new()
		t_up.index = 4
		t_up.pressed = false
		t_up.position = Vector2(-50.0, -50.0)
		joy.call("_input", t_up)
		var out_up: Vector2 = joy.get("output")
		if out_up != Vector2.ZERO:
			push_error("PROBE_FAIL: TouchJoystick did not reset on _input() release")
			quit(10)
			return true

		# 5. Verify Main._input() clears mouse_dragging and drag_touch_idx on release
		_main.set("mouse_dragging", true)
		var mb_up := InputEventMouseButton.new()
		mb_up.button_index = MOUSE_BUTTON_LEFT
		mb_up.pressed = false
		_main.call("_input", mb_up)
		if bool(_main.get("mouse_dragging")):
			push_error("PROBE_FAIL: Main._input() did not clear mouse_dragging")
			quit(11)
			return true

		_main.set("drag_touch_idx", 7)
		var dt_up := InputEventScreenTouch.new()
		dt_up.index = 7
		dt_up.pressed = false
		_main.call("_input", dt_up)
		if int(_main.get("drag_touch_idx")) != -1:
			push_error("PROBE_FAIL: Main._input() did not clear drag_touch_idx")
			quit(12)
			return true

		# 6. Verify quality toggle flips shadows & glow
		var was_high := bool(_main.get("high_quality"))
		_main.call("_toggle_quality")
		if bool(_main.get("high_quality")) == was_high:
			push_error("PROBE_FAIL: _toggle_quality() did not flip high_quality")
			quit(13)
			return true
		var sun: DirectionalLight3D = _main.get("sun_light")
		if bool(_main.get("high_quality")) == false and sun.shadow_enabled:
			push_error("PROBE_FAIL: Low quality kept sun_light.shadow_enabled=true")
			quit(14)
			return true

		print("PROBE_OK presets=%d player_pos=%s" % [presets.size(), str(ppos)])
		_main.queue_free()
		_main = null
		_stage = 1
		return false
	if _stage == 1:
		_stage = 2
		return false
	if _stage >= 2:
		quit(0)
		return true
	return false
'''


def run_behavioral_probe(out_dir: Path) -> CheckResult:
    res = CheckResult("Check 6: Headless Behavioral & Input Probe")

    godot_bin = shutil.which("godot")
    if not godot_bin:
        res.fail("godot binary not found on PATH")
        return res

    out_dir.mkdir(parents=True, exist_ok=True)
    probe_path = out_dir / "probe_runtime.gd"
    probe_path.write_text(PROBE_GD_SCRIPT, encoding="utf-8")
    try:
        rc, output, errs = run_subprocess_checked(
            [godot_bin, "--headless", "--path", str(GODOT_DIR), "--script", str(probe_path)],
            REPO_ROOT,
            timeout_s=120,
        )
        if rc != 0:
            res.fail(f"Behavioral probe exited with code {rc}")
        for e in errs[:10]:
            if "resources still in use at exit" in e:
                res.warn(f"Headless Dummy audio teardown quirk: {e}")
            else:
                res.fail(f"Behavioral probe error: {e}")
        if "PROBE_OK" not in output:
            res.fail("Behavioral probe did not emit PROBE_OK")
        else:
            for line in output.splitlines():
                if "PROBE_OK" in line:
                    res.info(line.strip())
    finally:
        if probe_path.exists():
            probe_path.unlink()

    return res


# ---------------------------------------------------------------------------
# Runner & Summary
# ---------------------------------------------------------------------------

def print_results(results: list[CheckResult]) -> int:
    total_fail = 0
    for r in results:
        status = "PASS" if r.passed else "FAIL"
        print(f"\n[{status}] {r.name}")
        for note in r.notes:
            print(f"  INFO: {note}")
        for warn in r.warnings:
            print(f"  WARN: {warn}")
        for err in r.errors:
            print(f"  FAIL: {err}")
        if not r.passed:
            total_fail += 1

    print("\n" + "=" * 60)
    passed_cnt = len(results) - total_fail
    print(f"Summary: {passed_cnt}/{len(results)} checks passed")
    return 0 if total_fail == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="PCTG Black-Box Acceptance & Integrity Verifier")
    parser.add_argument("--static", action="store_true", help="Run static Checks 1-4 only (default)")
    parser.add_argument("--run-runtime", action="store_true", help="Run Checks 1-4 + sequential Godot runtime Check 5")
    parser.add_argument("--run-probe", action="store_true", help="Run Checks 1-4 + headless behavioral probe Check 6")
    parser.add_argument("--all", action="store_true", help="Run all Checks 1-6 sequentially")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory outside repo (default: /var/tmp/pctg_verify)")
    args = parser.parse_args()

    results: list[CheckResult] = [
        check_polyhaven_and_textures(),
        check_vram_imports(),
        check_shaders(),
        check_gdscript_and_config(),
    ]

    if args.run_runtime or args.all:
        results.append(run_runtime_checks(args.out_dir))
    if args.run_probe or args.all:
        results.append(run_behavioral_probe(args.out_dir))

    return print_results(results)


if __name__ == "__main__":
    sys.exit(main())
