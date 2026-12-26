#!/usr/bin/env python3
"""
v4.0 Complete Mobile-Ready Huizhou Ancient Water Town (Wunvzhou-inspired) builder for Blender 5.3.1.

Key v4.0 upgrades (zero invisible walls, wide walkable town, real 2F sunset balcony):
  - Single-source-of-truth REAL visible barriers: continuous Jiangnan carved stone low railings
    (0.72m tall, 0.34m thick) along East/West canal banks with open pillar caps ONLY at
    bridge_flat (2.4m wide), bridge_arch (2.2m wide, 0.28m deck, 0.32m sloped parapets), and
    canal_steps (z in [0.4, 3.6], real low stone coping lip y=0.04, 0.34m thick).
  - ZERO fake sealed portals on West canal wall (replaced z=14.5 & z=-7.8 with glowing Huizhou
    arched lattice windows) and courtyard back wall (glowing carved lattice tea window).
  - Spacious East Promenade: east_stone_bench at (6.0, 14.75), east_tree_prom inside east_planter
    (6.6, 17.9), east_trash_bin at (6.6, -0.2), widened 1.85m East arcade (wall x=9.40, cols x=7.40),
    eye-level board_east_tea at (7.15, 1.35, -12.5).
  - Spacious Sweet Shop (甜颜蜜屿): x in [-6.80, -4.40], z in [2.40, 5.20], door z in [2.85, 4.65]
    (h=2.65m), counter x=-6.50, shelves, lantern, menu plaque, court_north trimmed to [-18.15, -6.90].
  - Open Persimmon Courtyard + REAL walkable 2F Sunset Balcony (Lầu Sân Hồng): removed blocking
    z=14.7 foreground tile wall (relocated as covered south-wall garden bench eave at z=17.3);
    walkable sloped wooden stairs (rx=+0.65159, z=15.6..11.6) to landing & 2F deck (y_top=3.05m)
    with solid 0.95m wooden railings (>=0.32m thick); court_tree_2 centered inside court_planter.
  - Spacious Hero Teahouse 茶决决: counter tucked flush at x=3.48 (covers 3.2,1.5,-21.0), compact
    tea tables at x=-1.55 -> >4.0m central aisle; ALL wall/railing colliders >=0.30m thick,
    ALL doors export col_thick=0.22; 7 fast-travel zones including 7. Lầu Sân Hồng.
  - Calibrated 6 camera presets, lights_warm capped at 7.
"""
import json
import math
import pathlib
import random
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

ROOT = pathlib.Path(__file__).resolve().parents[1]
TEX_DIR = ROOT / "godot_project" / "assets" / "textures"
OUT_BLEND = ROOT / "town_map.blend"
OUT_GLB = ROOT / "godot_project" / "assets" / "models" / "huizhou_town.glb"
OUT_META = ROOT / "godot_project" / "assets" / "models" / "town_meta.json"

WATER_Y = -0.55
RNG = random.Random(202612)


# Godot Y-up (gx, gy, gz) -> Blender Z-up (gx, -gz, gy)
def V(gx, gy, gz):
    return Vector((float(gx), float(-gz), float(gy)))


def ensure_mat_nodes(mat):
    if getattr(mat, "node_tree", None) is None:
        mat.use_nodes = True
    return mat.node_tree


def load_image(fname, colorspace="sRGB"):
    path = TEX_DIR / fname
    if not path.exists():
        raise FileNotFoundError(f"Missing texture: {path}")
    img = bpy.data.images.load(str(path), check_existing=True)
    try:
        img.colorspace_settings.name = colorspace
    except Exception:
        pass
    return img


def make_pbr_mat(name, albedo_file, nor_file=None, arm_file=None, rough=0.82, metal=0.0,
                 tint=None, emit_file=None, emit_color=None, emit_strength=0.0,
                 alpha_clip=False, double_sided=False):
    mat = bpy.data.materials.new(name=name)
    nt = ensure_mat_nodes(mat)
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (450, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (120, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal

    if albedo_file:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.location = (-360, 180)
        tex.image = load_image(albedo_file, "sRGB")
        if tint is not None:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[7].default_value = (tint[0], tint[1], tint[2], 1.0)
            mix.location = (-100, 180)
            nt.links.new(tex.outputs["Color"], mix.inputs[6])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_clip:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            bsdf.inputs["Specular IOR Level"].default_value = 0.22
            if hasattr(mat, "blend_method"):
                try:
                    mat.blend_method = "CLIP"
                    mat.alpha_threshold = 0.42
                except Exception:
                    pass
    elif tint is not None:
        bsdf.inputs["Base Color"].default_value = (tint[0], tint[1], tint[2], 1.0)

    if nor_file:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.location = (-420, -140)
        ntex.image = load_image(nor_file, "Non-Color")
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-140, -140)
        nmap.inputs["Strength"].default_value = 0.90
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if arm_file:
        atex = nt.nodes.new("ShaderNodeTexImage")
        atex.location = (-420, -380)
        atex.image = load_image(arm_file, "Non-Color")
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-140, -380)
        nt.links.new(atex.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])

    if emit_file:
        etex = nt.nodes.new("ShaderNodeTexImage")
        etex.location = (-360, 420)
        etex.image = load_image(emit_file, "sRGB")
        nt.links.new(etex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    elif emit_color is not None and emit_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emit_color[0], emit_color[1], emit_color[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength

    mat.use_backface_culling = not double_sided
    return mat


def make_emissive_mat(name, color, strength=2.2):
    return make_pbr_mat(name, None, rough=0.35, tint=color, emit_color=color, emit_strength=strength)


# ---------------------------------------------------------------------------
# Eave-glow & Contact-AO baking registry
# ---------------------------------------------------------------------------
EAVE_SOURCES = []  # (x0, y0, z0, x1, y1, z1, radius_down)


def register_eave_glow(x0, y0, z0, x1, y1, z1, reach=2.2):
    EAVE_SOURCES.append((x0, y0, z0, x1, y1, z1, reach))


# ---------------------------------------------------------------------------
# BMesh Batch with Vertex Colors (`Col`: R=eave_glow, G=ao, B=wetness)
# ---------------------------------------------------------------------------
class MeshBatch:
    def __init__(self, name, material, uv_scale=0.35, bake_col=True, recalc_normals=True):
        self.name = name
        self.material = material
        self.uv_scale = uv_scale
        self.bake_col = bake_col
        self.recalc_normals = recalc_normals
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def add_box(self, cx, cy, cz, sx, sy, sz, rot_y=0.0, rot_x=0.0, rot_z=0.0, uv_scale=None, uv_01=False):
        us = self.uv_scale if uv_scale is None else uv_scale
        mat_s = Matrix.Diagonal((sx, sz, sy, 1.0))
        rot = Matrix.Rotation(rot_y, 4, "Z") @ Matrix.Rotation(rot_x, 4, "X") @ Matrix.Rotation(-rot_z, 4, "Y")
        xf = Matrix.Translation(V(cx, cy, cz)) @ rot @ mat_s
        ret = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = ret["verts"]
        bmesh.ops.transform(self.bm, matrix=xf, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        for f in faces:
            if uv_01:
                self._apply_quad_uv_01(f)
            else:
                self._apply_box_uv(f, us)
        return faces

    def add_subdiv_wall(self, cx, cy, cz, sx, sy, sz, seg_h=6, seg_w=5, uv_scale=None):
        """Subdivided closed-manifold wall so vertex-baked eave amber wash & ground AO interpolate smoothly!"""
        us = self.uv_scale if uv_scale is None else uv_scale
        x0, x1 = cx - sx * 0.5, cx + sx * 0.5
        y0, y1 = cy - sy * 0.5, cy + sy * 0.5
        z0, z1 = cz - sz * 0.5, cz + sz * 0.5
        wall_verts = []

        def grid_face(p_fn, nu, nv):
            grid = []
            for iu in range(nu + 1):
                row = []
                for iv in range(nv + 1):
                    v = self.bm.verts.new(V(*p_fn(iu / nu, iv / nv)))
                    wall_verts.append(v)
                    row.append(v)
                grid.append(row)
            for iu in range(nu):
                for iv in range(nv):
                    try:
                        f = self.bm.faces.new([grid[iu][iv], grid[iu + 1][iv], grid[iu + 1][iv + 1], grid[iu][iv + 1]])
                        self._apply_box_uv(f, us)
                    except ValueError:
                        pass

        nz = max(1, seg_w if sz >= sx else 1)
        nx = max(1, seg_w if sx > sz else 1)
        grid_face(lambda u, v: (x1, y0 + (y1 - y0) * v, z1 + (z0 - z1) * u), nz, seg_h)  # +X
        grid_face(lambda u, v: (x0, y0 + (y1 - y0) * v, z0 + (z1 - z0) * u), nz, seg_h)  # -X
        grid_face(lambda u, v: (x0 + (x1 - x0) * u, y0 + (y1 - y0) * v, z1), nx, seg_h)  # +Z
        grid_face(lambda u, v: (x1 + (x0 - x1) * u, y0 + (y1 - y0) * v, z0), nx, seg_h)  # -Z
        grid_face(lambda u, v: (x0 + (x1 - x0) * u, y1, z1 + (z0 - z1) * v), 1, 1)       # +Y top
        grid_face(lambda u, v: (x0 + (x1 - x0) * u, y0, z0 + (z1 - z0) * v), 1, 1)       # -Y bottom
        bmesh.ops.remove_doubles(self.bm, verts=wall_verts, dist=1e-4)

    def add_quad(self, p0, p1, p2, p3, u0=0.0, v0=0.0, u1=1.0, v1=1.0, double=False):
        vs = [self.bm.verts.new(V(*p)) for p in (p0, p1, p2, p3)]
        try:
            f = self.bm.faces.new(vs)
            for loop, uv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
                loop[self.uv].uv = uv
        except ValueError:
            pass
        if double:
            vs2 = [self.bm.verts.new(V(*p)) for p in (p3, p2, p1, p0)]
            try:
                f2 = self.bm.faces.new(vs2)
                for loop, uv in zip(f2.loops, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]):
                    loop[self.uv].uv = uv
            except ValueError:
                pass

    def add_lathe(self, cx, cy, cz, profile, segs=14, cap_top=True, cap_bot=True, uv_radial=False, box_uv=False):
        rings = []
        y_min = min(p[1] for p in profile)
        y_max = max(p[1] for p in profile)
        r_max = max(max(p[0] for p in profile), 1e-4)
        for r, yo in profile:
            ring = []
            for s in range(segs):
                a = s * 2 * math.pi / segs
                ring.append(self.bm.verts.new(V(cx + math.cos(a) * r, cy + yo, cz + math.sin(a) * r)))
            rings.append(ring)
        for i in range(len(rings) - 1):
            v0 = (profile[i][1] - y_min) / max(y_max - y_min, 1e-4)
            v1 = (profile[i + 1][1] - y_min) / max(y_max - y_min, 1e-4)
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = self.bm.faces.new([rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]])
                    if box_uv:
                        self._apply_box_uv(f, self.uv_scale)
                    elif uv_radial:
                        for loop in f.loops:
                            d = loop.vert.co - V(cx, cy, cz)
                            loop[self.uv].uv = (0.5 + d.x / (2.05 * r_max), 0.5 + d.y / (2.05 * r_max))
                    else:
                        for loop, uv in zip(f.loops, [(s / segs, v0), ((s + 1) / segs, v0), ((s + 1) / segs, v1), (s / segs, v1)]):
                            loop[self.uv].uv = uv
                except ValueError:
                    pass
        if cap_bot and profile[0][0] > 0.004:
            try:
                f = self.bm.faces.new(list(reversed(rings[0])))
                self._apply_box_uv(f, self.uv_scale)
            except ValueError:
                pass
        if cap_top and profile[-1][0] > 0.004:
            try:
                f = self.bm.faces.new(rings[-1])
                self._apply_box_uv(f, self.uv_scale)
            except ValueError:
                pass

    def add_cylinder(self, cx, cy, cz, r_bot, r_top, height, segs=10, rot_euler_bl=(0, 0, 0), cap_ends=True):
        xf = Matrix.Translation(V(cx, cy, cz)) @ Euler(rot_euler_bl, "XYZ").to_matrix().to_4x4()
        ret = bmesh.ops.create_cone(
            self.bm, cap_ends=cap_ends, cap_tris=False, segments=segs,
            radius1=r_bot, radius2=r_top, depth=height, matrix=xf
        )
        verts = ret["verts"]
        for f in {f for v in verts for f in v.link_faces}:
            self._apply_box_uv(f, self.uv_scale)

    def add_uv_sphere(self, cx, cy, cz, rx, ry, rz, u_seg=10, v_seg=7):
        xf = Matrix.Translation(V(cx, cy, cz)) @ Matrix.Diagonal((rx, rz, ry, 1.0))
        ret = bmesh.ops.create_uvsphere(self.bm, u_segments=u_seg, v_segments=v_seg, radius=1.0, matrix=xf)
        verts = ret["verts"]
        c_bl = V(cx, cy, cz)
        for f in {f for v in verts for f in v.link_faces}:
            for loop in f.loops:
                p = loop.vert.co - c_bl
                u = (math.atan2(p.y, p.x) / (2 * math.pi)) + 0.5
                v = (p.z / max(ry, 1e-4)) * 0.5 + 0.5
                loop[self.uv].uv = (u, v)

    def add_tube_segment(self, p0, p1, r0, r1, segs=7):
        a, b = V(*p0), V(*p1)
        d = b - a
        ln = d.length
        if ln < 1e-4:
            return
        mid = (a + b) * 0.5
        quat = Vector((0, 0, 1)).rotation_difference(d.normalized())
        xf = Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
        ret = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r0, radius2=r1, depth=ln, matrix=xf
        )
        verts = ret["verts"]
        for f in {f for v in verts for f in v.link_faces}:
            self._apply_box_uv(f, 0.9)

    def add_smooth_spline_branch(self, pts, radii, segs=7, uv_v_scale=0.6):
        """Seamless continuous lofted spline tube (parallel-transport rings, zero cone-seam kinks!)."""
        if len(pts) < 2:
            return
        bpts = [V(*p) for p in pts]
        tangents = []
        n = len(bpts)
        for i in range(n):
            if i == 0:
                t = bpts[1] - bpts[0]
            elif i == n - 1:
                t = bpts[-1] - bpts[-2]
            else:
                t = bpts[i + 1] - bpts[i - 1]
            if t.length < 1e-5:
                t = Vector((0, 0, 1))
            tangents.append(t.normalized())

        ref = Vector((1, 0, 0)) if abs(tangents[0].x) < 0.8 else Vector((0, 1, 0))
        norm_v = tangents[0].cross(ref).normalized()
        binorm_v = tangents[0].cross(norm_v).normalized()

        rings = []
        dist_acc = [0.0]
        for i in range(1, n):
            dist_acc.append(dist_acc[-1] + (bpts[i] - bpts[i - 1]).length)

        for i in range(n):
            if i > 0:
                q = tangents[i - 1].rotation_difference(tangents[i])
                norm_v = (q @ norm_v).normalized()
                binorm_v = tangents[i].cross(norm_v).normalized()
            r = max(0.004, radii[i])
            ring = []
            for s in range(segs):
                a = s * 2 * math.pi / segs
                offset = (norm_v * math.cos(a) + binorm_v * math.sin(a)) * r
                ring.append(self.bm.verts.new(bpts[i] + offset))
            rings.append(ring)

        for i in range(n - 1):
            v0 = dist_acc[i] * uv_v_scale
            v1 = dist_acc[i + 1] * uv_v_scale
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = self.bm.faces.new([rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]])
                    for loop, uv in zip(f.loops, [(s / segs, v0), ((s + 1) / segs, v0), ((s + 1) / segs, v1), (s / segs, v1)]):
                        loop[self.uv].uv = uv
                except ValueError:
                    pass
        try:
            f0 = self.bm.faces.new(list(reversed(rings[0])))
            self._apply_box_uv(f0, self.uv_scale)
        except ValueError:
            pass
        try:
            f1 = self.bm.faces.new(rings[-1])
            self._apply_box_uv(f1, self.uv_scale)
        except ValueError:
            pass

    def add_curved_roof_slope(self, x0, x1, z0, z1, y_top, y_bot, sag=0.22, eave_curl=0.18,
                              thickness=0.14, seg_u=8, seg_v=5, along_z=True, return_eave_pts=False):
        top_grid, bot_grid = [], []
        eave_pts = []
        for iu in range(seg_u + 1):
            tu = iu / seg_u
            end_factor = (2.0 * abs(tu - 0.5)) ** 2.4
            row_t, row_b = [], []
            for iv in range(seg_v + 1):
                tv = iv / seg_v
                y = y_top + (y_bot - y_top) * tv - sag * math.sin(math.pi * tv) + eave_curl * end_factor * (tv ** 1.45)
                if along_z:
                    x = x0 + (x1 - x0) * tv
                    z = z0 + (z1 - z0) * tu
                else:
                    x = x0 + (x1 - x0) * tu
                    z = z0 + (z1 - z0) * tv
                row_t.append(self.bm.verts.new(V(x, y, z)))
                row_b.append(self.bm.verts.new(V(x, y - thickness, z)))
                if iv == seg_v:
                    eave_pts.append((x, y - thickness, z))
            top_grid.append(row_t)
            bot_grid.append(row_b)

        def mf(vs, uvs):
            try:
                f = self.bm.faces.new(vs)
                for loop, uv in zip(f.loops, uvs):
                    loop[self.uv].uv = uv
            except ValueError:
                pass

        span_u = abs((z1 - z0) if along_z else (x1 - x0))
        span_v = abs((x1 - x0) if along_z else (z1 - z0))
        tile_u = max(1.0, span_u * 0.52)
        tile_v = max(1.0, span_v * 0.52)
        for iu in range(seg_u):
            for iv in range(seg_v):
                tu0, tu1 = iu / seg_u * tile_u, (iu + 1) / seg_u * tile_u
                tv0, tv1 = iv / seg_v * tile_v, (iv + 1) / seg_v * tile_v
                mf([top_grid[iu][iv], top_grid[iu + 1][iv], top_grid[iu + 1][iv + 1], top_grid[iu][iv + 1]],
                   [(tu0, tv0), (tu1, tv0), (tu1, tv1), (tu0, tv1)])
                mf([bot_grid[iu][iv], bot_grid[iu][iv + 1], bot_grid[iu + 1][iv + 1], bot_grid[iu + 1][iv]],
                   [(tu0, tv0), (tu0, tv1), (tu1, tv1), (tu1, tv0)])
        for iu in range(seg_u):
            mf([top_grid[iu][seg_v], top_grid[iu + 1][seg_v], bot_grid[iu + 1][seg_v], bot_grid[iu][seg_v]], [(0, 0), (1, 0), (1, 0.2), (0, 0.2)])
            mf([bot_grid[iu][0], bot_grid[iu + 1][0], top_grid[iu + 1][0], top_grid[iu][0]], [(0, 0), (1, 0), (1, 0.2), (0, 0.2)])
        for iv in range(seg_v):
            mf([bot_grid[0][iv], top_grid[0][iv], top_grid[0][iv + 1], bot_grid[0][iv + 1]], [(0, 0), (0.2, 0), (0.2, 1), (0, 1)])
            mf([top_grid[seg_u][iv], bot_grid[seg_u][iv], bot_grid[seg_u][iv + 1], top_grid[seg_u][iv + 1]], [(0, 0), (0.2, 0), (0.2, 1), (0, 1)])
        return eave_pts if return_eave_pts else None

    def _apply_box_uv(self, face, scale):
        face.normal_update()
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            p = loop.vert.co
            if az >= ax and az >= ay:
                loop[self.uv].uv = (p.x * scale, p.y * scale)
            elif ax >= ay:
                loop[self.uv].uv = (p.y * scale, p.z * scale)
            else:
                loop[self.uv].uv = (p.x * scale, p.z * scale)

    def _apply_quad_uv_01(self, face):
        for loop, uv in zip(face.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
            loop[self.uv].uv = uv

    def finalize(self, collection, smooth=False, split_sharp_deg=None):
        if len(self.bm.verts) == 0:
            self.bm.free()
            return None
        if self.recalc_normals:
            bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        if smooth and split_sharp_deg is not None:
            thresh = math.radians(split_sharp_deg)
            sharp_edges = [
                e for e in self.bm.edges
                if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > thresh
            ]
            if sharp_edges:
                bmesh.ops.split_edges(self.bm, edges=sharp_edges)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        if smooth:
            mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))

        if self.bake_col:
            ca = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
            verts = mesh.vertices
            v_cols = []
            for v in verts:
                gx, gy, gz = v.co.x, v.co.z, -v.co.y
                glow = 0.0
                for x0, y0, z0, x1, y1, z1, reach in EAVE_SOURCES:
                    dy = y0 - gy
                    if -0.28 <= dy <= reach:
                        vx, vz = x1 - x0, z1 - z0
                        l2 = vx * vx + vz * vz
                        t = 0.0 if l2 < 1e-5 else max(0.0, min(1.0, ((gx - x0) * vx + (gz - z0) * vz) / l2))
                        px, pz = x0 + vx * t, z0 + vz * t
                        dh = math.hypot(gx - px, gz - pz)
                        if dh < 1.35:
                            w_v = math.exp(-max(0.0, dy) * (1.68 / max(reach, 0.4)))
                            w_h = math.exp(-(dh * dh) / 0.58)
                            g_val = w_v * w_h
                            if g_val > glow:
                                glow = g_val
                ao = 1.0
                if gy < 0.9:
                    ao = 0.56 + 0.44 * max(0.0, gy / 0.9)
                if glow > 0.35 and gy > 2.2:
                    ao = min(ao, 0.90)
                wet = 0.0
                if gy < 0.08:
                    wet = max(0.0, min(1.0, (0.08 - gy) / 0.65))
                elif gy < 1.15:
                    wet = 0.35 * (1.0 - gy / 1.15)
                v_cols.append((min(1.0, glow), max(0.32, min(1.0, ao)), wet, 1.0))

            for poly in mesh.polygons:
                nz = poly.normal.z
                n_ao = 0.72 if nz < -0.4 else (0.94 if abs(nz) < 0.25 else 1.0)
                for li in poly.loop_indices:
                    vi = mesh.loops[li].vertex_index
                    r, g, b, a = v_cols[vi]
                    ca.data[li].color = (r, g * n_ao, b, a)

        obj = bpy.data.objects.new(self.name, mesh)
        obj.data.materials.append(self.material)
        collection.objects.link(obj)
        return obj


# ---------------------------------------------------------------------------
# Initialize scene & shared materials
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col_main = bpy.data.collections.new("HuizhouTown")
scene.collection.children.link(col_main)

M = {
    "plaster": make_pbr_mat("Mat_Plaster", "plaster_huizhou_albedo.jpg", "plaster_huizhou_nor.jpg", "plaster_huizhou_arm.jpg", rough=0.88),
    "plaster_aged": make_pbr_mat("Mat_PlasterAged", "plaster_aged_albedo.jpg", "plaster_huizhou_nor.jpg", "plaster_huizhou_arm.jpg", rough=0.92),
    "roof": make_pbr_mat("Mat_RoofTile", "roof_tile_albedo.jpg", "roof_tile_nor.jpg", "roof_tile_arm.jpg", rough=0.68),
    "paving": make_pbr_mat("Mat_Paving", "paving_bluestone_albedo.jpg", "paving_bluestone_nor.jpg", "paving_bluestone_arm.jpg", rough=0.74),
    "wood_dark": make_pbr_mat("Mat_WoodDark", "wood_dark_albedo.jpg", "wood_dark_nor.jpg", "wood_dark_arm.jpg", rough=0.70),
    "wood_warm": make_pbr_mat("Mat_WoodWarm", "wood_warm_albedo.jpg", "wood_dark_nor.jpg", None, rough=0.62),
    "stone": make_pbr_mat("Mat_StoneMoss", "stone_moss_albedo.jpg", "stone_moss_nor.jpg", "stone_moss_arm.jpg", rough=0.84),
    "stone_carved": make_pbr_mat("Mat_StoneCarved", None, rough=0.78, tint=(0.64, 0.62, 0.59)),
    "brass": make_pbr_mat("Mat_Brass", None, rough=0.30, metal=0.88, tint=(0.86, 0.66, 0.28)),
    "brick_lattice": make_pbr_mat("Mat_BrickLattice", "brick_lattice.png", rough=0.85, alpha_clip=True, double_sided=True),
    "led_amber": make_emissive_mat("Mat_LED_Amber", (1.0, 0.44, 0.04), strength=1.8),
    "window_glow": make_pbr_mat("Mat_WindowGlow", "window_glow_fret.png", rough=0.45, emit_file="window_glow_fret.png", emit_strength=1.35, double_sided=True),
    "lantern_red": make_pbr_mat("Mat_LanternRed", "lantern_red.png", rough=0.52, emit_file="lantern_red.png", emit_strength=1.45),
    "lantern_amber": make_emissive_mat("Mat_LanternAmber", (1.0, 0.46, 0.06), strength=1.75),
    "carp_lantern": make_pbr_mat("Mat_CarpLantern", "carp_lantern.png", rough=0.45, emit_file="carp_lantern.png", emit_strength=1.35, double_sided=True),
    "bark": make_pbr_mat("Mat_Bark", "wood_bark_albedo.jpg", "wood_bark_nor.jpg", None, rough=0.92),
    "persimmon": make_pbr_mat("Mat_Persimmon", None, rough=0.30, tint=(0.88, 0.14, 0.03), emit_color=(0.32, 0.04, 0.01), emit_strength=0.04),
    "ceramic_dark": make_pbr_mat("Mat_CeramicDark", None, rough=0.12, tint=(0.07, 0.03, 0.02)),
    "umbrella": make_pbr_mat("Mat_Umbrella", "umbrella_oilpaper.png", rough=0.68, double_sided=True),
    "poem_pendant": make_pbr_mat("Mat_PoemPendant", "poem_pendant.png", rough=0.5, emit_file="poem_pendant.png", emit_strength=1.45, alpha_clip=True, double_sided=True),
    "medallion": make_pbr_mat("Mat_Medallion", "huizhou_medallion.png", rough=0.86, double_sided=True),
    "frieze": make_pbr_mat("Mat_Frieze", "huizhou_frieze.png", rough=0.86, double_sided=True),
    "chalkboard": make_pbr_mat("Mat_Chalkboard", "chalkboard_menu.png", rough=0.82, double_sided=True),
    "sign_chajuejue_h": make_pbr_mat("Mat_Sign_ChaJueJue_H", "sign_chajuejue_h.png", rough=0.45, emit_file="sign_chajuejue_h_emit.png", emit_strength=2.2, double_sided=True),
    "sign_chajuejue_v": make_pbr_mat("Mat_Sign_ChaJueJue_V", "sign_chajuejue_v.png", rough=0.5, emit_file="sign_chajuejue_v.png", emit_strength=1.4, double_sided=True),
    "sign_tianyan_v": make_pbr_mat("Mat_Sign_TianYan_V", "sign_tianyan_v.png", rough=0.4, emit_file="sign_tianyan_v_emit.png", emit_strength=2.4, double_sided=True),
    "banner_ruyi": make_pbr_mat("Mat_Banner_RuYi", "banner_ruyi.png", rough=0.9, double_sided=True),
    "couplet_l": make_pbr_mat("Mat_Couplet_L", "couplet_left.png", rough=0.85, double_sided=True),
    "couplet_r": make_pbr_mat("Mat_Couplet_R", "couplet_right.png", rough=0.85, double_sided=True),
    "sign_shop_tea": make_pbr_mat("Mat_Sign_ShopTea", "sign_shop_tea.png", rough=0.45, emit_file="sign_shop_tea.png", emit_strength=1.3, double_sided=True),
    "sign_shop_craft": make_pbr_mat("Mat_Sign_ShopCraft", "sign_shop_craft.png", rough=0.45, emit_file="sign_shop_craft.png", emit_strength=1.3, double_sided=True),
    "willow": make_pbr_mat("Mat_Willow", "willow_frond.png", rough=0.75, alpha_clip=True, double_sided=True),
    "leaf": make_pbr_mat("Mat_LeafCluster", "leaf_cluster.png", rough=0.78, alpha_clip=True, double_sided=True),
    "flower_red": make_pbr_mat("Mat_FlowerRed", "flower_cluster_red.png", rough=0.68, alpha_clip=True, double_sided=True),
    "ivy": make_pbr_mat("Mat_Ivy", "ivy_vine.png", rough=0.76, alpha_clip=True, double_sided=True),
    "lotus_leaf": make_pbr_mat("Mat_LotusLeaf", "lotus_leaf.png", rough=0.68, alpha_clip=True, double_sided=True),
    "lotus_bloom": make_pbr_mat("Mat_LotusBloom", "lotus_bloom.png", rough=0.58, alpha_clip=True, double_sided=True),
    "water_canal": make_pbr_mat("Mat_WaterCanal", None, rough=0.05, tint=(0.06, 0.08, 0.12), double_sided=True),
    "water_pond": make_pbr_mat("Mat_WaterPond", None, rough=0.04, tint=(0.05, 0.07, 0.10), double_sided=True),
    "hills": make_pbr_mat("Mat_DistantHills", None, rough=0.98, tint=(0.14, 0.16, 0.20), double_sided=True),
    "magenta_uplight": make_emissive_mat("Mat_MagentaUplight", (1.0, 0.10, 0.38), strength=2.6),
    "soil": make_pbr_mat("Mat_Soil", None, rough=0.96, tint=(0.15, 0.11, 0.08)),
    "boat_hull": make_pbr_mat("Mat_BoatHull", "wood_dark_albedo.jpg", rough=0.60, tint=(0.65, 0.44, 0.32)),
    "boat_awning": make_pbr_mat("Mat_BoatAwning", None, rough=0.80, tint=(0.12, 0.11, 0.11)),
}

B = {
    "plaster": MeshBatch("Town_Plaster", M["plaster"], uv_scale=0.20),
    "plaster_aged": MeshBatch("Town_PlasterAged", M["plaster_aged"], uv_scale=0.22),
    "roof": MeshBatch("Town_Roof", M["roof"], uv_scale=0.55),
    "paving": MeshBatch("Town_Paving", M["paving"], uv_scale=0.28),
    "wood_dark": MeshBatch("Town_WoodDark", M["wood_dark"], uv_scale=0.45),
    "wood_warm": MeshBatch("Town_WoodWarm", M["wood_warm"], uv_scale=0.45),
    "stone": MeshBatch("Town_Stone", M["stone"], uv_scale=0.35),
    "stone_carved": MeshBatch("Town_StoneCarved", M["stone_carved"], uv_scale=0.45, bake_col=True),
    "brass": MeshBatch("Town_Brass", M["brass"], uv_scale=1.0, bake_col=False),
    "brick_lattice": MeshBatch("Town_BrickLattice", M["brick_lattice"], uv_scale=1.2, bake_col=False, recalc_normals=False),
    "led_amber": MeshBatch("Town_LED_Amber", M["led_amber"], bake_col=False),
    "window_glow": MeshBatch("Town_WindowGlow", M["window_glow"], uv_scale=0.5, bake_col=False, recalc_normals=False),
    "lantern_red": MeshBatch("Town_LanternRed", M["lantern_red"], bake_col=False),
    "lantern_amber": MeshBatch("Town_LanternAmber", M["lantern_amber"], bake_col=False),
    "carp_lantern": MeshBatch("Town_CarpLantern", M["carp_lantern"], bake_col=False, recalc_normals=False),
    "bark": MeshBatch("Town_Bark", M["bark"], uv_scale=0.85),
    "persimmon": MeshBatch("Town_Persimmons", M["persimmon"], bake_col=False),
    "ceramic_dark": MeshBatch("Town_Ceramic", M["ceramic_dark"], bake_col=False),
    "umbrella": MeshBatch("Town_Umbrella", M["umbrella"], bake_col=False, recalc_normals=False),
    "poem_pendant": MeshBatch("Town_PoemPendant", M["poem_pendant"], bake_col=False, recalc_normals=False),
    "medallion": MeshBatch("Town_Medallions", M["medallion"], bake_col=False, recalc_normals=False),
    "frieze": MeshBatch("Town_Frieze", M["frieze"], bake_col=False, recalc_normals=False),
    "chalkboard": MeshBatch("Town_Chalkboard", M["chalkboard"], bake_col=False, recalc_normals=False),
    "magenta_uplight": MeshBatch("Town_PondUplight", M["magenta_uplight"], bake_col=False),
    "soil": MeshBatch("Town_Soil", M["soil"], uv_scale=0.4, bake_col=False),
    "props_detail": MeshBatch("Props_DetailStone", M["stone_carved"], uv_scale=0.45, bake_col=True),
    "sky_plaster": MeshBatch("Env_Sky_Plaster", M["plaster"], uv_scale=0.20),
    "sky_roof": MeshBatch("Env_Sky_Roof", M["roof"], uv_scale=0.55),
    "sky_wood_dark": MeshBatch("Env_Sky_WoodDark", M["wood_dark"], uv_scale=0.45),
    "sky_window_glow": MeshBatch("Env_Sky_WindowGlow", M["window_glow"], uv_scale=0.5, bake_col=False, recalc_normals=False),
    "sign_cjj_h": MeshBatch("Sign_ChaJueJue_H", M["sign_chajuejue_h"], bake_col=False, recalc_normals=False),
    "sign_cjj_v": MeshBatch("Sign_ChaJueJue_V", M["sign_chajuejue_v"], bake_col=False, recalc_normals=False),
    "sign_ty_v": MeshBatch("Sign_TianYan_V", M["sign_tianyan_v"], bake_col=False, recalc_normals=False),
    "banner_ruyi": MeshBatch("Banner_RuYi", M["banner_ruyi"], bake_col=False, recalc_normals=False),
    "couplet_l": MeshBatch("Couplet_Left", M["couplet_l"], bake_col=False, recalc_normals=False),
    "couplet_r": MeshBatch("Couplet_Right", M["couplet_r"], bake_col=False, recalc_normals=False),
    "sign_tea": MeshBatch("Sign_ShopTea", M["sign_shop_tea"], bake_col=False, recalc_normals=False),
    "sign_craft": MeshBatch("Sign_ShopCraft", M["sign_shop_craft"], bake_col=False, recalc_normals=False),
    "willow": MeshBatch("Foliage_Willow", M["willow"], bake_col=False, recalc_normals=False),
    "leaf": MeshBatch("Foliage_Leaves", M["leaf"], bake_col=False, recalc_normals=False),
    "flower_red": MeshBatch("Foliage_FlowersRed", M["flower_red"], bake_col=False, recalc_normals=False),
    "ivy": MeshBatch("Foliage_Ivy", M["ivy"], bake_col=False, recalc_normals=False),
    "lotus_leaf": MeshBatch("Foliage_LotusLeaves", M["lotus_leaf"], bake_col=False, recalc_normals=False),
    "lotus_bloom": MeshBatch("Foliage_LotusBlooms", M["lotus_bloom"], bake_col=False, recalc_normals=False),
    "water_canal": MeshBatch("Water_Canal", M["water_canal"], bake_col=False, recalc_normals=False),
    "water_pond": MeshBatch("Water_Pond", M["water_pond"], bake_col=False, recalc_normals=False),
    "boat_hull": MeshBatch("Boat_Hull", M["boat_hull"]),
    "boat_awning": MeshBatch("Boat_Awning", M["boat_awning"], bake_col=False),
    "boat_lantern": MeshBatch("Boat_Lantern", M["lantern_amber"], bake_col=False),
    "hills": MeshBatch("Env_DistantHills", M["hills"], bake_col=False, recalc_normals=False),
}

META = {
    "water_y": WATER_Y,
    "spawn_1p": [4.4, 0.05, 18.0],
    "spawn_yaw_deg": 22.0,
    "walk_decks": [],
    "colliders": [],
    "solid_props": [],
    "doors": [],
    "interactables": [],
    "zones": [],
    "map_shapes": {
        "water": [],
        "walkways": [],
        "courtyards": [],
        "piers": [],
        "bridges": [],
        "buildings": [],
        "interiors": [],
    },
    "lights_warm": [],
    "lights_purple_spots": [],
    "lantern_points": [],
    "boat_origin": [-2.8, WATER_Y, -31.2],
    "boat_dock_exit": [-2.8, 0.08, -28.0],
    "presets": [],
}


def add_collider(cx, cy, cz, sx, sy, sz, tag="", rot_z=0.0):
    rec = {"c": [round(cx, 3), round(cy, 3), round(cz, 3)], "s": [round(sx, 3), round(sy, 3), round(sz, 3)], "tag": tag}
    if abs(rot_z) > 1e-4:
        rec["rz"] = round(rot_z, 5)
    META["colliders"].append(rec)


def add_solid_prop(name, x, y, z):
    META["solid_props"].append({"name": name, "x": round(x, 3), "y": round(y, 3), "z": round(z, 3)})


def add_stone_balustrade(x0, z0, x1, z1, height=0.72, thick=0.34, tag="", emit_collider=True, end_caps=True, post_spacing=2.2):
    """Carved Jiangnan Huizhou stone low balustrade matching collider 1:1 (zero invisible barriers!)."""
    dx, dz = x1 - x0, z1 - z0
    length = math.hypot(dx, dz)
    if length < 0.1:
        return
    cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    along_x = abs(dx) >= abs(dz)
    body_t = max(0.24, thick - 0.04)
    sx, sz = (length, body_t) if along_x else (body_t, length)
    # Stone base plinth curb
    B["stone"].add_box(cx, 0.09, cz, length if along_x else thick, 0.18, thick if along_x else length)
    # Top overhanging carved coping rail
    cap_y = height - 0.055
    B["stone_carved"].add_box(cx, cap_y, cz, length if along_x else thick, 0.11, thick if along_x else length)
    # Recessed stone panel waist with openwork balusters so water light filters through
    rail_h = max(0.22, height - 0.29)
    rail_cy = 0.18 + rail_h * 0.5
    core_t = max(0.12, thick * 0.42)
    B["stone_carved"].add_box(cx, rail_cy, cz, length * 0.98 if along_x else core_t, rail_h * 0.34, core_t if along_x else length * 0.98)
    # Square carved stone pillar posts & lotus caps (compute posts first so balusters skip buried overlap)
    post_pts = []
    if end_caps or length >= post_spacing:
        n_posts = max(2, int(round(length / post_spacing)) + 1)
        for pi in range(n_posts):
            t = pi / max(1, n_posts - 1)
            px = x0 + dx * t
            pz = z0 + dz * t
            # Inset end pillars slightly inside [x0,z0]..[x1,z1] so openings stay exact
            if pi == 0 and length > thick:
                px += (dx / length) * (thick * 0.44)
                pz += (dz / length) * (thick * 0.44)
            elif pi == n_posts - 1 and length > thick:
                px -= (dx / length) * (thick * 0.44)
                pz -= (dz / length) * (thick * 0.44)
            post_pts.append((px, pz))
    n_bal = max(2, int(length / 0.78))
    for bi in range(n_bal):
        tb = (bi + 0.5) / n_bal
        bx, bz = x0 + dx * tb, z0 + dz * tb
        if any(math.hypot(bx - px, bz - pz) < thick * 0.72 for px, pz in post_pts):
            continue
        B["stone_carved"].add_box(bx, rail_cy, bz, 0.09 if along_x else core_t * 1.15, rail_h, core_t * 1.15 if along_x else 0.09)
    for px, pz in post_pts:
        p_h = height + 0.07
        B["stone_carved"].add_box(px, p_h * 0.5, pz, thick, p_h, thick)
        B["props_detail"].add_lathe(px, p_h, pz, [(0.115, 0.0), (0.125, 0.065), (0.035, 0.145)], segs=6, cap_bot=False, box_uv=True)
    if emit_collider:
        ct = max(0.30, thick)
        csx, csz = (length, ct) if along_x else (ct, length)
        col_h = height + 0.08
        add_collider(cx, col_h * 0.5, cz, csx, col_h, csz, tag)


def add_walk_deck(cx, cy_top, cz, sx, sz, thick=0.30, tag="", rot_z=0.0, rot_x=0.0, surface="stone"):
    # Adjust box center perpendicular to inclined surface so top face always passes through (cx, cy_top, cz)
    cy = cy_top - (thick * 0.5) * math.cos(rot_x) * math.cos(rot_z)
    cz_adj = cz - (thick * 0.5) * math.sin(rot_x)
    cx_adj = cx + (thick * 0.5) * math.sin(rot_z)
    rec = {
        "c": [round(cx_adj, 3), round(cy, 3), round(cz_adj, 3)],
        "s": [round(sx, 3), round(thick, 3), round(sz, 3)],
        "rz": round(rot_z, 5),
        "tag": tag,
        "surface": surface,
    }
    if abs(rot_x) > 1e-4:
        rec["rx"] = round(rot_x, 5)
    META["walk_decks"].append(rec)


def make_hinged_door_obj(name, pivot_gx, pivot_gy, pivot_gz, leaf_offset_xyz, sx, sy, sz,
                         open_angle_deg, label, closed_by_default=True, mat_key="wood_dark",
                         brass_side=0.0, lattice=False):
    """Creates a separate pivot-origin mesh object in GLB so Godot swings it around its real hinge."""
    db = MeshBatch(name, M[mat_key], uv_scale=0.6, bake_col=False)
    ox, oy, oz = leaf_offset_xyz
    # Frame/stile panel centered at local offset (ox, oy, oz) relative to hinge pivot (0,0,0)
    if lattice:
        db.add_box(ox, oy * 0.42, oz, sx, sy * 0.38, sz)
        db.add_box(ox, oy + sy * 0.42, oz, sx, sy * 0.16, sz)
        # Side stiles + lattice muntins so warm teahouse glow shines right through doors!
        along_x = (sx >= sz)
        span = sx if along_x else sz
        for frac in (-0.44, -0.15, 0.15, 0.44):
            off = frac * span
            if along_x:
                db.add_box(ox + off, oy, oz, 0.06, sy, sz)
            else:
                db.add_box(ox, oy, oz + off, sx, sy, 0.06)
        for fy in (0.48, 0.64, 0.80):
            db.add_box(ox, fy * sy, oz, sx * (0.98 if along_x else 0.90), 0.045, sz * (0.90 if along_x else 0.98))
    else:
        db.add_box(ox, oy, oz, sx, sy, sz)
        # Raised cross-panel trim
        trim_s = 0.03
        if sx >= sz:
            db.add_box(ox, oy + sy * 0.18, oz, sx * 0.78, sy * 0.28, sz + trim_s)
            db.add_box(ox, oy - sy * 0.20, oz, sx * 0.78, sy * 0.28, sz + trim_s)
        else:
            db.add_box(ox, oy + sy * 0.18, oz, sx + trim_s, sy * 0.28, sz * 0.78)
            db.add_box(ox, oy - sy * 0.20, oz, sx + trim_s, sy * 0.28, sz * 0.78)
    obj = db.finalize(col_main, smooth=False)
    obj.location = V(pivot_gx, pivot_gy, pivot_gz)
    # Add tiny brass handle mesh as child of door so it swings together
    if abs(brass_side) > 0.01:
        hb = MeshBatch(name + "_Knob", M["brass"], uv_scale=1.0, bake_col=False)
        if sx >= sz:
            hx = ox + brass_side * sx * 0.34
            hb.add_uv_sphere(hx, oy, oz + sz * 0.62, 0.042, 0.042, 0.032, u_seg=6, v_seg=4)
            hb.add_uv_sphere(hx, oy, oz - sz * 0.62, 0.042, 0.042, 0.032, u_seg=6, v_seg=4)
        else:
            hz = oz + brass_side * sz * 0.34
            hb.add_uv_sphere(ox + sx * 0.62, oy, hz, 0.032, 0.042, 0.042, u_seg=6, v_seg=4)
            hb.add_uv_sphere(ox - sx * 0.62, oy, hz, 0.032, 0.042, 0.042, u_seg=6, v_seg=4)
        hobj = hb.finalize(col_main, smooth=True)
        hobj.parent = obj
    META["doors"].append({
        "name": name,
        "label": label,
        "pivot": [round(pivot_gx, 3), round(pivot_gy, 3), round(pivot_gz, 3)],
        "leaf_offset": [round(ox, 3), round(oy, 3), round(oz, 3)],
        "leaf_size": [round(sx, 3), round(sy, 3), round(sz, 3)],
        "col_thick": 0.22,
        "open_angle_deg": round(open_angle_deg, 1),
        "closed_by_default": bool(closed_by_default),
    })
    return obj


def add_led_strip(x0, y0, z0, x1, y1, z1, thickness=0.036, register_reach=2.6):
    cx, cy, cz = (x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5
    sx = max(thickness, abs(x1 - x0))
    sy = max(thickness, abs(y1 - y0))
    sz = max(thickness, abs(z1 - z0))
    B["led_amber"].add_box(cx, cy, cz, sx, sy, sz)
    if register_reach > 0:
        register_eave_glow(x0, y0, z0, x1, y1, z1, reach=register_reach)


def add_hanging_lantern(gx, gy, gz, style="red", r=0.20, h=0.40, cord_len=0.45):
    B["wood_dark"].add_cylinder(gx, gy + h * 0.5 + cord_len * 0.5, gz, 0.013, 0.013, cord_len, segs=5)
    cap_prof = [(r * 0.42, 0.0), (r * 0.62, 0.03), (r * 0.56, 0.07), (r * 0.36, 0.09)]
    B["wood_dark"].add_lathe(gx, gy + h * 0.46, gz, cap_prof, segs=8, cap_bot=False)
    B["wood_dark"].add_lathe(gx, gy - h * 0.54, gz, list(reversed(cap_prof)), segs=8, cap_top=False)
    target = B["lantern_red"] if style == "red" else B["lantern_amber"]
    target.add_uv_sphere(gx, gy, gz, r, h * 0.52, r, u_seg=8, v_seg=6)
    B["lantern_red" if style == "red" else "brass"].add_cylinder(gx, gy - h * 0.5 - 0.14, gz, 0.022, 0.008, 0.24, segs=6)
    META["lantern_points"].append([round(gx, 2), round(gy, 2), round(gz, 2), style])


def add_carp_lantern(gx, gy, gz, yaw=0.0, scale=1.0):
    """Sculpted curved Huizhou carp lantern (鱼灯) with splayed translucent tail & bamboo cord."""
    B["wood_dark"].add_cylinder(gx, gy + 0.58 * scale, gz, 0.010, 0.010, 0.90 * scale, segs=5)
    c, s = math.cos(yaw), math.sin(yaw)
    segs_u, segs_v = 12, 8
    rings = []
    half_len = 0.44 * scale
    for iu in range(segs_u + 1):
        t = iu / segs_u
        zl = half_len * (1.0 - 2.0 * t)
        arch = math.sin(t * math.pi)
        w = (0.105 * arch ** 0.72 + 0.018) * scale
        h = (0.195 * arch ** 0.78 + 0.028) * scale
        y_off = math.sin(t * math.pi * 1.15) * 0.03 * scale
        ring = []
        for iv in range(segs_v):
            a = iv * 2 * math.pi / segs_v
            xl = math.cos(a) * w
            yl = math.sin(a) * h + y_off
            wx = gx + xl * c + zl * s
            wz = gz - xl * s + zl * c
            ring.append((wx, gy + yl, wz, t, iv / segs_v))
        rings.append(ring)
    for iu in range(segs_u):
        for iv in range(segs_v):
            ivn = (iv + 1) % segs_v
            p0 = rings[iu][iv]; p1 = rings[iu + 1][iv]
            p2 = rings[iu + 1][ivn]; p3 = rings[iu][ivn]
            B["carp_lantern"].add_quad(p0[:3], p1[:3], p2[:3], p3[:3], p0[3], p0[4], p1[3], p2[4])
    tx = gx - half_len * s
    tz = gz - half_len * c
    for ang_f in (-0.28, 0.28):
        fx = tx - (0.24 * scale) * math.sin(yaw + ang_f)
        fz = tz - (0.24 * scale) * math.cos(yaw + ang_f)
        B["lantern_red"].add_quad((tx, gy - 0.05 * scale, tz), (fx, gy - 0.19 * scale, fz),
                                  (fx, gy + 0.22 * scale, fz), (tx, gy + 0.06 * scale, tz), double=True)
    B["lantern_amber"].add_quad((gx + 0.10 * s * scale, gy + 0.18 * scale, gz + 0.10 * c * scale),
                                (gx - 0.16 * s * scale, gy + 0.16 * scale, gz - 0.16 * c * scale),
                                (gx - 0.20 * s * scale, gy + 0.26 * scale, gz - 0.20 * c * scale),
                                (gx + 0.04 * s * scale, gy + 0.27 * scale, gz + 0.04 * c * scale), double=True)


def add_leaf_puff(batch, cx, cy, cz, radius=0.8, count=5, vertical_stretch=0.85):
    for _ in range(count):
        ox = RNG.uniform(-radius * 0.45, radius * 0.45)
        oy = RNG.uniform(-radius * 0.28, radius * 0.28) * vertical_stretch
        oz = RNG.uniform(-radius * 0.45, radius * 0.45)
        ang = RNG.uniform(0, math.pi)
        w = radius * RNG.uniform(0.95, 1.48)
        h = w * vertical_stretch * RNG.uniform(0.85, 1.15)
        dx, dz = math.cos(ang) * w * 0.5, math.sin(ang) * w * 0.5
        batch.add_quad((cx + ox - dx, cy + oy - h * 0.5, cz + oz - dz),
                       (cx + ox + dx, cy + oy - h * 0.5, cz + oz + dz),
                       (cx + ox + dx, cy + oy + h * 0.5, cz + oz + dz),
                       (cx + ox - dx, cy + oy + h * 0.5, cz + oz - dz), double=True)


def add_matouqiang_wall(x, z_center, width_z, base_h, step_heights, face_dir=1, thick=0.58,
                        led=True, medallion=True, frieze=True, lean_skyline=False, openings=None):
    """High-craft stepped Huizhou horse-head wall with real walk-through portal openings."""
    pb = B["sky_plaster"] if lean_skyline else B["plaster"]
    rb = B["sky_roof"] if lean_skyline else B["roof"]
    n = len(step_heights)
    seg_z = width_z / n
    z_start = z_center - width_z * 0.5
    seg_h = 3 if lean_skyline else 7
    seg_w = 2 if lean_skyline else 3
    ops = openings or []
    for i, h in enumerate(step_heights):
        zc = z_start + (i + 0.5) * seg_z
        za, zb = zc - seg_z * 0.5, zc + seg_z * 0.5
        # Cut vertical opening intervals cleanly so doorways are truly hollow & walkable!
        cuts = [(za, zb)]
        for oz0, oz1, oh in ops:
            nxt = []
            for a, b in cuts:
                if oz1 <= a + 0.02 or oz0 >= b - 0.02:
                    nxt.append((a, b))
                else:
                    if a < oz0 - 0.02:
                        nxt.append((a, oz0))
                    # Header above opening
                    ov0, ov1 = max(a, oz0), min(b, oz1)
                    if h > oh + 0.05:
                        pb.add_subdiv_wall(x, oh + (h - oh) * 0.5, (ov0 + ov1) * 0.5, thick, h - oh, ov1 - ov0 + 0.04, seg_h=3, seg_w=2)
                    if b > oz1 + 0.02:
                        nxt.append((oz1, b))
            cuts = nxt
        for a, b in cuts:
            w_sub = b - a
            zc_sub = (a + b) * 0.5
            pb.add_subdiv_wall(x, h * 0.5, zc_sub, thick, h, w_sub + 0.04, seg_h=seg_h, seg_w=max(1, seg_w))
            if not lean_skyline:
                B["plaster_aged"].add_box(x + face_dir * 0.018, 0.52, zc_sub, thick + 0.02, 1.04, w_sub + 0.04)
                B["stone_carved"].add_box(x + face_dir * 0.04, 1.06, zc_sub, thick + 0.06, 0.07, w_sub + 0.06)
        if not lean_skyline:
            pil_z = zc - seg_z * 0.49
            in_op_h = 0.0
            for oz0, oz1, oh in ops:
                if oz0 - 0.05 < pil_z < oz1 + 0.05:
                    in_op_h = max(in_op_h, oh)
            if h > in_op_h + 0.05:
                B["stone_carved"].add_box(x + face_dir * (thick * 0.5 + 0.015), in_op_h + (h - in_op_h) * 0.5, pil_z, 0.06, h - in_op_h, 0.14)
        cap_y = h + 0.13
        rb.add_box(x, cap_y, zc, thick + 0.48, 0.20, seg_z + 0.34)
        if not lean_skyline:
            B["stone_carved"].add_box(x, cap_y + 0.13, zc, thick + 0.20, 0.09, seg_z + 0.36)
        for side_s in (-1, 1):
            hz = zc + side_s * (seg_z * 0.49)
            rb.add_box(x, cap_y + 0.20, hz, thick + 0.54, 0.18, 0.14)
            if not lean_skyline:
                B["stone_carved"].add_box(x, cap_y + 0.33, hz + side_s * 0.05, thick + 0.32, 0.13, 0.11)
        if led:
            lx = x + face_dir * (thick * 0.5 + 0.04)
            add_led_strip(lx, h - 0.04, zc - seg_z * 0.49, lx, h - 0.04, zc + seg_z * 0.49, thickness=0.036, register_reach=2.8)
        if frieze and not lean_skyline and i in (0, n - 1):
            fx = x + face_dir * (thick * 0.5 + 0.025)
            fw = min(1.55, seg_z * 0.72)
            fh = 0.58
            fy = h - 0.52
            B["stone_carved"].add_box(fx, fy, zc, 0.04, fh + 0.08, fw + 0.08)
            fx2 = fx + face_dir * 0.028
            if face_dir > 0:
                B["frieze"].add_quad((fx2, fy - fh * 0.5, zc + fw * 0.5), (fx2, fy - fh * 0.5, zc - fw * 0.5),
                                     (fx2, fy + fh * 0.5, zc - fw * 0.5), (fx2, fy + fh * 0.5, zc + fw * 0.5))
            else:
                B["frieze"].add_quad((fx2, fy - fh * 0.5, zc - fw * 0.5), (fx2, fy - fh * 0.5, zc + fw * 0.5),
                                     (fx2, fy + fh * 0.5, zc + fw * 0.5), (fx2, fy + fh * 0.5, zc - fw * 0.5))
    if medallion:
        tall_i = max(range(n), key=lambda k: step_heights[k])
        mz = z_start + (tall_i + 0.5) * seg_z
        my = step_heights[tall_i] - 0.85
        mx = x + face_dir * (thick * 0.5 + 0.03)
        B["stone_carved"].add_box(mx, my, mz, 0.05, 0.96, 0.96)
        mx2 = mx + face_dir * 0.03
        if face_dir > 0:
            B["medallion"].add_quad((mx2, my - 0.42, mz + 0.42), (mx2, my - 0.42, mz - 0.42), (mx2, my + 0.42, mz - 0.42), (mx2, my + 0.42, mz + 0.42))
        else:
            B["medallion"].add_quad((mx2, my - 0.42, mz - 0.42), (mx2, my - 0.42, mz + 0.42), (mx2, my + 0.42, mz + 0.42), (mx2, my + 0.42, mz - 0.42))


def add_stone_portal_frame(x, y_base, z, width=1.9, height=2.95, face_dir=1, open_through=False):
    """Deeply carved multi-stepped Huizhou stone portal (门楼) with recessed dark interior, frieze & tile hood."""
    sill_h = 0.06 if open_through else 0.18
    B["stone_carved"].add_box(x + face_dir * 0.16, y_base + sill_h * 0.5, z, 0.56, sill_h, width + 0.86)
    for s in (-1, 1):
        pz = z + s * (width * 0.5 + 0.18)
        B["stone_carved"].add_box(x + face_dir * 0.12, y_base + 0.25, pz, 0.42, 0.50, 0.42)
        B["stone_carved"].add_box(x + face_dir * 0.12, y_base + height * 0.5, pz, 0.38, height, 0.34)
        B["stone_carved"].add_box(x + face_dir * 0.24, y_base + height - 0.15, pz, 0.28, 0.30, 0.26)
    B["stone_carved"].add_box(x + face_dir * 0.14, y_base + height + 0.22, z, 0.42, 0.42, width + 0.84)
    # Carved stucco frieze tablet above portal lintel (f_17!)
    fx = x + face_dir * 0.37
    fy = y_base + height + 0.22
    fw, fh = width * 0.78, 0.34
    if face_dir > 0:
        B["frieze"].add_quad((fx, fy - fh * 0.5, z + fw * 0.5), (fx, fy - fh * 0.5, z - fw * 0.5),
                             (fx, fy + fh * 0.5, z - fw * 0.5), (fx, fy + fh * 0.5, z + fw * 0.5))
    else:
        B["frieze"].add_quad((fx, fy - fh * 0.5, z - fw * 0.5), (fx, fy - fh * 0.5, z + fw * 0.5),
                             (fx, fy + fh * 0.5, z + fw * 0.5), (fx, fy + fh * 0.5, z - fw * 0.5))
    B["stone_carved"].add_box(x + face_dir * 0.28, y_base + height + 0.52, z, 0.58, 0.20, width + 1.08)
    B["stone_carved"].add_box(x + face_dir * 0.36, y_base + height + 0.68, z, 0.70, 0.12, width + 1.26)
    if face_dir > 0:
        B["roof"].add_curved_roof_slope(x - 0.05, x + 0.84, z - width * 0.5 - 0.68, z + width * 0.5 + 0.68,
                                         y_base + height + 1.12, y_base + height + 0.66, sag=0.06, eave_curl=0.14, along_z=True, seg_u=6, seg_v=3)
    else:
        B["roof"].add_curved_roof_slope(x + 0.05, x - 0.84, z - width * 0.5 - 0.68, z + width * 0.5 + 0.68,
                                         y_base + height + 1.12, y_base + height + 0.66, sag=0.06, eave_curl=0.14, along_z=True, seg_u=6, seg_v=3)
    add_led_strip(x + face_dir * 0.50, y_base + height + 0.58, z - width * 0.55,
                  x + face_dir * 0.50, y_base + height + 0.58, z + width * 0.55, thickness=0.035, register_reach=2.2)
    if not open_through:
        # Deeply recessed dark interior alcove + paneled doors + brass knockers
        B["wood_dark"].add_box(x - face_dir * 0.12, y_base + height * 0.5, z, 0.16, height - 0.06, width)
        B["wood_dark"].add_box(x - face_dir * 0.02, y_base + height * 0.5, z, 0.06, height - 0.06, 0.08)
        for s in (-1, 1):
            B["brass"].add_uv_sphere(x + face_dir * 0.02, y_base + 1.32, z + s * 0.18, 0.04, 0.06, 0.06, u_seg=8, v_seg=6)


def add_planter_bed(cx, cz, sx, sz, h=0.48, rim_t=0.14):
    """4-sided carved stone planter box with recessed visible dark soil bed (no concrete lid over soil!)."""
    # Lower mossy masonry box
    B["stone"].add_box(cx, h * 0.42, cz, sx, h * 0.84, sz)
    # 4-sided beveled carved stone coping rim around perimeter (top at y = h + 0.04)
    rim_y = h - 0.01
    rim_h = 0.10
    cap_sx = sx + 0.08
    cap_sz = sz + 0.08
    inner_sx = max(0.08, cap_sx - 2.0 * rim_t)
    inner_sz = max(0.08, cap_sz - 2.0 * rim_t)
    B["stone_carved"].add_box(cx, rim_y, cz - (cap_sz - rim_t) * 0.5, cap_sx, rim_h, rim_t)
    B["stone_carved"].add_box(cx, rim_y, cz + (cap_sz - rim_t) * 0.5, cap_sx, rim_h, rim_t)
    B["stone_carved"].add_box(cx - (cap_sx - rim_t) * 0.5, rim_y, cz, rim_t, rim_h, inner_sz)
    B["stone_carved"].add_box(cx + (cap_sx - rim_t) * 0.5, rim_y, cz, rim_t, rim_h, inner_sz)
    # Dark soil clearly visible inside the coping rim!
    B["soil"].add_box(cx, h - 0.06, cz, inner_sx + 0.02, 0.12, inner_sz + 0.02)


def add_arched_stone_window(x, y_sill, z, width=1.18, height=1.55, face_dir=1, open_angle=1.22):
    """Authentic Huizhou arched stone window (圆拱窗) with open wooden lattice shutters & stucco frieze lunette!"""
    r_arch = width * 0.5
    h_rect = height - r_arch
    # Stone sill + jambs
    B["stone_carved"].add_box(x + face_dir * 0.12, y_sill - 0.06, z, 0.34, 0.12, width + 0.36)
    for s in (-1, 1):
        B["stone_carved"].add_box(x + face_dir * 0.08, y_sill + h_rect * 0.5, z + s * (r_arch + 0.09), 0.24, h_rect, 0.18)
    # Curved stone voussoir arch surround (9 segments)
    n_v = 9
    for i in range(n_v):
        ang = math.pi * (i + 0.5) / n_v
        vy = y_sill + h_rect + math.sin(ang) * (r_arch + 0.09)
        vz = z + math.cos(ang) * (r_arch + 0.09)
        B["stone_carved"].add_box(x + face_dir * 0.09, vy, vz, 0.24, 0.20, 0.20, rot_x=ang - math.pi * 0.5)
    # Recessed glowing interior panel cleanly in front of plaster wall (face_dir*0.04) & behind stone jambs (face_dir*0.08)
    ix = x + face_dir * 0.04
    if face_dir > 0:
        B["window_glow"].add_quad((ix, y_sill, z + r_arch), (ix, y_sill, z - r_arch),
                                  (ix, y_sill + h_rect + r_arch * 0.72, z - r_arch), (ix, y_sill + h_rect + r_arch * 0.72, z + r_arch))
    else:
        B["window_glow"].add_quad((ix, y_sill, z - r_arch), (ix, y_sill, z + r_arch),
                                  (ix, y_sill + h_rect + r_arch * 0.72, z + r_arch), (ix, y_sill + h_rect + r_arch * 0.72, z - r_arch))
    # Stucco landscape frieze lunette directly above arch (f_20 & f_26!)
    fy = y_sill + height + 0.34
    fw, fh = width + 0.18, 0.52
    B["stone_carved"].add_box(x + face_dir * 0.06, fy, z, 0.14, fh + 0.10, fw + 0.12)
    B["stone_carved"].add_box(x + face_dir * 0.14, fy + fh * 0.5 + 0.08, z, 0.24, 0.09, fw + 0.26)
    fx2 = x + face_dir * 0.14
    if face_dir > 0:
        B["frieze"].add_quad((fx2, fy - fh * 0.5, z + fw * 0.5), (fx2, fy - fh * 0.5, z - fw * 0.5),
                             (fx2, fy + fh * 0.5, z - fw * 0.5), (fx2, fy + fh * 0.5, z + fw * 0.5))
    else:
        B["frieze"].add_quad((fx2, fy - fh * 0.5, z - fw * 0.5), (fx2, fy - fh * 0.5, z + fw * 0.5),
                             (fx2, fy + fh * 0.5, z + fw * 0.5), (fx2, fy + fh * 0.5, z - fw * 0.5))
    # Two open angled wooden lattice casement shutters swung outward!
    leaf_w = width * 0.46
    leaf_h = h_rect + 0.10
    for s_side in (-1, 1):
        hinge_z = z + s_side * r_arch
        hinge_x = x + face_dir * 0.16
        # Swung outward: rot_y rotates leaf away from wall
        rot = -s_side * open_angle * face_dir
        cz_mid = hinge_z + math.cos(rot) * (-s_side * leaf_w * 0.5)
        cx_mid = hinge_x - math.sin(rot) * (-s_side * leaf_w * 0.5)
        # Outer stiles + horizontal rails + lattice muntins
        for d_frac in (-0.45, 0.0, 0.45):
            px = hinge_x - math.sin(rot) * (-s_side * leaf_w * (0.5 + d_frac))
            pz = hinge_z + math.cos(rot) * (-s_side * leaf_w * (0.5 + d_frac))
            B["wood_warm"].add_box(px, y_sill + leaf_h * 0.5, pz, 0.04, leaf_h, 0.045, rot_y=rot)
        for ry_f in (0.04, 0.34, 0.66, 0.96):
            B["wood_warm"].add_box(cx_mid, y_sill + leaf_h * ry_f, cz_mid, 0.04, 0.045, leaf_w, rot_y=rot)


def _catmull_rom(pts, steps_per_seg=4):
    if len(pts) < 2:
        return pts
    ext = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = Vector(ext[i - 1]), Vector(ext[i]), Vector(ext[i + 1]), Vector(ext[i + 2])
        for s in range(steps_per_seg):
            t = s / steps_per_seg
            t2, t3 = t * t, t * t * t
            pos = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append((pos.x, pos.y, pos.z))
    out.append(pts[-1])
    return out


def add_persimmon_tree(base_x, base_y, base_z, scale=1.0, lean_x=0.30, lean_z=-0.16, seed=42, fruit_count=160, arch_dir=None):
    """Seamless Catmull-Rom spline-lofted persimmon tree (ZERO cone seams!) with calyx-capped fruit."""
    rng = random.Random(seed)
    branch_tips = []

    # Root flare buttresses smoothly blended into trunk base
    for k in range(5):
        a = k * 2 * math.pi / 5.0 + rng.uniform(-0.25, 0.25)
        rx, rz = base_x + math.cos(a) * 0.40 * scale, base_z + math.sin(a) * 0.40 * scale
        B["bark"].add_smooth_spline_branch(
            [(base_x, base_y + 0.52 * scale, base_z), (base_x + math.cos(a) * 0.22 * scale, base_y + 0.16 * scale, base_z + math.sin(a) * 0.22 * scale), (rx, base_y - 0.04, rz)],
            [0.12 * scale, 0.08 * scale, 0.04 * scale], segs=6
        )

    def grow(p0, direction, length, r0, depth):
        segs = 5 if depth == 0 else (4 if depth == 1 else 3)
        cur = Vector(p0)
        d = Vector(direction).normalized()
        r = r0
        ctrl_pts = [(cur.x, cur.y, cur.z)]
        ctrl_rads = [r]
        for s in range(segs):
            step_l = length / segs
            twist = Vector((rng.uniform(-0.34, 0.34), rng.uniform(-0.10, 0.16), rng.uniform(-0.34, 0.34)))
            if depth == 0 and arch_dir is not None and s >= 2:
                twist += Vector(arch_dir) * 0.32
            if depth >= 2 and s >= segs - 2:
                twist.y -= 0.24  # graceful weeping fruiting twigs
            d = (d + twist).normalized()
            cur = cur + d * step_l
            r = r * (0.82 if depth == 0 else 0.72)
            ctrl_pts.append((cur.x, cur.y, cur.z))
            ctrl_rads.append(max(0.010 * scale, r))
            if depth >= 2:
                branch_tips.append(cur.copy())

        smooth_pts = _catmull_rom(ctrl_pts, steps_per_seg=3 if depth == 0 else (2 if depth == 1 else 1))
        smooth_rads = []
        n_sp = len(smooth_pts)
        for i in range(n_sp):
            t = i / max(1, n_sp - 1)
            idx = t * (len(ctrl_rads) - 1)
            i0 = min(len(ctrl_rads) - 2, int(idx))
            fr = idx - i0
            smooth_rads.append(ctrl_rads[i0] * (1.0 - fr) + ctrl_rads[i0 + 1] * fr)
        branch_segs = 7 if depth == 0 else (5 if depth == 1 else (4 if depth == 2 else 3))
        B["bark"].add_smooth_spline_branch(smooth_pts, smooth_rads, segs=branch_segs)

        if depth < 3:
            n_ch = 3 if depth < 2 else 2
            for k in range(n_ch):
                ang = k * (2 * math.pi / n_ch) + rng.uniform(-0.55, 0.55)
                spread = 0.58 if depth == 0 else 0.72
                cd = (d + Vector((math.cos(ang) * spread, rng.uniform(0.08, 0.38), math.sin(ang) * spread)))
                if arch_dir is not None and depth == 0:
                    cd += Vector(arch_dir) * 0.35
                grow(cur, cd.normalized(), length * rng.uniform(0.70, 0.88), max(0.012 * scale, r * 0.84), depth + 1)

    grow((base_x, base_y, base_z), (lean_x, 1.0, lean_z), 2.85 * scale, 0.19 * scale, 0)
    rng.shuffle(branch_tips)
    chosen = branch_tips[:fruit_count]
    while len(chosen) < fruit_count and branch_tips:
        t = rng.choice(branch_tips)
        chosen.append(t + Vector((rng.uniform(-0.34, 0.34), rng.uniform(-0.26, 0.14), rng.uniform(-0.34, 0.34))) * scale)
    for pt in chosen:
        fr = rng.uniform(0.052, 0.082) * scale
        B["persimmon"].add_uv_sphere(pt.x, pt.y - fr * 0.62, pt.z, fr * 1.15, fr * 0.80, fr * 1.15, u_seg=5, v_seg=3)
        # 4-leaf dark calyx skirt on hero foreground persimmon tree only (saves hidden distant tris)
        if scale >= 1.0:
            B["bark"].add_cylinder(pt.x, pt.y - fr * 0.06, pt.z, fr * 0.48, fr * 0.14, fr * 0.22, segs=4, cap_ends=False)


# ===========================================================================
# 1. GROUND, CANAL, EMBANKMENTS, BRIDGES, CONTINUOUS BALUSTRADES & STEPS
# ===========================================================================
B["soil"].add_box(0.0, -1.35, -1.0, 4.4, 0.25, 48.0)  # canal bed
B["soil"].add_box(-7.0, -1.45, -34.0, 44.0, 0.25, 24.0)  # pond bed

B["water_canal"].add_quad((-1.82, WATER_Y, 20.4), (1.82, WATER_Y, 20.4), (1.82, WATER_Y, -22.2), (-1.82, WATER_Y, -22.2))
B["water_pond"].add_quad((-28.0, WATER_Y, -22.0), (16.0, WATER_Y, -22.0), (16.0, WATER_Y, -44.0), (-28.0, WATER_Y, -44.0))

# Embankment walls + beveled overhanging coping stones
B["stone"].add_box(-2.05, -0.58, 0.0, 0.52, 1.24, 44.0)
B["stone_carved"].add_box(-1.95, 0.02, 0.0, 0.36, 0.10, 44.0)
# East embankment split cleanly around descend-to-water step recess at z in [0.4, 3.6]!
B["stone"].add_box(2.05, -0.58, 12.8, 0.52, 1.24, 18.4)
B["stone_carved"].add_box(1.95, 0.02, 12.8, 0.36, 0.10, 18.4)
B["stone"].add_box(2.05, -0.58, -10.8, 0.52, 1.24, 22.4)
B["stone_carved"].add_box(1.95, 0.02, -10.8, 0.36, 0.10, 22.4)
# Culvert headwall neatly finishing canal north edge beneath teahouse forecourt terrace (z = -18.15)
B["stone"].add_box(0.0, -0.34, -18.15, 3.84, 0.68, 0.36)

# East bank stepped nook descending cleanly into canal water (z in [0.4, 3.6], step_4 dry at y=-0.46!)
# Positioned x=3.46 -> 2.26 so even a radius=0.42m capsule stands cleanly on step_4 without coping overlap!
B["stone"].add_box(3.80, -0.58, 2.0, 0.34, 1.16, 3.88)
for sz_cheek in (0.23, 3.77):
    B["stone"].add_box(2.80, -0.58, sz_cheek, 1.68, 1.24, 0.34)
    B["stone_carved"].add_box(2.80, 0.36, sz_cheek, 1.72, 0.72, 0.34)
    B["props_detail"].add_lathe(1.96, 0.72, sz_cheek, [(0.115, 0.0), (0.125, 0.065), (0.035, 0.145)], segs=6, cap_bot=False, box_uv=True)
    B["props_detail"].add_lathe(3.52, 0.72, sz_cheek, [(0.115, 0.0), (0.125, 0.065), (0.035, 0.145)], segs=6, cap_bot=False, box_uv=True)
    add_collider(2.80, 0.40, sz_cheek, 1.68, 0.80, 0.34, "canal_step_cheek_n" if sz_cheek < 2.0 else "canal_step_cheek_s")
for s in range(5):
    step_y = -0.06 - s * 0.10
    step_x = 3.46 - s * 0.30
    if s == 0:
        B["paving"].add_box(3.46, step_y - 0.12, 2.0, 0.42, 0.24, 3.20)
        B["stone_carved"].add_box(3.32, step_y - 0.01, 2.0, 0.06, 0.05, 3.20)
    elif s == 4:
        # Flush straight into canal_step_edge coping lip (zero visual hole!)
        B["paving"].add_box(2.14, step_y - 0.12, 2.0, 0.58, 0.24, 3.20)
        B["stone_carved"].add_box(1.94, step_y - 0.01, 2.0, 0.06, 0.05, 3.20)
    else:
        B["paving"].add_box(step_x, step_y - 0.12, 2.0, 0.38, 0.24, 3.20)
        B["stone_carved"].add_box(step_x - 0.15, step_y - 0.01, 2.0, 0.06, 0.05, 3.20)
# Real visible low carved stone coping lip overlooking water (1:1 visual & collider at x=1.88, ZERO overhang over water!)
B["stone"].add_box(1.88, -0.26, 2.0, 0.30, 0.56, 3.20)
B["stone_carved"].add_box(1.88, 0.02, 2.0, 0.32, 0.04, 3.22)
add_collider(1.88, -0.31, 2.0, 0.32, 0.70, 3.20, "canal_step_edge")

# Walkways & plazas (widened East arcade out to x=9.80, forecourt apron to z=-18.15!)
B["paving"].add_box(-3.2, -0.15, 0.0, 2.9, 0.30, 44.0)
B["paving"].add_box(6.0, -0.15, 13.8, 8.2, 0.30, 20.4)    # East south (z in 3.6..24.0, x in 1.9..10.1)
B["paving"].add_box(6.0, -0.15, -10.8, 8.2, 0.30, 22.4)   # East north (z in -22.0..0.4)
B["paving"].add_box(6.8, -0.15, 2.0, 6.4, 0.30, 3.2)      # East mid behind steps (x in 3.6..10.0, z in 0.4..3.6)
B["paving"].add_box(0.0, -0.15, 22.5, 19.0, 0.30, 5.0)
B["paving"].add_box(-6.0, -0.15, -21.15, 36.0, 0.30, 6.0) # North plaza + teahouse forecourt apron (z in -24.15..-18.15)
B["stone"].add_box(-11.0, -0.60, -24.1, 24.0, 1.15, 0.65)
B["stone_carved"].add_box(-11.0, 0.02, -24.1, 24.2, 0.10, 0.78)
B["stone"].add_box(7.8, -0.60, -24.1, 7.2, 1.15, 0.65)
B["stone_carved"].add_box(7.8, 0.02, -24.1, 7.4, 0.10, 0.78)
B["paving"].add_box(13.5, -0.15, -33.0, 5.2, 0.30, 24.0)
B["stone"].add_box(-7.0, -0.58, -41.6, 44.0, 1.20, 0.70)
B["stone_carved"].add_box(-7.0, 0.02, -41.6, 44.2, 0.10, 0.84)
B["paving"].add_box(-7.0, -0.15, -43.5, 44.0, 0.30, 3.6)

# Slim West Canal Planter Beds tucked behind continuous West stone balustrade (x in [-2.55, -2.13])
# Split cleanly around bridge_arch, bridge_flat, SweetShop doorway & Courtyard doorway!
for pi, (pz0, pz1) in enumerate([(-14.38, -6.02), (-2.98, 2.55), (4.95, 8.20), (10.90, 19.60)]):
    plen = pz1 - pz0
    pzc = (pz0 + pz1) * 0.5
    add_planter_bed(-2.34, pzc, 0.42, plen, h=0.44, rim_t=0.09)
    add_collider(-2.34, 0.25, pzc, 0.44, 0.50, plen, f"west_planter_{pi}")
    add_solid_prop(f"west_planter_{pi}", -2.34, 0.25, pzc)
    n_cl = max(3, int(plen / 0.85))
    for k in range(n_cl):
        fz = pz0 + 0.42 + k * (plen - 0.84) / max(1, n_cl - 1) if n_cl > 1 else pzc
        add_leaf_puff(B["leaf"], -2.32, 0.68, fz, radius=0.46, count=3, vertical_stretch=0.72)
        if k % 2 == 0:
            add_leaf_puff(B["flower_red"], -2.28, 0.82, fz + 0.10, radius=0.34, count=2, vertical_stretch=0.72)
# Trailing greenery along canal waterline banks
for fz in [-13.4, -11.0, -7.8, -1.8, 5.8, 9.2]:
    add_leaf_puff(B["leaf"], -1.84, 0.12, fz, radius=0.42, count=2, vertical_stretch=0.60)
    add_leaf_puff(B["leaf"], 1.84, 0.04, fz + 0.5, radius=0.36, count=2, vertical_stretch=0.58)

# Foreground East promenade planter bed (z in [16.4, 19.4]) — houses east_tree_prom cleanly inside stone curb!
add_planter_bed(6.60, 17.90, 1.44, 3.00, h=0.58, rim_t=0.16)
add_collider(6.60, 0.45, 17.90, 1.54, 0.90, 3.12, "east_planter")
add_solid_prop("east_planter", 6.60, 0.45, 17.90)
for fz in [16.85, 17.90, 18.95]:
    add_leaf_puff(B["leaf"], 6.50, 0.88, fz, radius=0.56, count=3, vertical_stretch=0.78)
    add_leaf_puff(B["flower_red"], 6.32, 0.96, fz + 0.14, radius=0.42, count=2, vertical_stretch=0.72)

# Continuous Jiangnan Carved Stone Low Railings (0.72m tall, 0.34m thick) — ZERO bollards, ZERO invisible canal walls!
add_stone_balustrade(-1.96, -18.15, -1.96, -17.22, height=0.72, thick=0.34, tag="canal_rail_w_0")
add_stone_balustrade(-1.96, -14.38, -1.96, -6.02, height=0.72, thick=0.34, tag="canal_rail_w_1")
add_stone_balustrade(-1.96, -2.98, -1.96, 20.00, height=0.72, thick=0.34, tag="canal_rail_w_2")
add_stone_balustrade(1.96, -18.15, 1.96, -17.22, height=0.72, thick=0.34, tag="canal_rail_e_0")
add_stone_balustrade(1.96, -14.38, 1.96, -6.02, height=0.72, thick=0.34, tag="canal_rail_e_1")
add_stone_balustrade(1.96, -2.98, 1.96, 0.23, height=0.72, thick=0.34, tag="canal_rail_e_2")
add_stone_balustrade(1.96, 3.77, 1.96, 20.00, height=0.72, thick=0.34, tag="canal_rail_e_3")
# Visible matching stone balustrades sealing north & south canal ends
add_stone_balustrade(-1.96, 20.00, 1.96, 20.00, height=0.72, thick=0.34, tag="canal_south_end")
add_stone_balustrade(-1.96, -18.15, 1.96, -18.15, height=0.72, thick=0.34, tag="canal_north_end")

# Carved stone bench on East promenade (x=6.0, z=14.75, facing west toward canal/sunset -> 3.55m clear boulevard!)
for sz in [13.65, 15.85]:
    B["props_detail"].add_box(6.00, 0.24, sz, 0.55, 0.48, 0.22)
    B["props_detail"].add_box(6.00, 0.04, sz, 0.66, 0.08, 0.30)
B["props_detail"].add_box(6.00, 0.52, 14.75, 0.64, 0.10, 2.76)
add_collider(6.00, 0.29, 14.75, 0.64, 0.58, 2.76, "east_stone_bench")
add_solid_prop("east_stone_bench", 6.00, 0.29, 14.75)

# Sculpted wooden street trash bin neatly tucked beside East shopfront column (x=6.6, z=-0.2)
B["wood_dark"].add_box(6.60, 0.44, -0.20, 0.48, 0.88, 0.48)
B["wood_warm"].add_box(6.60, 0.50, -0.20, 0.52, 0.48, 0.52)
B["roof"].add_curved_roof_slope(6.26, 6.94, -0.58, 0.18, 1.06, 0.90, sag=0.02, eave_curl=0.06, along_z=False, seg_u=4, seg_v=2)
add_collider(6.60, 0.48, -0.20, 0.56, 0.96, 0.56, "east_trash_bin")
add_solid_prop("east_trash_bin", 6.60, 0.48, -0.20)

# Detailed Wide Flat Bluestone Slab Bridge (z = -4.5, 2.40m clear walkway, 0.32m carved side curbs, solid ramps!)
B["stone"].add_box(0.0, -0.06, -4.5, 4.40, 0.18, 2.40)  # solid sub-deck closing slab grooves
for dz in (-0.84, -0.28, 0.28, 0.84):
    B["paving"].add_box(0.0, 0.0, -4.5 + dz, 4.36, 0.28, 0.56)
for sz_fc, ctag in ((-5.86, "bridge_flat_curb_n"), (-3.14, "bridge_flat_curb_s")):
    B["stone"].add_box(0.0, 0.18, sz_fc, 4.28, 0.36, 0.32)
    B["stone_carved"].add_box(0.0, 0.52, sz_fc, 4.30, 0.12, 0.32)
    B["stone_carved"].add_box(0.0, 0.38, sz_fc, 4.20, 0.20, 0.16)
    for px_fc in (-1.92, 0.0, 1.92):
        B["stone_carved"].add_box(px_fc, 0.34, sz_fc, 0.32, 0.68, 0.32)
        B["props_detail"].add_lathe(px_fc, 0.68, sz_fc, [(0.11, 0.0), (0.12, 0.06), (0.03, 0.14)], segs=6, cap_bot=False, box_uv=True)
    add_collider(0.0, 0.36, sz_fc, 4.28, 0.72, 0.32, ctag)
for sx_br in (-1.85, 1.85):
    B["stone_carved"].add_box(sx_br, -0.24, -4.5, 0.24, 0.32, 2.38)
add_walk_deck(0.0, 0.14, -4.5, 4.4, 2.40, thick=0.28, tag="bridge_flat", surface="bridge")
# Visible stone approach ramps matching bridge_flat_ramp_w/e 1:1 (bank y=0.00 -> deck y=0.14!)
fr_dx, fr_dy = 0.64, 0.14
fr_len = math.hypot(fr_dx, fr_dy)
fr_tilt = math.atan2(fr_dy, fr_dx)
for r_sign, r_tag in ((-1.0, "bridge_flat_ramp_w"), (1.0, "bridge_flat_ramp_e")):
    rmx_f = r_sign * 2.35
    rt_f = -r_sign * fr_tilt
    B["paving"].add_box(rmx_f + 0.12 * math.sin(rt_f), 0.07 - 0.12 * math.cos(rt_f), -4.5, fr_len + 0.04, 0.24, 2.40, rot_z=rt_f)
    add_walk_deck(rmx_f, 0.07, -4.5, fr_len + 0.04, 2.40, thick=0.24, tag=r_tag, rot_z=rt_f, surface="bridge")

# Graceful Multi-Stone Carved Arch Bridge (z = -15.8, 2.20m clear, 0.28m solid deck, 0.32m sloped parapets!)
# Continuous piecewise-linear top envelope from (-2.86, 0.00) -> (-2.20, 0.18) -> 13 arch chords -> (+2.20, 0.18) -> (+2.86, 0.00)
n_arch = 13
def _arch_top_y(x_val):
    t = x_val / 2.20
    return 0.18 + (1.0 - t * t) * 0.54
arch_knots_x = [-2.20 + (4.40 * k / n_arch) for k in range(n_arch + 1)]
for i in range(n_arch):
    x0, x1 = arch_knots_x[i], arch_knots_x[i + 1]
    y0, y1 = _arch_top_y(x0), _arch_top_y(x1)
    seg_dx, seg_dy = x1 - x0, y1 - y0
    seg_len = math.hypot(seg_dx, seg_dy)
    mx, my_top = (x0 + x1) * 0.5, (y0 + y1) * 0.5
    tilt = math.atan2(seg_dy, seg_dx)
    # Match visual paving top surface perpendicular to chord with zero overhang lip
    B["paving"].add_box(mx + 0.14 * math.sin(tilt), my_top - 0.14 * math.cos(tilt), -15.8, seg_len + 0.02, 0.28, 2.20, rot_z=tilt)
    add_walk_deck(mx, my_top, -15.8, seg_len + 0.02, 2.20, thick=0.28, tag=f"bridge_arch_{i}", rot_z=tilt, surface="bridge")
    by_col = my_top - 0.14
    for sz_b in (-1.26, 1.26):
        B["stone_carved"].add_box(mx, by_col + 0.38, -15.8 + sz_b, seg_len + 0.08, 0.64, 0.28, rot_z=tilt)
        B["stone_carved"].add_box(mx, by_col + 0.72, -15.8 + sz_b, seg_len + 0.08, 0.10, 0.32, rot_z=tilt)
        add_collider(mx - 0.34 * math.sin(tilt), by_col + 0.36, -15.8 + sz_b, seg_len + 0.10, 0.86, 0.32, f"bridge_arch_rail_{i}", rot_z=tilt)
        if i in (0, 3, 6, 9, 12):
            fx_p = x0 if i == 0 else (x1 if i == 12 else mx)
            fy_p = _arch_top_y(fx_p) - 0.14 + 0.76
            B["props_detail"].add_lathe(fx_p, fy_p, -15.8 + sz_b, [(0.115, 0.0), (0.125, 0.09), (0.035, 0.21)], segs=8, cap_bot=False, box_uv=True)
# Flush approach ramps connecting bank y=0.00 -> arch end (-/+2.20, 0.18) with matching side parapets!
for r_sign, r_tag in ((-1.0, "bridge_arch_ramp_w"), (1.0, "bridge_arch_ramp_e")):
    rx0, ry0 = r_sign * 2.86, 0.0
    rx1, ry1 = r_sign * 2.20, 0.18
    rdx, rdy = rx1 - rx0, ry1 - ry0
    rlen = math.hypot(rdx, rdy)
    rmx, rmy_top = (rx0 + rx1) * 0.5, (ry0 + ry1) * 0.5
    rtilt = math.atan2(rdy, rdx) if r_sign < 0 else math.atan2(-rdy, -rdx)
    B["paving"].add_box(rmx + 0.12 * math.sin(rtilt), rmy_top - 0.12 * math.cos(rtilt), -15.8, rlen + 0.01, 0.24, 2.20, rot_z=rtilt)
    add_walk_deck(rmx, rmy_top, -15.8, rlen + 0.01, 2.20, thick=0.24, tag=r_tag, rot_z=rtilt, surface="bridge")
    for sz_b in (-1.26, 1.26):
        B["stone_carved"].add_box(rmx, 0.34, -15.8 + sz_b, rlen + 0.10, 0.68, 0.28, rot_z=rtilt)
        B["stone_carved"].add_box(rmx, 0.70, -15.8 + sz_b, rlen + 0.12, 0.10, 0.32, rot_z=rtilt)
        add_collider(rmx, 0.38, -15.8 + sz_b, rlen + 0.12, 0.78, 0.32, f"{r_tag}_rail", rot_z=rtilt)

# Base Walk Decks (exact dry walkable geometry — trimmed flush to visible balustrades!)
add_walk_deck(-10.11, 0.0, -0.65, 16.58, 46.9, thick=0.30, tag="west_bank", surface="stone")
add_walk_deck(5.65, 0.0, 13.2, 7.60, 19.2, thick=0.30, tag="east_south", surface="stone")
add_walk_deck(5.65, 0.0, -11.85, 7.60, 24.5, thick=0.30, tag="east_north", surface="stone")
add_walk_deck(6.55, 0.0, 2.0, 5.90, 3.2, thick=0.30, tag="east_mid", surface="stone")
for s in range(5):
    step_y = -0.06 - s * 0.10
    step_x = 3.46 - s * 0.30
    if s == 4:
        # Flush to canal_step_edge (x_max=2.04) with zero ray gap
        add_walk_deck(2.20, step_y, 2.0, 0.52, 3.2, thick=0.24, tag=f"canal_step_{s}", surface="stone")
    else:
        add_walk_deck(step_x, step_y, 2.0, 0.42, 3.2, thick=0.24, tag=f"canal_step_{s}", surface="stone")
add_walk_deck(2.35, 0.0, 21.4, 14.1, 2.8, thick=0.30, tag="south_plaza", surface="stone")
add_walk_deck(-4.55, 0.0, -21.125, 27.9, 5.95, thick=0.30, tag="north_plaza", surface="stone")
add_walk_deck(-5.60, 0.04, 3.80, 2.40, 2.80, thick=0.24, tag="sweet_alcove_floor", surface="wood")

# Perimeter REAL visible carved stone balustrades & corner enclosure walls (ALL >=0.34m thick, zero invisible walls!)
add_stone_balustrade(-4.7, 22.6, 9.25, 22.6, height=0.80, thick=0.34, tag="south_plaza_rail")
add_stone_balustrade(9.25, 15.0, 9.25, 22.6, height=0.80, thick=0.34, tag="east_south_rail")
add_stone_balustrade(9.25, -24.1, 9.25, -19.0, height=0.80, thick=0.34, tag="north_plaza_rail_e")
add_stone_balustrade(-18.4, -24.1, -18.4, -19.8, height=0.80, thick=0.34, tag="north_plaza_rail_w")
add_stone_balustrade(-25.0, -24.1, -6.8, -24.1, height=0.80, thick=0.34, tag="pond_south_rail_w")
add_stone_balustrade(-4.50, -24.1, -2.60, -24.1, height=0.80, thick=0.34, tag="pond_south_rail_m")
add_stone_balustrade(4.40, -24.1, 11.0, -24.1, height=0.80, thick=0.34, tag="pond_south_rail_e")
add_stone_balustrade(11.0, -41.6, 11.0, -24.1, height=0.80, thick=0.34, tag="pond_east_rail")
# Corner return wall closing dead-end SW corner behind court_south
B["plaster"].add_subdiv_wall(-4.7, 1.35, 21.2, 0.50, 2.7, 2.8, seg_h=3, seg_w=2)
B["roof"].add_box(-4.7, 2.80, 21.2, 0.90, 0.18, 3.0)
add_collider(-4.7, 1.4, 21.2, 0.56, 2.8, 2.8, "west_wall_s_ext")
# Backlot sealing wall north of west canal building void (clear of Preset 6 at z=-23.4)
B["plaster_aged"].add_subdiv_wall(-11.55, 1.80, -19.8, 13.7, 3.6, 0.50, seg_h=4, seg_w=4)
B["stone"].add_box(-11.55, 0.25, -19.8, 13.7, 0.50, 0.56)
B["roof"].add_box(-11.55, 3.72, -19.8, 13.9, 0.22, 0.92)
add_collider(-11.55, 1.8, -19.8, 13.7, 3.6, 0.56, "west_backlot_wall_n")

for pz in [12.5, 8.8, 5.2, 1.8, -1.6, -7.2, -10.6, -13.8, -17.4]:
    META["lights_purple_spots"].append([round(RNG.uniform(-0.72, 0.72), 2), round(pz, 2)])


# ===========================================================================
# 2. WEST SIDE: MATOUQIANG, ARCHED WINDOWS (NO FAKE DOORS!), SWEET SHOP 甜颜蜜屿
# ===========================================================================
add_matouqiang_wall(-4.7, 13.8, 12.0, 5.4, [6.2, 7.6, 8.8, 7.4, 6.2], face_dir=1, thick=0.58, led=True, medallion=True, frieze=True, openings=[(8.60, 10.50, 2.95)])
add_matouqiang_wall(-4.7, 2.2, 11.2, 5.2, [6.0, 7.4, 8.6, 7.0], face_dir=1, thick=0.58, led=True, medallion=True, frieze=True, openings=[(2.85, 4.65, 2.65)])
add_matouqiang_wall(-4.7, -9.8, 13.0, 5.5, [6.4, 7.9, 9.2, 8.0, 6.6], face_dir=1, thick=0.58, led=True, medallion=True, frieze=True)
add_matouqiang_wall(-4.7, -17.85, 4.3, 5.0, [6.1, 7.2], face_dir=1, thick=0.55, led=True, medallion=False, frieze=False)

# Back building walls & roofs (z=2.2 wall split cleanly around spacious Sweet Shop z in [2.40, 5.20]!)
B["plaster"].add_subdiv_wall(-5.3, 2.8, 6.45, 1.2, 5.6, 2.50, seg_h=3, seg_w=2)
B["plaster"].add_subdiv_wall(-5.3, 2.8, -0.45, 1.2, 5.6, 5.70, seg_h=3, seg_w=2)
B["plaster"].add_subdiv_wall(-5.3, 4.175, 3.80, 1.2, 2.85, 2.80, seg_h=2, seg_w=2)
B["roof"].add_curved_roof_slope(-5.9, -4.5, -3.4, 7.8, 6.2, 5.3, sag=0.12, eave_curl=0.10, along_z=True)
B["plaster"].add_subdiv_wall(-5.3, 2.8, -9.8, 1.2, 5.6, 12.8, seg_h=3, seg_w=2)
B["roof"].add_curved_roof_slope(-5.9, -4.5, -16.2, -3.4, 6.5, 5.5, sag=0.12, eave_curl=0.10, along_z=True)
B["plaster"].add_subdiv_wall(-5.3, 2.8, -17.9, 1.2, 5.6, 4.2, seg_h=3, seg_w=2)
B["roof"].add_curved_roof_slope(-5.9, -4.5, -20.0, -15.8, 6.2, 5.3, sag=0.12, eave_curl=0.10, along_z=True)
B["stone_carved"].add_box(-4.7, 2.5, -20.0, 0.64, 5.0, 0.16)
B["stone_carved"].add_box(-4.7, 0.18, 19.8, 0.66, 0.36, 0.20)

# Courtyard doorway paving threshold + East side wall + real openable courtyard portal
B["paving"].add_box(-4.95, -0.15, 9.55, 1.1, 0.30, 2.15)
B["plaster"].add_subdiv_wall(-4.7, 2.9, 15.2, 0.58, 5.8, 9.0, seg_h=5, seg_w=3)
add_stone_portal_frame(-4.35, 0.0, 9.55, width=1.9, height=2.95, face_dir=1, open_through=True)
for pz_jp, jtag in ((8.42, "court_portal_jamb_n"), (10.68, "court_portal_jamb_s")):
    add_collider(-4.23, 1.475, pz_jp, 0.38, 2.95, 0.34, jtag)
# ZERO fake sealed doors! Replaced z=14.5 and z=-7.8 sealed portals with glowing Huizhou arched lattice windows!
add_arched_stone_window(-4.40, 0.92, 14.5, width=1.24, height=1.58, face_dir=1, open_angle=1.22)
add_arched_stone_window(-4.40, 0.92, -7.8, width=1.24, height=1.58, face_dir=1, open_angle=1.18)
# Dark wood transom beam sealing above Door_Courtyard_L/R across full wall depth
B["wood_dark"].add_box(-4.56, 2.93, 9.55, 0.52, 0.16, 2.02)
# Pivot at x=-4.485 so closed col_thick=0.22 outer face (+X=-4.375) sits flush with west_wall_s/mid1!
make_hinged_door_obj("Door_Courtyard_L", -4.485, 0.04, 8.62, (0.0, 1.42, 0.46), 0.10, 2.84, 0.90, -92.0, "Cổng Sân Như Ý", closed_by_default=True, mat_key="wood_dark", brass_side=1.0)
make_hinged_door_obj("Door_Courtyard_R", -4.485, 0.04, 10.48, (0.0, 1.42, -0.46), 0.10, 2.84, 0.90, 92.0, "Cổng Sân Như Ý", closed_by_default=True, mat_key="wood_dark", brass_side=-1.0)

# Two classic Arched Stone Windows (圆拱窗) flanking canal center
add_arched_stone_window(-4.40, 0.92, 1.15, width=1.16, height=1.52, face_dir=1, open_angle=1.22)
add_arched_stone_window(-4.40, 0.92, -1.55, width=1.16, height=1.52, face_dir=1, open_angle=1.18)

for k in range(4):
    add_hanging_lantern(-4.02, 2.25 + k * 0.72, -10.8, style="amber", r=0.19, h=0.38, cord_len=0.15)
for k in range(3):
    add_hanging_lantern(-4.02, 2.40 + k * 0.72, 16.5, style="red", r=0.20, h=0.40, cord_len=0.15)

# Spacious Sweet Shop 甜颜蜜屿: x in [-6.80, -4.40], z in [2.40, 5.20], door z in [2.85, 4.65], h=2.65m!
B["wood_warm"].add_box(-5.60, 0.02, 3.80, 2.40, 0.04, 2.80)
B["plaster"].add_box(-6.95, 1.40, 3.80, 0.30, 2.80, 3.10)
B["plaster"].add_box(-5.65, 1.40, 2.25, 2.50, 2.80, 0.30)
B["plaster"].add_box(-5.65, 1.40, 5.35, 2.50, 2.80, 0.30)
B["wood_dark"].add_box(-5.65, 2.74, 3.80, 2.60, 0.16, 3.20)
# Interior back tea counter (x=-6.58, clear 1.98m inside from doorway!) + glowing wall shelves + jars + hanging lantern + menu plaque
B["wood_dark"].add_box(-6.58, 0.44, 3.80, 0.36, 0.88, 2.10)
B["wood_warm"].add_box(-6.58, 0.90, 3.80, 0.40, 0.06, 2.16)
B["wood_warm"].add_box(-6.70, 1.45, 3.80, 0.18, 0.05, 1.96)
B["wood_warm"].add_box(-6.70, 1.95, 3.80, 0.18, 0.05, 1.96)
for jz_t in (3.18, 3.55, 4.05, 4.42):
    B["ceramic_dark"].add_lathe(-6.58, 0.93, jz_t, [(0.055, 0.0), (0.088, 0.08), (0.080, 0.18), (0.048, 0.24), (0.058, 0.27)], segs=12)
    B["ceramic_dark"].add_lathe(-6.70, 1.48, jz_t, [(0.045, 0.0), (0.068, 0.07), (0.056, 0.16), (0.038, 0.21)], segs=10)
B["props_detail"].add_lathe(-6.48, 0.93, 3.80, [(0.030, 0.0), (0.042, 0.06), (0.040, 0.08)], segs=6, cap_bot=False, box_uv=True)
B["window_glow"].add_quad((-6.78, 1.02, 4.72), (-6.78, 1.02, 2.88), (-6.78, 2.48, 2.88), (-6.78, 2.48, 4.72))
add_hanging_lantern(-5.40, 2.30, 3.80, style="amber", r=0.14, h=0.26, cord_len=0.20)
# Menu plaque on inside south wall
B["wood_dark"].add_box(-5.50, 1.38, 5.18, 0.72, 0.88, 0.06)
B["chalkboard"].add_quad((-5.80, 0.98, 5.14), (-5.20, 0.98, 5.14), (-5.20, 1.78, 5.14), (-5.80, 1.78, 5.14))
# Carved stone jambs, low threshold & lintel cap grounding wider Door_SweetShop opening [2.85, 4.65]
B["stone_carved"].add_box(-4.48, 0.025, 3.75, 0.42, 0.05, 1.98)
for jz_ss in (2.78, 4.72):
    B["stone_carved"].add_box(-4.48, 1.325, jz_ss, 0.36, 2.65, 0.16)
B["stone_carved"].add_box(-4.48, 2.71, 3.75, 0.42, 0.14, 2.12)
B["wood_dark"].add_box(-4.48, 2.61, 3.75, 0.32, 0.14, 1.82)
# South timber stop trim matching 1.62m recessed hinged door leaf cleanly inside [2.85, 4.65]
B["wood_dark"].add_box(-4.68, 1.30, 4.56, 0.18, 2.60, 0.18)
# Bracketed hanging amber lantern right beside SweetShop frame (matches lantern_sweetshop interactable!)
B["wood_dark"].add_box(-4.24, 2.60, 2.78, 0.44, 0.06, 0.06)
add_hanging_lantern(-4.06, 2.22, 2.78, style="amber", r=0.16, h=0.32, cord_len=0.22)
make_hinged_door_obj("Door_SweetShop", -4.68, 0.04, 2.86, (0.0, 1.28, 0.81), 0.10, 2.56, 1.62, -98.0, "Tiệm 甜颜蜜屿", closed_by_default=True, mat_key="wood_dark", brass_side=1.0)
B["sign_ty_v"].add_quad((-4.10, 2.72, 4.18), (-4.10, 2.72, 3.38), (-4.10, 4.56, 3.38), (-4.10, 4.56, 4.18))
B["wood_dark"].add_box(-4.18, 3.64, 3.78, 0.10, 1.92, 0.88)
for i in range(13):
    t = i / 12.0
    fy = 1.15 + math.sin(t * math.pi) * 2.50
    fz = 2.45 + t * 2.60
    fx = -3.96 + math.sin(t * math.pi) * 0.28
    if 2.75 < fz < 4.75 and fy < 3.15:
        fz_adj = 4.90 if fz > 3.75 else 2.56
    else:
        fz_adj = fz
    add_leaf_puff(B["flower_red"], fx, fy, fz_adj, radius=0.46, count=3, vertical_stretch=0.95)
META["lights_warm"].append({"p": [-3.4, 2.3, 3.7], "c": [1.0, 0.36, 0.28], "e": 1.6, "r": 5.8, "night_boost": 1.5})

# Detailed 2nd-floor wooden viewing balcony (美人靠) with cantilevered brackets & open balusters!
B["wood_dark"].add_box(-3.85, 3.72, -1.6, 1.50, 0.22, 4.3)
for bz in [-3.4, -2.2, -1.0, 0.2]:
    B["wood_dark"].add_box(-4.05, 3.42, bz, 0.85, 0.34, 0.14)
B["wood_warm"].add_box(-3.16, 4.62, -1.6, 0.10, 0.10, 4.2)
B["wood_warm"].add_box(-3.16, 3.92, -1.6, 0.10, 0.10, 4.2)
for k in range(17):
    B["wood_warm"].add_box(-3.16, 4.27, -3.55 + k * 0.244, 0.05, 0.62, 0.05)
for bz in [-3.6, -2.6, -1.6, -0.6, 0.4]:
    B["wood_dark"].add_box(-3.18, 4.98, bz, 0.12, 1.48, 0.12)
B["window_glow"].add_quad((-4.34, 4.10, -0.4), (-4.34, 4.10, -2.8), (-4.34, 5.45, -2.8), (-4.34, 5.45, -0.4))
B["roof"].add_curved_roof_slope(-4.65, -2.62, -4.25, 1.05, 6.32, 5.48, sag=0.14, eave_curl=0.30, along_z=True)
add_led_strip(-2.92, 5.38, -4.15, -2.92, 5.38, 0.95, thickness=0.036, register_reach=2.0)

# Second floor small pavilion further north
B["wood_dark"].add_box(-3.95, 3.65, -14.2, 1.38, 0.22, 3.8)
B["window_glow"].add_quad((-4.32, 4.45, -13.0), (-4.32, 4.45, -15.4), (-4.32, 5.75, -15.4), (-4.32, 5.75, -13.0))
B["roof"].add_curved_roof_slope(-4.75, -2.72, -16.5, -11.9, 6.68, 5.75, sag=0.16, eave_curl=0.34, along_z=True)
add_led_strip(-2.98, 5.64, -16.4, -2.98, 5.64, -12.0, thickness=0.038, register_reach=2.2)

# West wall colliders split cleanly around courtyard portal [8.6, 10.5] & SweetShop interior [2.40, 5.20]
# Door jamb piers at x=-4.52 leave full 0-overlap clearance behind hinge (-4.68) for Door_SweetShop -98 deg swing!
add_collider(-4.7, 2.5, 15.15, 0.65, 5.0, 9.30, "west_wall_s")
add_collider(-4.7, 2.5, 6.90, 0.65, 5.0, 3.40, "west_wall_mid1")
add_collider(-4.7, 2.5, -8.70, 0.65, 5.0, 22.20, "west_wall_mid2")
add_collider(-4.525, 2.5, 2.625, 0.30, 5.0, 0.45, "sweet_jamb_n")
add_collider(-4.525, 2.5, 4.925, 0.30, 5.0, 0.55, "sweet_jamb_s")
add_collider(-6.95, 1.40, 3.80, 0.30, 2.80, 3.10, "sweet_alcove_back")
add_collider(-5.65, 1.40, 2.25, 2.50, 2.80, 0.30, "sweet_alcove_n")
add_collider(-5.65, 1.40, 5.35, 2.50, 2.80, 0.30, "sweet_alcove_s")
add_collider(-6.58, 0.46, 3.80, 0.40, 0.93, 2.16, "sweet_alcove_counter")
add_solid_prop("sweet_alcove_counter", -6.58, 0.46, 3.80)


# ===========================================================================
# 3. EAST SIDE: WIDENED 1.85m ARCADE (WALL x=9.40, COLS x=7.40) & POEM PENDANTS
# ===========================================================================
B["plaster"].add_subdiv_wall(10.0, 3.6, -2.0, 1.2, 7.2, 34.0, seg_h=5, seg_w=5)
B["roof"].add_curved_roof_slope(9.3, 12.2, -19.0, 15.0, 6.4, 5.0, sag=0.18, eave_curl=0.10, along_z=True)
B["plaster_aged"].add_box(9.38, 0.55, -2.0, 0.08, 1.1, 34.0)
add_matouqiang_wall(9.66, -12.5, 14.0, 5.6, [6.6, 8.0, 9.2, 7.8], face_dir=-1, thick=0.52, led=True, medallion=True, frieze=True)
add_matouqiang_wall(9.66, 2.0, 14.0, 5.4, [6.2, 7.6, 8.6, 7.2], face_dir=-1, thick=0.52, led=True, medallion=True, frieze=True)
add_matouqiang_wall(9.66, 14.0, 10.0, 5.2, [6.0, 7.4, 6.4], face_dir=-1, thick=0.52, led=True, medallion=False, frieze=False)

for si, (sz, sign_batch, has_sign) in enumerate([(-12.5, "sign_tea", True), (-5.5, "sign_craft", True), (1.5, None, False), (8.5, None, False)]):
    for di, dz in enumerate((-2.4, -0.8, 0.8, 2.4)):
        B["stone_carved"].add_lathe(7.40, 0.0, sz + dz, [(0.165, 0.0), (0.145, 0.14)], segs=8, cap_bot=False, box_uv=True)
        B["wood_dark"].add_cylinder(7.40, 1.62, sz + dz, 0.128, 0.118, 3.0, segs=8, cap_ends=False)
        add_collider(7.40, 1.5, sz + dz, 0.30, 3.0, 0.30, f"east_col_{si}_{di}")
        if si == 0 and di == 1:
            add_solid_prop("east_col_0_1", 7.40, 1.5, sz + dz)
        if si == 3 and di == 2:
            add_solid_prop("east_col_3_2", 7.40, 1.5, sz + dz)
    B["window_glow"].add_quad((9.36, 0.25, sz - 2.1), (9.36, 0.25, sz + 2.1), (9.36, 2.85, sz + 2.1), (9.36, 2.85, sz - 2.1))
    B["roof"].add_curved_roof_slope(9.45, 7.05, sz - 3.0, sz + 3.0, 3.92, 3.02, sag=0.10, eave_curl=0.14, along_z=True)
    add_led_strip(7.22, 2.96, sz - 2.9, 7.22, 2.96, sz + 2.9, thickness=0.036, register_reach=2.0)
    if has_sign and sign_batch:
        B[sign_batch].add_quad((7.18, 3.12, sz - 1.25), (7.18, 3.12, sz + 1.25), (7.18, 3.82, sz + 1.25), (7.18, 3.82, sz - 1.25))
    add_hanging_lantern(7.30, 2.55, sz - 1.8, style="amber", r=0.16, h=0.32, cord_len=0.28)
    add_hanging_lantern(7.30, 2.55, sz + 1.8, style="amber", r=0.16, h=0.32, cord_len=0.28)

# Eye-level standing wooden plaque/easel for board_east_tea neatly beside column (x=7.15, z=-12.5)
for lz_e in (-12.80, -12.20):
    B["wood_dark"].add_box(7.15, 0.04, lz_e, 0.28, 0.08, 0.08)
    B["wood_dark"].add_box(7.15, 0.80, lz_e, 0.07, 1.56, 0.07)
B["wood_dark"].add_box(7.15, 1.28, -12.5, 0.08, 0.72, 0.68)
B["roof"].add_box(7.15, 1.69, -12.5, 0.24, 0.08, 0.84)
B["sign_tea"].add_quad((7.10, 0.98, -12.80), (7.10, 0.98, -12.20), (7.10, 1.56, -12.20), (7.10, 1.56, -12.80))
add_collider(7.15, 0.86, -12.5, 0.30, 1.72, 0.78, "east_tea_board")
add_solid_prop("east_tea_board", 7.15, 0.86, -12.5)

# Merged East shopfront light (keeps total lights_warm <= 7!)
META["lights_warm"].append({"p": [6.2, 2.5, -8.8], "c": [1.0, 0.66, 0.22], "e": 1.8, "r": 11.5, "night_boost": 1.6})

# Overhanging deciduous street tree reaching into upper-right of Preset 4 + 江南夜色 poem pendants!
B["stone_carved"].add_box(6.85, 0.04, 5.15, 0.86, 0.08, 0.86)
B["bark"].add_smooth_spline_branch(
    [(6.85, 0.0, 5.15), (6.2, 2.3, 5.0), (4.6, 3.9, 4.6), (2.8, 4.7, 4.2), (1.3, 4.9, 3.8)],
    [0.24, 0.17, 0.12, 0.075, 0.035], segs=7
)
B["bark"].add_smooth_spline_branch(
    [(5.6, 2.8, 4.9), (4.2, 4.6, 5.8), (2.4, 5.4, 5.7)],
    [0.13, 0.08, 0.035], segs=6
)
for pt in [(4.5, 4.5, 4.8), (3.0, 4.9, 4.4), (1.8, 5.0, 3.9), (2.7, 5.4, 5.6), (4.7, 4.7, 5.8), (5.4, 4.1, 5.3)]:
    add_leaf_puff(B["leaf"], pt[0], pt[1], pt[2], radius=1.22, count=5, vertical_stretch=0.70)
for lx, ly, lz, w, h, yaw in [
    (1.85, 4.02, 4.05, 0.34, 0.74, 0.15),
    (2.75, 3.88, 4.45, 0.32, 0.68, -0.25),
    (3.55, 3.55, 4.85, 0.30, 0.64, 0.32),
]:
    B["wood_dark"].add_cylinder(lx, ly + h * 0.5 + 0.40, lz, 0.010, 0.010, 0.82, segs=4)
    dx, dz = math.cos(yaw) * w * 0.5, math.sin(yaw) * w * 0.5
    B["poem_pendant"].add_quad((lx - dx, ly - h * 0.5, lz - dz), (lx + dx, ly - h * 0.5, lz + dz),
                               (lx + dx, ly + h * 0.5, lz + dz), (lx - dx, ly + h * 0.5, lz - dz), double=True)

# Leafy street tree cleanly INSIDE east_planter (6.60, 17.90) — ZERO clipping out of stone!
B["bark"].add_smooth_spline_branch([(6.60, 0.40, 17.90), (6.45, 2.0, 17.65), (6.15, 3.4, 17.25)], [0.16, 0.10, 0.05], segs=7)
B["bark"].add_smooth_spline_branch([(6.45, 2.0, 17.65), (6.80, 3.3, 18.20)], [0.09, 0.04], segs=6)
for lx_t, ly_t, lz_t, rad_t in [(6.15, 3.7, 17.25, 0.95), (6.75, 3.5, 18.10, 0.85), (6.45, 4.3, 17.70, 0.78)]:
    add_leaf_puff(B["leaf"], lx_t, ly_t, lz_t, radius=rad_t, count=4, vertical_stretch=0.82)
add_collider(6.85, 1.2, 5.15, 0.55, 2.4, 0.55, "east_tree_overhang")
add_solid_prop("east_tree_overhang", 6.85, 1.2, 5.15)
add_collider(6.60, 1.2, 17.90, 0.44, 2.4, 0.44, "east_tree_prom")
add_solid_prop("east_tree_prom", 6.60, 1.2, 17.90)
# east_shops front face at x=9.40 (covered arcade x in [7.55, 9.40] = 1.85m clear!)
add_collider(9.80, 2.5, -2.0, 0.80, 5.0, 34.0, "east_shops")


# ===========================================================================
# 4. OPEN PERSIMMON COURTYARD + REAL WALKABLE 2F SUNSET BALCONY (Lầu Sân Hồng!)
# ===========================================================================
B["soil"].add_box(-11.8, -0.18, 11.0, 14.2, 0.24, 14.4)
for ix in range(-4, 6):
    for iz in range(-4, 5):
        sx, sz = -12.8 + ix * 1.48, 11.2 + iz * 1.48
        if -17.3 < sx < -5.1 and 4.5 < sz < 17.6:
            B["paving"].add_box(sx + RNG.uniform(-0.04, 0.04), -0.04, sz + RNG.uniform(-0.04, 0.04), 1.38, 0.08, 1.38)

# Courtyard planter cleanly moved south of doorway entry (z in [11.0, 13.4]) — court_tree_2 centered INSIDE visible dark soil!
add_planter_bed(-7.60, 12.20, 2.40, 2.40, h=0.34, rim_t=0.18)
for px, pz in [(-7.9, 12.5), (-7.2, 11.7), (-8.1, 11.6), (-7.1, 12.7)]:
    add_leaf_puff(B["leaf"], px, 0.72, pz, radius=0.62, count=3, vertical_stretch=0.76)

# North back courtyard wall — trimmed cleanly to x in [-18.15, -6.90] so ZERO wall slices into SweetShop!
B["plaster_aged"].add_subdiv_wall(-12.525, 2.8, 4.1, 11.25, 5.6, 0.55, seg_h=6, seg_w=5)
# Upper plaster header above SweetShop roof (x in [-6.90, -5.85], y in [2.80, 5.60])
B["plaster_aged"].add_subdiv_wall(-6.375, 4.20, 4.1, 1.05, 2.80, 0.55, seg_h=3, seg_w=1)
B["stone"].add_box(-12.525, 0.16, 4.35, 11.25, 0.32, 0.16)
B["roof"].add_curved_roof_slope(-18.6, -5.0, 4.1, 6.25, 5.25, 3.72, sag=0.14, eave_curl=0.12, along_z=False)

# Sunlit 2nd-story rear courtyard pavilion framing upper-right sky
B["plaster"].add_subdiv_wall(-12.6, 4.95, 2.0, 5.8, 2.9, 3.0, seg_h=4, seg_w=3)
B["window_glow"].add_quad((-14.0, 4.35, 3.52), (-11.2, 4.35, 3.52), (-11.2, 5.55, 3.52), (-14.0, 5.55, 3.52))
B["wood_dark"].add_box(-12.6, 4.95, 3.55, 0.10, 1.35, 0.08)
B["roof"].add_curved_roof_slope(-15.8, -9.4, 2.0, 4.1, 7.35, 6.32, sag=0.12, eave_curl=0.18, along_z=False)
B["roof"].add_curved_roof_slope(-15.8, -9.4, 2.0, 0.0, 7.35, 6.32, sag=0.12, eave_curl=0.18, along_z=False)

# Glowing carved wooden Huizhou tea-room lattice window (NO fake sealed door!) + tiled hood + couplets
B["wood_dark"].add_box(-9.4, 0.46, 4.36, 1.44, 0.92, 0.16)
B["stone_carved"].add_box(-9.4, 0.94, 4.44, 1.66, 0.10, 0.24)
B["window_glow"].add_quad((-10.02, 0.99, 4.40), (-8.78, 0.99, 4.40), (-8.78, 2.26, 4.40), (-10.02, 2.26, 4.40))
for wx_m in (-10.06, -9.40, -8.74):
    B["wood_dark"].add_box(wx_m, 1.63, 4.42, 0.08, 1.32, 0.10)
for wy_m in (1.38, 1.84, 2.28):
    B["wood_dark"].add_box(-9.4, wy_m, 4.42, 1.42, 0.06, 0.10)
B["stone_carved"].add_box(-9.4, 2.40, 4.44, 1.74, 0.22, 0.22)
B["roof"].add_curved_roof_slope(-10.55, -8.25, 4.32, 4.96, 2.86, 2.54, sag=0.04, eave_curl=0.08, along_z=False, seg_u=6, seg_v=2)

# Climbing autumn crimson/olive courtyard ivy (爬山虎) across upper-right back wall
for ix, iy, iz, w, h in [
    (-9.4, 3.25, 4.43, 2.2, 1.5),
    (-7.8, 3.05, 4.44, 2.1, 1.7),
    (-7.0, 2.65, 4.43, 1.4, 1.5),
    (-10.6, 3.35, 4.43, 1.6, 1.2),
]:
    B["ivy"].add_quad((ix - w * 0.5, iy - h * 0.5, iz), (ix + w * 0.5, iy - h * 0.5, iz),
                      (ix + w * 0.5, iy + h * 0.5, iz), (ix - w * 0.5, iy + h * 0.5, iz), double=True)

# Subdivided wavy draped red 如意 cloth banner + wooden crossbar rod & wall brackets + couplets
B["wood_dark"].add_cylinder(-11.725, 3.04, 4.46, 0.028, 0.028, 1.24, segs=8, rot_euler_bl=(0.0, math.pi * 0.5, 0.0))
for br_x in (-12.20, -11.25):
    B["wood_dark"].add_box(br_x, 3.04, 4.41, 0.05, 0.06, 0.18)
for r_i in range(4):
    y0, y1 = 1.22 + r_i * 0.45, 1.22 + (r_i + 1) * 0.45
    v0, v1 = r_i / 4.0, (r_i + 1) / 4.0
    z_a = 4.46 + math.sin(v0 * math.pi * 2.0) * 0.035
    z_b = 4.46 + math.sin(v1 * math.pi * 2.0) * 0.035
    B["banner_ruyi"].add_quad((-12.25, y0, z_a), (-11.20, y0, z_a), (-11.20, y1, z_b), (-12.25, y1, z_b), 0.0, v0, 1.0, v1)
B["couplet_l"].add_quad((-10.42, 0.65, 4.46), (-10.12, 0.65, 4.46), (-10.12, 2.22, 4.46), (-10.42, 2.22, 4.46))
B["couplet_r"].add_quad((-8.68, 0.65, 4.46), (-8.38, 0.65, 4.46), (-8.38, 2.22, 4.46), (-8.68, 2.22, 4.46))

# Grounded circular carved stone ring plinth + Lathed Deep Dark-Glazed Ceramic Water Urn (大水缸) + tilted bamboo oil-paper umbrella
B["stone_carved"].add_lathe(-11.05, 0.0, 5.25, [(0.34, 0.0), (0.35, 0.045), (0.28, 0.06)], segs=12, cap_bot=False, box_uv=True)
urn_prof = [(0.24, 0.04), (0.37, 0.14), (0.47, 0.44), (0.46, 0.74), (0.35, 0.96), (0.29, 1.05), (0.36, 1.13), (0.33, 1.16), (0.24, 1.02)]
B["ceramic_dark"].add_lathe(-11.05, 0.0, 5.25, urn_prof, segs=14)
B["wood_warm"].add_cylinder(-11.05, 1.58, 5.25, 0.022, 0.022, 1.08, segs=6, rot_euler_bl=(0.14, 0.10, 0.0))
ux, uy, uz = -11.10, 2.04, 5.16
u_segs, u_rad, u_h = 20, 0.94, 0.28
apex = Vector((ux, uy + u_h * 0.65, uz))
rim_pts = []
for k in range(u_segs):
    a = k * 2 * math.pi / u_segs
    loc = Vector((math.cos(a) * u_rad, -u_h * 0.35, math.sin(a) * u_rad))
    rl = Vector((loc.x, loc.y + math.sin(a) * 0.09, loc.z))
    rim_pts.append((ux + rl.x, uy + rl.y, uz + rl.z, 0.5 + 0.48 * math.cos(a), 0.5 + 0.48 * math.sin(a)))
for k in range(u_segs):
    p0 = rim_pts[k]
    p1 = rim_pts[(k + 1) % u_segs]
    B["umbrella"].add_quad(p0[:3], p1[:3], (apex.x, apex.y, apex.z), (apex.x, apex.y, apex.z), p0[3], p0[4], p1[3], p1[4], double=True)

# Slatted orange-wood armchair + low mortised bench + clay pot + chalkboard menu easel
cx, cz = -8.0, 5.55
B["wood_warm"].add_box(cx, 0.42, cz, 0.58, 0.07, 0.54)
for bx_s in (-0.20, -0.07, 0.07, 0.20):
    B["wood_warm"].add_box(cx + bx_s, 0.78, cz - 0.22, 0.06, 0.66, 0.05)
B["wood_warm"].add_box(cx, 1.12, cz - 0.22, 0.60, 0.08, 0.07)
for lx in (-0.24, 0.24):
    for lz in (-0.22, 0.22):
        B["wood_warm"].add_box(cx + lx, 0.21, cz + lz, 0.06, 0.42, 0.06)
    B["wood_warm"].add_box(cx + lx, 0.62, cz, 0.06, 0.06, 0.52)
B["wood_warm"].add_box(-12.3, 0.42, 5.15, 1.28, 0.08, 0.40)
B["wood_warm"].add_box(-12.75, 0.21, 5.15, 0.08, 0.42, 0.34)
B["wood_warm"].add_box(-11.85, 0.21, 5.15, 0.08, 0.42, 0.34)
pot_prof = [(0.16, 0.0), (0.24, 0.16), (0.25, 0.36), (0.19, 0.48), (0.22, 0.52)]
B["props_detail"].add_lathe(-7.35, 0.0, 5.75, pot_prof, segs=8, cap_bot=False, box_uv=True)
add_leaf_puff(B["leaf"], -7.35, 0.68, 5.75, radius=0.38, count=3)

# Grounded wooden A-frame chalkboard easel (4 slanted legs seated at y=0.00 + bottom shelf tray!)
cbx, cby, cbz = -7.85, 0.92, 4.92
B["wood_dark"].add_box(cbx, cby, cbz - 0.04, 0.68, 1.18, 0.05, rot_x=0.12)
for ex_l in (-0.31, 0.31):
    # Front easel legs extending cleanly from top rail down to y=0.00
    B["wood_dark"].add_tube_segment((cbx + ex_l, 0.0, cbz + 0.10), (cbx + ex_l, 1.48, cbz - 0.08), 0.026, 0.024, segs=6)
    # Rear A-frame kickstand legs seated squarely at y=0.00
    B["wood_dark"].add_tube_segment((cbx + ex_l, 0.0, cbz - 0.40), (cbx + ex_l, 1.36, cbz - 0.09), 0.024, 0.022, segs=6)
# Ground cross-braces & front chalk tray shelf
B["wood_dark"].add_box(cbx, 0.34, cbz + 0.04, 0.70, 0.045, 0.10)
B["wood_dark"].add_box(cbx, 0.24, cbz - 0.18, 0.66, 0.04, 0.38)
B["chalkboard"].add_quad((cbx - 0.30, cby - 0.54, cbz + 0.04), (cbx + 0.30, cby - 0.54, cbz + 0.04),
                         (cbx + 0.30, cby + 0.54, cbz - 0.08), (cbx - 0.30, cby + 0.54, cbz - 0.08))

# Relocated 3D clay-tile eave detail cleanly against SOUTH courtyard wall (z=17.3) as covered garden bench eave!
# Opens a sweeping 12m x 12.5m courtyard square!
B["roof"].add_box(-9.4, 2.48, 17.20, 8.2, 0.12, 1.55, rot_x=-0.16)
for ti in range(25):
    tx_r = -13.15 + ti * 0.31
    for ci in range(4):
        tz_c = 16.60 + ci * 0.34
        ty_c = 2.42 + ci * 0.060
        B["roof"].add_cylinder(tx_r, ty_c, tz_c, 0.095, 0.105, 0.38, segs=6, rot_euler_bl=(math.pi * 0.5 + 0.16, 0.0, 0.0), cap_ends=False)
    B["stone_carved"].add_cylinder(tx_r, 2.38, 16.40, 0.092, 0.092, 0.05, segs=6, rot_euler_bl=(math.pi * 0.5 + 0.16, 0.0, 0.0))
for bp_x in (-13.1, -9.4, -5.7):
    B["stone_carved"].add_box(bp_x, 0.06, 16.70, 0.28, 0.12, 0.28)
    B["wood_dark"].add_box(bp_x, 1.24, 16.70, 0.22, 2.24, 0.22)
B["wood_warm"].add_box(-9.4, 0.44, 17.35, 6.4, 0.09, 0.56)
for bl_x in (-12.2, -9.4, -6.6):
    B["wood_dark"].add_box(bl_x, 0.21, 17.35, 0.12, 0.42, 0.48)
# Fallen red persimmon resting visibly on the eave tiles
B["persimmon"].add_uv_sphere(-10.80, 2.55, 16.72, 0.078, 0.054, 0.078, u_seg=8, v_seg=5)
B["bark"].add_cylinder(-10.80, 2.60, 16.72, 0.032, 0.010, 0.018, segs=4)

# South courtyard enclosure wall + SE 2F Viewing Room for Preset 1
B["plaster"].add_subdiv_wall(-11.8, 3.0, 18.2, 14.0, 6.0, 0.55, seg_h=5, seg_w=4)
B["roof"].add_box(-11.8, 6.1, 18.2, 14.4, 0.22, 0.95)

# SE 2F Viewing Window Room (camera at [-6.4, 4.55, 16.0] looking NW toward [-11.8, 3.85, 6.2]!)
win_cx, win_cy, win_cz = -7.12, 4.55, 14.82
win_yaw = 0.50
cw, sw = math.cos(win_yaw), math.sin(win_yaw)
B["wood_warm"].add_box(win_cx, win_cy - 0.84, win_cz, 2.55, 0.14, 0.42, rot_y=win_yaw)
B["wood_dark"].add_box(win_cx, win_cy + 0.78, win_cz, 2.60, 0.16, 0.42, rot_y=win_yaw)
rj_x = win_cx + cw * 1.12
rj_z = win_cz - sw * 1.12
B["wood_dark"].add_box(rj_x, win_cy - 0.03, rj_z, 0.18, 1.62, 0.28, rot_y=win_yaw)
lj_x = win_cx - cw * 1.14
lj_z = win_cz + sw * 1.14
B["wood_dark"].add_box(lj_x, win_cy - 0.03, lj_z, 0.16, 1.62, 0.24, rot_y=win_yaw)
sh_yaw = win_yaw - 1.02
sc, ss = math.cos(sh_yaw), math.sin(sh_yaw)
sh_w = 0.74
sh_cx = lj_x + sc * (sh_w * 0.5)
sh_cz = lj_z - ss * (sh_w * 0.5)
for d_u in (-0.32, 0.0, 0.32):
    B["wood_warm"].add_box(sh_cx + sc * d_u, win_cy - 0.03, sh_cz - ss * d_u, 0.05, 1.50, 0.045, rot_y=sh_yaw)
for bar_y in [-0.70, -0.42, -0.14, 0.14, 0.42, 0.68]:
    B["wood_warm"].add_box(sh_cx, win_cy + bar_y, sh_cz, sh_w, 0.045, 0.045, rot_y=sh_yaw)
for vx, vy, vz, vw, vh, u0_c, u1_c in [
    (lj_x + sc * 0.22, win_cy + 0.44, lj_z - ss * 0.22, 0.54, 0.92, 0.14, 0.86),
    (lj_x + cw * 0.42, win_cy + 0.52, lj_z - sw * 0.42, 0.48, 0.86, 0.18, 0.84),
]:
    B["ivy"].add_quad((vx - cw * vw * 0.5, vy - vh * 0.5, vz + sw * vw * 0.5),
                      (vx + cw * vw * 0.5, vy - vh * 0.5, vz - sw * vw * 0.5),
                      (vx + cw * vw * 0.5, vy + vh * 0.5, vz - sw * vw * 0.5),
                      (vx - cw * vw * 0.5, vy + vh * 0.5, vz + sw * vw * 0.5),
                      u0=u0_c, v0=0.0, u1=u1_c, v1=0.92, double=True)
add_leaf_puff(B["flower_red"], lj_x + cw * 0.24, win_cy + 0.56, lj_z - sw * 0.24, radius=0.20, count=2)

# West side enclosure wall + OPEN-AIR 2F WALKABLE SUNSET BALCONY (x in [-17.4, -13.4], z in [4.5, 11.6], y_top=3.05!)
B["plaster"].add_subdiv_wall(-17.8, 3.6, 11.2, 0.70, 7.2, 14.2, seg_h=4, seg_w=4)
# Sunlit gable wing wall on west-south flank clear of stairs (x=-16.4, z in [11.8, 18.0]) with DIAMOND GABLE VENT!
B["plaster"].add_subdiv_wall(-16.4, 3.8, 14.9, 0.55, 7.6, 6.2, seg_h=4, seg_w=3)
B["roof"].add_box(-16.4, 7.72, 14.9, 0.90, 0.20, 6.5)
B["stone_carved"].add_box(-16.08, 6.45, 13.6, 0.08, 0.44, 0.44, rot_x=math.pi * 0.25)
B["wood_dark"].add_box(-16.05, 6.45, 13.6, 0.06, 0.32, 0.32, rot_x=math.pi * 0.25)

# 2F Balcony Deck (x in [-17.4, -13.4], z in [4.5, 9.6], y_top=3.05) & Landing (x in [-17.4, -13.6], z in [9.6, 11.6])
B["wood_dark"].add_box(-15.40, 2.91, 7.05, 4.00, 0.28, 5.10)
B["wood_warm"].add_box(-15.40, 3.03, 7.05, 3.98, 0.04, 5.08)
B["wood_dark"].add_box(-15.50, 2.91, 10.60, 3.80, 0.28, 2.00)
B["wood_warm"].add_box(-15.50, 3.03, 10.60, 3.78, 0.04, 1.98)
# Supporting timber veranda columns (ground y=0 up to balcony roof eaves y=5.55)
for px_b, pz_b in [(-13.40, 4.65), (-13.40, 7.05), (-13.40, 9.45), (-13.60, 11.45)]:
    B["stone_carved"].add_lathe(px_b, 0.0, pz_b, [(0.19, 0.0), (0.16, 0.16)], segs=8)
    B["wood_dark"].add_box(px_b, 2.86, pz_b, 0.20, 5.40, 0.20)
# Solid visible 2F wooden balustrades (0.95m tall, y=3.05..4.00, seated squarely on deck rim, >=0.32m thick colliders!)
for rx, ry, rz, rsx, rsz, rtag in [
    (-13.40, 3.55, 7.05, 0.32, 5.10, "balcony_rail_e"),
    (-13.60, 3.55, 10.60, 0.32, 2.00, "balcony_landing_rail_e"),
    (-16.65, 3.55, 11.60, 1.50, 0.32, "balcony_landing_rail_s_w"),
]:
    along_z_r = rsz > rsx
    B["wood_dark"].add_box(rx, 3.95, rz, rsx * 0.86 if along_z_r else rsx, 0.09, rsz if along_z_r else rsz * 0.86)
    B["wood_warm"].add_box(rx, 3.16, rz, rsx * 0.72 if along_z_r else rsx, 0.09, rsz if along_z_r else rsz * 0.72)
    B["wood_warm"].add_box(rx, 3.55, rz, rsx * 0.45 if along_z_r else rsx, 0.07, rsz if along_z_r else rsz * 0.45)
    rlen = rsz if along_z_r else rsx
    n_b = max(3, int(rlen / 0.30))
    for k in range(n_b):
        t = (k + 0.5) / n_b - 0.5
        bx_r = rx if along_z_r else rx + t * rlen
        bz_r = rz + t * rlen if along_z_r else rz
        B["wood_warm"].add_box(bx_r, 3.55, bz_r, 0.055, 0.76, 0.055)
    add_collider(rx, 3.55, rz, rsx, 1.00, rsz, rtag)
# Corner newel closing tiny East gap beside stair top
B["wood_dark"].add_box(-13.74, 3.55, 11.60, 0.30, 1.00, 0.30)
add_collider(-13.74, 3.55, 11.60, 0.32, 1.00, 0.32, "balcony_stair_newel_e")
# High overhanging curved balcony roof (eave at y=5.45 -> 2.40m headroom standing on 3.05m deck!)
B["roof"].add_curved_roof_slope(-17.8, -12.6, 4.3, 11.8, 6.65, 5.45, sag=0.14, eave_curl=0.18, along_z=True)
add_led_strip(-12.95, 5.42, 4.4, -12.95, 5.42, 11.7, thickness=0.036, register_reach=2.2)
for lz in [5.4, 7.0, 8.6]:
    add_hanging_lantern(-12.95, 4.92, lz, style="red", r=0.21, h=0.42, cord_len=0.28)
# Cozy low tea stool + lantern on 2F balcony viewing edge (west side, leaves wide standing zone at [-15.0, 7.6])
B["wood_warm"].add_box(-16.85, 3.27, 6.80, 0.56, 0.44, 0.90)
add_collider(-16.85, 3.27, 6.80, 0.58, 0.44, 0.92, "balcony_seat")
add_solid_prop("balcony_seat", -16.85, 3.27, 6.80)

# REAL Walkable Sloped Wooden Stairs (z=15.6,y=0.0 -> z=11.6,y=3.05, x in [-15.90, -13.90], rx=+0.65159 rad!)
st_dy, st_dz = 3.05, 4.00
st_len = math.hypot(st_dy, st_dz)
st_rx = math.atan2(st_dy, st_dz)  # +0.65159 rad (~37.3 deg, smoothly climbs -Z!)
n_treads = 16
for si in range(n_treads):
    t = (si + 0.5) / n_treads
    ty = t * st_dy
    tz = 15.60 - t * st_dz
    B["wood_warm"].add_box(-14.90, ty - 0.04, tz, 2.00, 0.09, 0.30)
    B["wood_dark"].add_box(-14.90, ty - 0.14, tz + 0.11, 1.98, 0.14, 0.05)
# Sloped structural stringers & solid visible wooden handrails (grounded bottom newels at y=0.00!)
for hx_s, htag in ((-16.06, "stairs_rail_w"), (-13.74, "stairs_rail_e")):
    B["wood_dark"].add_box(hx_s, 1.44, 13.60, 0.16, 0.24, st_len + 0.12, rot_x=st_rx)
    B["wood_dark"].add_box(hx_s, 2.38, 13.60, 0.18, 0.10, st_len + 0.12, rot_x=st_rx)
    B["wood_warm"].add_box(hx_s, 1.92, 13.60, 0.10, 0.07, st_len, rot_x=st_rx)
    for bp in range(9):
        tb = bp / 8.0
        pz_p = 15.60 - tb * st_dz
        pt_top = tb * st_dy + 0.93
        B["wood_dark"].add_box(hx_s, pt_top * 0.5, pz_p, 0.12, pt_top, 0.12)
    B["wood_dark"].add_box(hx_s, 0.50, 15.62, 0.18, 1.00, 0.18)  # solid grounded bottom newel
    add_collider(hx_s, 1.95, 13.60, 0.32, 1.05, st_len, htag)  # replaced below with exact rx
# Solid dark-wood riser enclosure strictly BELOW sloped stair ramp (zero hollow air under treads!)
B["wood_dark"].add_box(-14.90, 0.85, 12.25, 1.96, 1.70, 1.30)
B["wood_dark"].add_box(-14.90, 0.39, 13.55, 1.96, 0.78, 1.30)
B["wood_dark"].add_box(-14.90, 0.18, 14.55, 1.96, 0.36, 0.76)
add_collider(-14.90, 0.85, 12.25, 2.00, 1.70, 1.30, "court_stairs_under_n")
add_collider(-14.90, 0.39, 13.55, 2.00, 0.78, 1.30, "court_stairs_under_m")
add_collider(-14.90, 0.18, 14.55, 2.00, 0.36, 0.76, "court_stairs_under_s")
# Remove flat stair rail collider boxes and emit exact rotated rx rail colliders!
META["colliders"] = [c for c in META["colliders"] if c["tag"] not in ("stairs_rail_w", "stairs_rail_e")]
for hx_s, htag in ((-16.06, "stairs_rail_w"), (-13.74, "stairs_rail_e")):
    META["colliders"].append({
        "c": [round(hx_s, 3), 1.95, 13.60],
        "s": [0.32, 1.05, round(st_len, 3)],
        "rx": round(st_rx, 5),
        "tag": htag,
    })
add_walk_deck(-14.90, 1.545, 13.60, 2.00, st_len, thick=0.26, tag="court_stairs_ramp", rot_x=st_rx, surface="wood")
add_walk_deck(-15.50, 3.05, 10.60, 3.80, 2.00, thick=0.28, tag="court_balcony_landing", surface="wood")
add_walk_deck(-15.40, 3.05, 7.05, 4.00, 5.10, thick=0.28, tag="court_balcony_deck", surface="wood")

# Hero persimmon tree with neat stone curb clear of balcony (x=-12.0, z=8.4), arching east/north over urn!
B["stone_carved"].add_lathe(-12.00, 0.0, 8.40, [(0.66, 0.0), (0.68, 0.22), (0.58, 0.26), (0.48, 0.22)], segs=8, cap_bot=False, box_uv=True)
add_persimmon_tree(-12.00, 0.0, 8.40, scale=1.22, lean_x=0.38, lean_z=-0.20, seed=2026, fruit_count=125, arch_dir=(0.88, 0.15, -0.35))
# Second persimmon tree centered cleanly INSIDE court_planter (-7.60, 12.20)!
add_persimmon_tree(-7.60, 0.24, 12.20, scale=0.92, lean_x=-0.18, lean_z=-0.24, seed=314, fruit_count=45)

# Graceful sculpted curved carp lanterns (鱼灯) suspended from real courtyard festoon cables!
B["wood_dark"].add_tube_segment((-13.40, 3.35, 6.20), (-6.80, 3.35, 6.20), 0.014, 0.014, segs=5)
B["wood_dark"].add_tube_segment((-13.40, 3.52, 8.60), (-7.00, 3.52, 8.60), 0.014, 0.014, segs=5)
for cl_x, cl_y, cl_z, cl_yaw, cl_sc, top_y in [
    (-10.7, 2.08, 6.2, 1.45, 0.88, 3.35),
    (-11.4, 2.48, 8.6, 0.55, 0.90, 3.52),
    (-9.4, 2.05, 8.3, -0.65, 0.78, 3.52),
]:
    target_z = 6.20 if cl_z < 7.0 else 8.60
    B["wood_dark"].add_tube_segment((cl_x, cl_y + 0.58 * cl_sc, cl_z), (cl_x, top_y, target_z), 0.010, 0.010, segs=4)
    add_carp_lantern(cl_x, cl_y, cl_z, yaw=cl_yaw, scale=cl_sc)
# East anchors into wall at x=-4.7 (for festoon cables terminating near north wall corner)
B["wood_dark"].add_tube_segment((-6.80, 3.35, 6.20), (-6.80, 3.72, 4.35), 0.014, 0.014, segs=5)
B["wood_dark"].add_tube_segment((-7.00, 3.52, 8.60), (-4.70, 3.52, 8.60), 0.014, 0.014, segs=5)

# Consolidated courtyard + canal lights (keeping total lights_warm <= 7!)
META["lights_warm"].append({"p": [-10.6, 3.5, 8.8], "c": [1.0, 0.56, 0.20], "e": 1.65, "r": 11.5, "night_boost": 1.45})
META["lights_warm"].append({"p": [-0.2, 3.4, 1.5], "c": [1.0, 0.58, 0.22], "e": 1.6, "r": 13.5, "night_boost": 1.55})

add_collider(-12.525, 2.5, 4.1, 11.25, 5.2, 0.70, "court_north")
add_collider(-11.8, 2.5, 18.2, 14.2, 5.2, 0.70, "court_south")
add_collider(-17.8, 2.5, 11.2, 0.70, 5.2, 14.4, "court_west")
add_collider(-16.4, 3.8, 14.9, 0.55, 7.6, 6.2, "court_stair_gable_wall")
add_collider(-9.4, 0.25, 17.35, 6.4, 0.50, 0.60, "court_south_bench")
add_solid_prop("court_south_bench", -9.4, 0.25, 17.35)
for pi_e, bp_x in enumerate((-13.1, -9.4, -5.7)):
    add_collider(bp_x, 1.18, 16.70, 0.30, 2.36, 0.30, f"court_eave_post_{pi_e}")
add_collider(-7.60, 0.30, 12.20, 2.52, 0.60, 2.52, "court_planter")
add_solid_prop("court_planter", -7.60, 0.30, 12.20)
add_collider(-12.00, 1.2, 8.40, 0.62, 2.4, 0.62, "court_tree_hero")
add_solid_prop("court_tree_hero", -12.00, 1.2, 8.40)
add_collider(-7.60, 1.2, 12.20, 0.46, 2.4, 0.46, "court_tree_2")
add_solid_prop("court_tree_2", -7.60, 1.2, 12.20)
add_collider(-11.05, 0.58, 5.25, 0.94, 1.16, 0.94, "court_urn")
add_solid_prop("court_urn", -11.05, 0.58, 5.25)
add_collider(-8.0, 0.45, 5.55, 0.60, 0.90, 0.56, "court_armchair")
add_solid_prop("court_armchair", -8.0, 0.45, 5.55)
add_collider(-12.3, 0.25, 5.15, 1.30, 0.50, 0.42, "court_bench")
add_solid_prop("court_bench", -12.3, 0.25, 5.15)
add_collider(-7.85, 0.65, 4.92, 0.72, 1.30, 0.35, "court_chalkboard")
add_solid_prop("court_chalkboard", -7.85, 0.65, 4.92)
add_collider(-7.35, 0.26, 5.75, 0.52, 0.52, 0.52, "court_small_pot")
add_solid_prop("court_small_pot", -7.35, 0.26, 5.75)
for bpi, (px_b, pz_b) in enumerate([(-13.40, 4.65), (-13.40, 7.05), (-13.40, 9.45), (-13.60, 11.45)]):
    add_collider(px_b, 1.50, pz_b, 0.32, 3.0, 0.32, f"court_balcony_pillar_{bpi}")
    if bpi == 1:
        add_solid_prop("court_balcony_pillar_1", px_b, 1.50, pz_b)


# ===========================================================================
# 5. HERO TWO-STORY CURVED-EAVE TEAHOUSE 茶决决 (f_22!)
# ===========================================================================
tx, tz = 0.8, -22.6
# Hollow ground-floor perimeter walls (0.26m thick): 2.64m front doorway [-0.52..2.12], 1.80m rear lakeside doorway [-0.10..1.70]!
B["plaster_aged"].add_subdiv_wall(-1.56, 1.70, -19.93, 2.08, 3.40, 0.26, seg_h=3, seg_w=2)   # front L
B["plaster_aged"].add_subdiv_wall(3.16, 1.70, -19.93, 2.08, 3.40, 0.26, seg_h=3, seg_w=2)    # front R
B["plaster_aged"].add_subdiv_wall(0.80, 3.03, -19.93, 2.64, 0.74, 0.26, seg_h=2, seg_w=2)    # front hdr
B["plaster_aged"].add_subdiv_wall(-1.35, 1.70, -25.27, 2.50, 3.40, 0.26, seg_h=3, seg_w=2)   # rear L
B["plaster_aged"].add_subdiv_wall(2.95, 1.70, -25.27, 2.50, 3.40, 0.26, seg_h=3, seg_w=2)    # rear R
B["plaster_aged"].add_subdiv_wall(0.80, 2.975, -25.27, 1.80, 0.85, 0.26, seg_h=2, seg_w=2)   # rear hdr
B["plaster_aged"].add_subdiv_wall(-2.47, 1.70, -22.60, 0.26, 3.40, 5.08, seg_h=3, seg_w=3)   # left side
B["plaster_aged"].add_subdiv_wall(4.07, 1.70, -22.60, 0.26, 3.40, 5.08, seg_h=3, seg_w=3)    # right side

# Low outer stone foundation skirt + interior wood plank floor (y_top=0.04) + split base wall curbs
B["stone_carved"].add_box(tx, -0.12, tz, 7.25, 0.30, 6.05)
B["wood_warm"].add_box(tx, 0.02, tz, 6.60, 0.04, 5.44)
B["stone_carved"].add_box(-1.56, 0.16, -19.86, 2.18, 0.32, 0.38)
B["stone_carved"].add_box(3.16, 0.16, -19.86, 2.18, 0.32, 0.38)
B["stone_carved"].add_box(-1.35, 0.16, -25.34, 2.56, 0.32, 0.38)
B["stone_carved"].add_box(2.95, 0.16, -25.34, 2.56, 0.32, 0.38)
B["stone_carved"].add_box(tx, 3.36, tz, 7.05, 0.16, 5.85)
# Chamfered stone corner pilasters
for sx_c in (-3.32, 3.32):
    B["stone_carved"].add_box(tx + sx_c, 1.75, tz + 2.74, 0.28, 3.1, 0.24)
# Doorway jambs + carved lintel frieze clearing full 2.66m doorway headroom!
for jx in (-0.54, 2.14):
    B["wood_dark"].add_box(jx, 1.33, -19.84, 0.12, 2.66, 0.34)
B["wood_warm"].add_box(tx, 2.71, -19.77, 2.68, 0.14, 0.10)
for jx in (-0.12, 1.72):
    B["wood_dark"].add_box(jx, 1.28, -25.30, 0.12, 2.56, 0.34)

# Interior ceiling beams/rafters + warm flank glow panels + central hanging lantern (geom only, lights_warm capped at 7!)
for bz_b in (-24.6, -23.3, -21.9, -20.6):
    B["wood_dark"].add_box(tx, 3.20, bz_b, 6.45, 0.16, 0.18)
for rx_b in (-1.9, -0.8, 0.3, 1.4, 2.5, 3.5):
    B["wood_warm"].add_box(rx_b, 3.27, tz, 0.10, 0.08, 5.10)
B["window_glow"].add_quad((-2.31, 0.90, -24.7), (-2.31, 0.90, -20.5), (-2.31, 2.55, -20.5), (-2.31, 2.55, -24.7))
B["window_glow"].add_quad((3.91, 0.90, -20.5), (3.91, 0.90, -24.7), (3.91, 2.55, -24.7), (3.91, 2.55, -20.5))
B["window_glow"].add_quad((-2.05, 0.90, -25.11), (-0.35, 0.90, -25.11), (-0.35, 2.55, -25.11), (-2.05, 2.55, -25.11))
B["window_glow"].add_quad((1.95, 0.90, -25.11), (3.65, 0.90, -25.11), (3.65, 2.55, -25.11), (1.95, 2.55, -25.11))
B["wood_dark"].add_cylinder(0.8, 2.95, -22.6, 0.015, 0.015, 0.56, segs=5)
B["lantern_amber"].add_uv_sphere(0.8, 2.55, -22.6, 0.22, 0.24, 0.22, u_seg=10, v_seg=6)

# Right-side tea counter tucked flush against east wall (x=3.48, 0.68m deep, covers 3.2,1.5,-21.0!)
B["wood_dark"].add_box(3.48, 0.48, -22.55, 0.66, 0.96, 3.40)
B["wood_warm"].add_box(3.48, 0.99, -22.55, 0.74, 0.07, 3.54)
B["props_detail"].add_lathe(3.48, 1.025, -22.25, [(0.06, 0.0), (0.095, 0.07), (0.075, 0.14), (0.045, 0.19), (0.032, 0.21)], segs=8, cap_bot=False, box_uv=True)
for cz_cup in (-22.85, -22.58, -21.92, -21.65):
    B["props_detail"].add_lathe(3.38, 1.025, cz_cup, [(0.026, 0.0), (0.038, 0.055), (0.035, 0.068)], segs=6, cap_bot=False, box_uv=True)

# Left-side 2 compact low tea tables + 4 wooden stools (x=-1.55 -> >4.0m central aisle!)
for tz_tbl in (-21.4, -23.7):
    B["wood_warm"].add_box(-1.55, 0.48, tz_tbl, 0.72, 0.06, 0.65)
    for lx_t in (-0.28, 0.28):
        for lz_t in (-0.25, 0.25):
            B["wood_dark"].add_box(-1.55 + lx_t, 0.23, tz_tbl + lz_t, 0.06, 0.46, 0.06)
    B["props_detail"].add_lathe(-1.55, 0.51, tz_tbl - 0.08, [(0.05, 0.0), (0.078, 0.05), (0.045, 0.12)], segs=8, cap_bot=False, box_uv=True)
    B["props_detail"].add_lathe(-1.40, 0.51, tz_tbl + 0.12, [(0.024, 0.0), (0.034, 0.048)], segs=6, cap_bot=False, box_uv=True)
    B["props_detail"].add_lathe(-1.70, 0.51, tz_tbl + 0.12, [(0.024, 0.0), (0.034, 0.048)], segs=6, cap_bot=False, box_uv=True)
    for dz_st in (-0.56, 0.56):
        B["wood_warm"].add_box(-1.55, 0.38, tz_tbl + dz_st, 0.38, 0.05, 0.34)
        for slx in (-0.14, 0.14):
            for slz in (-0.12, 0.12):
                B["wood_dark"].add_box(-1.55 + slx, 0.18, tz_tbl + dz_st + slz, 0.045, 0.36, 0.045)

# Hinged carved lattice double doors at front doorway (z=-19.8)
make_hinged_door_obj("Door_Teahouse_L", -0.52, 0.04, -19.8, (0.64, 1.29, 0.0), 1.28, 2.58, 0.10, -95.0, "Quán trà 茶决决", closed_by_default=True, mat_key="wood_dark", brass_side=1.0, lattice=True)
make_hinged_door_obj("Door_Teahouse_R", 2.12, 0.04, -19.8, (-0.64, 1.29, 0.0), 1.28, 2.58, 0.10, 95.0, "Quán trà 茶决决", closed_by_default=True, mat_key="wood_dark", brass_side=-1.0, lattice=True)

# Ornate signboard 茶决决
B["sign_cjj_h"].add_quad((tx - 1.55, 2.78, tz + 2.94), (tx + 1.55, 2.78, tz + 2.94), (tx + 1.55, 3.56, tz + 2.94), (tx - 1.55, 3.56, tz + 2.94))
B["wood_dark"].add_box(tx, 3.17, tz + 2.89, 3.24, 0.84, 0.10)

# 3D arched voussoir side windows
for side_x in (-1, 1):
    wx = tx + side_x * 3.43
    B["window_glow"].add_quad((wx, 0.92, tz + (1.1 if side_x > 0 else -0.5)), (wx, 0.92, tz + (-0.5 if side_x > 0 else 1.1)),
                              (wx, 2.38, tz + (-0.5 if side_x > 0 else 1.1)), (wx, 2.38, tz + (1.1 if side_x > 0 else -0.5)))
    for i_a in range(7):
        ang_a = math.pi * (i_a + 0.5) / 7.0
        B["stone_carved"].add_box(wx, 2.35 + math.sin(ang_a) * 0.78, tz + 0.3 + math.cos(ang_a) * 0.78, 0.18, 0.16, 0.18, rot_x=ang_a - math.pi * 0.5)

# Lower flying eaves skirt with soffit-tucked indirect LED coves (no protruding bright outer wires!)
def add_curved_led_chain(pts, thick=0.030, reach=2.3):
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        B["led_amber"].add_tube_segment(a, b, thick * 0.5, thick * 0.5, segs=4)
        register_eave_glow(a[0], a[1], a[2], b[0], b[1], b[2], reach=reach)

ef = B["roof"].add_curved_roof_slope(tx - 4.35, tx + 4.35, tz + 2.5, tz + 4.15, 4.15, 3.42, sag=0.14, eave_curl=0.44, along_z=False, return_eave_pts=True)
eb = B["roof"].add_curved_roof_slope(tx - 4.35, tx + 4.35, tz - 2.5, tz - 4.15, 4.15, 3.42, sag=0.14, eave_curl=0.44, along_z=False, return_eave_pts=True)
er = B["roof"].add_curved_roof_slope(tx + 3.1, tx + 4.55, tz - 3.85, tz + 3.85, 4.15, 3.42, sag=0.14, eave_curl=0.44, along_z=True, return_eave_pts=True)
el = B["roof"].add_curved_roof_slope(tx - 3.1, tx - 4.55, tz - 3.85, tz + 3.85, 4.15, 3.42, sag=0.14, eave_curl=0.44, along_z=True, return_eave_pts=True)
add_curved_led_chain([(p[0], p[1] - 0.06, p[2] - 0.42) for p in ef], reach=2.4)
add_curved_led_chain([(p[0], p[1] - 0.06, p[2] + 0.42) for p in eb], reach=2.4)
add_curved_led_chain([(p[0] - 0.42, p[1] - 0.06, p[2]) for p in er], reach=2.4)
add_curved_led_chain([(p[0] + 0.42, p[1] - 0.06, p[2]) for p in el], reach=2.4)

# 2nd-floor open timber gallery with turned columns, stone bases & intricate geometric fretwork balustrade!
B["wood_dark"].add_box(tx, 3.85, tz, 6.2, 0.22, 5.2)
for px_o in (-2.85, -1.35, 1.35, 2.85):
    for pz_o in (-2.42, 2.42):
        B["stone_carved"].add_lathe(tx + px_o, 3.96, tz + pz_o, [(0.20, 0.0), (0.18, 0.12)], segs=8, cap_bot=False, box_uv=True)
        B["wood_dark"].add_cylinder(tx + px_o, 5.18, tz + pz_o, 0.13, 0.12, 2.35, segs=8, cap_ends=False)
        B["wood_warm"].add_box(tx + px_o, 6.12, tz + pz_o, 0.64, 0.22, 0.14)
# Intricate geometric fretwork balustrade panels (multi-tier horizontal + vertical + inner lattice!)
B["wood_warm"].add_box(tx, 4.74, tz + 2.52, 6.0, 0.08, 0.12)
B["wood_warm"].add_box(tx, 4.40, tz + 2.52, 6.0, 0.05, 0.09)
B["wood_warm"].add_box(tx, 4.04, tz + 2.52, 6.0, 0.08, 0.12)
for k in range(25):
    B["wood_warm"].add_box(tx - 2.88 + k * 0.24, 4.39, tz + 2.52, 0.045, 0.64, 0.045)
B["wood_warm"].add_box(tx, 4.74, tz - 2.52, 6.0, 0.08, 0.12)
for s_x in (-3.0, 3.0):
    B["wood_warm"].add_box(tx + s_x, 4.74, tz, 0.12, 0.08, 5.0)
    B["wood_warm"].add_box(tx + s_x, 4.40, tz, 0.09, 0.05, 5.0)
    for k in range(17):
        B["wood_warm"].add_box(tx + s_x, 4.39, tz - 2.24 + k * 0.28, 0.045, 0.64, 0.045)
# 2F side lattice windows (f_22 right elevation!)
for s_x in (-2.95, 2.95):
    B["window_glow"].add_quad((tx + s_x, 4.78, tz - 2.1), (tx + s_x, 4.78, tz + 2.1), (tx + s_x, 5.95, tz + 2.1), (tx + s_x, 5.95, tz - 2.1))

# Interior 2nd-floor glowing walls + tea table + hanging 茶决决 banner (with backing board & top hanger rods!)
B["window_glow"].add_quad((tx - 2.2, 4.0, tz - 0.8), (tx + 2.2, 4.0, tz - 0.8), (tx + 2.2, 6.2, tz - 0.8), (tx - 2.2, 6.2, tz - 0.8))
B["wood_dark"].add_box(tx, 4.45, tz + 0.8, 1.35, 0.68, 0.85)
B["wood_dark"].add_box(tx, 5.55, tz + 2.21, 0.74, 1.32, 0.06)
B["wood_dark"].add_cylinder(tx, 6.22, tz + 2.21, 0.025, 0.025, 0.82, segs=6, rot_euler_bl=(0.0, math.pi * 0.5, 0.0))
for h_sx in (-0.28, 0.28):
    B["wood_dark"].add_cylinder(tx + h_sx, 6.38, tz + 2.21, 0.014, 0.014, 0.36, segs=5)
B["sign_cjj_v"].add_quad((tx - 0.34, 4.92, tz + 2.25), (tx + 0.34, 4.92, tz + 2.25), (tx + 0.34, 6.18, tz + 2.25), (tx - 0.34, 6.18, tz + 2.25))

# Warm golden backlit triangular gable tympanum (山花) under upper 歇山顶 eaves (f_22!)
for sz_g in (tz + 2.55, tz - 2.55):
    B["window_glow"].add_quad((tx - 2.6, 6.32, sz_g), (tx + 2.6, 6.32, sz_g), (tx + 0.3, 8.05, sz_g), (tx - 0.3, 8.05, sz_g))
    B["wood_dark"].add_box(tx, 7.15, sz_g + (0.04 if sz_g > tz else -0.04), 0.12, 1.55, 0.08)

# Dramatic upturned double flying-eave upper roof + curved concave diagonal hip ridges (戗脊) & beasts (脊兽)!
y_up_top, y_up_bot, up_sag, up_curl = 8.42, 6.12, 0.44, 1.08
uf = B["roof"].add_curved_roof_slope(tx - 4.55, tx + 4.55, tz, tz + 3.85, y_up_top, y_up_bot, sag=up_sag, eave_curl=up_curl, along_z=False, seg_u=12, seg_v=6, return_eave_pts=True)
ub = B["roof"].add_curved_roof_slope(tx - 4.55, tx + 4.55, tz, tz - 3.85, y_up_top, y_up_bot, sag=up_sag, eave_curl=up_curl, along_z=False, seg_u=12, seg_v=6, return_eave_pts=True)
add_curved_led_chain([(p[0], p[1] - 0.07, p[2] - 0.44) for p in uf], reach=2.3)
add_curved_led_chain([(p[0], p[1] - 0.07, p[2] + 0.44) for p in ub], reach=2.3)
# Exposed wooden rafter tails (椽子) along front soffit
for r_i in range(15):
    rx = tx - 3.7 + r_i * 0.53
    B["wood_warm"].add_box(rx, 6.12, tz + 2.95, 0.07, 0.08, 1.25, rot_x=0.45)

# Main ridge + tapered upturned ridge finials + CURVED CONCAVE DIAGONAL HIP RIDGES (戗脊) + beasts (脊兽)!
B["stone_carved"].add_box(tx, y_up_top + 0.08, tz, 5.8, 0.24, 0.30)
for sx in (-1, 1):
    B["stone_carved"].add_box(tx + sx * 2.95, y_up_top + 0.30, tz, 0.24, 0.54, 0.26)
    for sz_s in (-1, 1):
        hip_pts, hip_rads = [], []
        for si in range(8):
            s = si / 7.0
            tu_h = (0.18 * (1.0 - s)) if sx < 0 else (0.82 + 0.18 * s)
            tv_h = s
            end_f = (2.0 * abs(tu_h - 0.5)) ** 2.4
            hy = y_up_top + (y_up_bot - y_up_top) * tv_h - up_sag * math.sin(math.pi * tv_h) + up_curl * end_f * (tv_h ** 1.45) + 0.09
            hx = (tx - 4.55) + 9.10 * tu_h
            hz = tz + sz_s * 3.85 * tv_h
            hip_pts.append((hx, hy, hz))
            hip_rads.append(0.105 - 0.03 * s)
        # Extended upturned corner horn tip!
        last = hip_pts[-1]
        hip_pts.append((last[0] + sx * 0.18, last[1] + 0.32, last[2] + sz_s * 0.15))
        hip_rads.append(0.04)
        B["stone_carved"].add_smooth_spline_branch(hip_pts, hip_rads, segs=5)
        # 3 small sculpted ridge beasts (脊兽) perched along lower curved hip ridge!
        for b_idx in (4, 5, 6):
            bp = hip_pts[b_idx]
            B["stone_carved"].add_box(bp[0], bp[1] + 0.13, bp[2], 0.10, 0.16, 0.12)

META["lights_warm"].append({"p": [tx, 4.9, tz + 1.8], "c": [1.0, 0.68, 0.22], "e": 2.2, "r": 11.5, "night_boost": 1.65})
META["lights_warm"].append({"p": [tx, 2.1, tz + 4.2], "c": [1.0, 0.64, 0.20], "e": 1.7, "r": 9.5, "night_boost": 1.65})
add_leaf_puff(B["flower_red"], tx + 3.75, 1.4, tz + 2.85, radius=0.64, count=3)
add_hanging_lantern(tx + 3.85, 2.55, tz + 3.2, style="amber", r=0.22, h=0.40, cord_len=0.75)

# Flanking stone arched courtyard gate (拱门, f_22 bottom-left!) with smooth 16-voussoir continuous arch!
gx, gz = -5.4, -23.0
B["plaster_aged"].add_subdiv_wall(gx - 1.55, 2.2, gz, 1.3, 4.4, 0.55, seg_h=4, seg_w=2)
B["plaster_aged"].add_subdiv_wall(gx + 1.55, 2.2, gz, 1.3, 4.4, 0.55, seg_h=4, seg_w=2)
B["plaster_aged"].add_box(gx, 3.68, gz, 2.2, 1.44, 0.55)
B["roof"].add_curved_roof_slope(gx - 2.35, gx + 2.35, gz - 0.55, gz + 0.55, 4.65, 4.38, sag=0.04, eave_curl=0.10, along_z=False, seg_u=8, seg_v=2)
add_led_strip(gx - 2.1, 4.32, gz + 0.35, gx + 2.1, 4.32, gz + 0.35, thickness=0.038, register_reach=2.0)
for k in range(15):
    ang = math.pi * (k + 0.5) / 15.0
    B["stone_carved"].add_box(gx + math.cos(ang) * 1.12, 1.9 + math.sin(ang) * 1.12, gz + 0.24, 0.22, 0.24, 0.20, rot_z=ang - math.pi * 0.5)
# Walkable rear roof canopy visible above arched gate (blocking rear slab REMOVED!)
B["roof"].add_curved_roof_slope(gx - 2.8, gx + 2.8, gz - 3.6, gz - 1.4, 5.2, 4.0, sag=0.08, eave_curl=0.12, along_z=False, seg_u=6, seg_v=2)
make_hinged_door_obj("Door_PondGate", -6.30, 0.04, -23.0, (0.90, 1.22, 0.0), 1.80, 2.44, 0.08, -92.0, "Cổng Bến Sen", closed_by_default=True, mat_key="wood_dark", brass_side=1.0)
# Corner side return sealing gap between pond_gate_l (-6.30,-23.0) and pond_south_rail_w (-6.80,-24.1)!
B["plaster_aged"].add_box(-6.80, 0.90, -23.55, 0.38, 1.80, 1.15)
B["stone_carved"].add_box(-6.80, 1.84, -23.55, 0.44, 0.12, 1.22)
add_collider(-6.80, 0.95, -23.55, 0.38, 1.90, 1.15, "pond_gate_return_w")

# Lakeside Wooden Viewing Boardwalk (x in [-6.8, 4.4], z in [-27.0, -24.1], y_top=0.02, solid sub-deck under plank grooves!)
B["wood_dark"].add_box(-1.2, -0.10, -25.55, 11.2, 0.16, 2.90)
for b_i in range(28):
    bx_p = -6.6 + b_i * 0.40
    B["wood_warm"].add_box(bx_p, -0.02, -25.55, 0.395, 0.08, 2.88)
for px_bw in (-6.6, -4.4, -1.4, 1.6, 4.2):
    B["wood_dark"].add_cylinder(px_bw, -0.75, -26.85, 0.11, 0.11, 1.40, segs=6, cap_ends=False)
# Solid visible wooden boardwalk edge rails (open at north pier junction x in [-4.2, -1.4], match 0.30m colliders)
for rx0, rx1 in [(-6.8, -4.2), (-1.4, 4.4)]:
    rcx, rlen = (rx0 + rx1) * 0.5, rx1 - rx0
    B["wood_dark"].add_box(rcx, 0.90, -27.00, rlen, 0.11, 0.24)
    B["wood_warm"].add_box(rcx, 0.48, -27.00, rlen, 0.08, 0.16)
    B["wood_dark"].add_box(rcx, 0.10, -27.00, rlen, 0.14, 0.22)
    n_posts = max(2, int(rlen / 1.3) + 1)
    for pi in range(n_posts):
        B["wood_dark"].add_box(rx0 + pi * (rlen / max(1, n_posts - 1)), 0.49, -27.00, 0.18, 0.98, 0.24)
for ex_r in (-6.80, 4.40):
    B["wood_dark"].add_box(ex_r, 0.90, -25.55, 0.24, 0.11, 2.90)
    B["wood_warm"].add_box(ex_r, 0.48, -25.55, 0.16, 0.08, 2.90)
    B["wood_dark"].add_box(ex_r, 0.10, -25.55, 0.22, 0.14, 2.90)
    B["wood_dark"].add_box(ex_r, 0.49, -24.38, 0.22, 0.98, 0.20)

# Wooden Boat Pier (x in [-4.2, -1.4], z in [-29.0, -27.0], y_top=0.02, flush with widened boardwalk & solid sub-deck!)
B["wood_dark"].add_box(-2.8, -0.10, -28.0, 2.8, 0.16, 2.0)
for sx_st in (-3.95, -1.65):
    B["wood_dark"].add_box(sx_st, -0.15, -28.0, 0.18, 0.18, 2.0)
for p_i in range(7):
    pz_p = -28.85 + p_i * 0.30
    B["wood_warm"].add_box(-2.8, -0.02, pz_p, 2.8, 0.08, 0.295)
for px_pr in (-4.05, -1.55):
    for pz_pr in (-27.2, -28.85):
        B["wood_dark"].add_cylinder(px_pr, -0.75, pz_pr, 0.11, 0.11, 1.40, segs=6, cap_ends=False)
# Solid visible pier side rails (north tip z=-29.0 left open for boat boarding!) + flush outer-aligned chime & lantern posts
for px_sr in (-4.18, -1.42):
    B["wood_dark"].add_box(px_sr, 0.88, -27.95, 0.22, 0.10, 2.00)
    B["wood_warm"].add_box(px_sr, 0.46, -27.95, 0.15, 0.08, 2.00)
    B["wood_dark"].add_box(px_sr, 0.10, -27.95, 0.20, 0.14, 2.00)
B["wood_dark"].add_box(-4.20, 1.25, -28.85, 0.16, 2.55, 0.16)
B["wood_dark"].add_box(-4.12, 2.38, -28.60, 0.18, 0.09, 0.62)
B["wood_dark"].add_box(-1.40, 1.25, -28.85, 0.16, 2.55, 0.16)
B["wood_dark"].add_box(-1.48, 2.35, -28.85, 0.28, 0.08, 0.18)
B["lantern_amber"].add_uv_sphere(-1.55, 2.12, -28.85, 0.15, 0.19, 0.15, u_seg=8, v_seg=6)
B["props_detail"].add_lathe(-4.0, 0.02, -27.1, [(0.11, 0.0), (0.09, 0.24), (0.12, 0.30), (0.09, 0.34)], segs=8, cap_bot=False, box_uv=True)
B["props_detail"].add_lathe(-1.6, 0.02, -28.0, [(0.11, 0.0), (0.09, 0.24), (0.12, 0.30), (0.09, 0.34)], segs=8, cap_bot=False, box_uv=True)

# Hanging bronze wind chime (Prop_WindChime, pivot (-4.05, 2.25, -28.4))
chime_b = MeshBatch("Prop_WindChime", M["brass"], uv_scale=1.0, bake_col=False)
chime_b.add_cylinder(0.0, -0.05, 0.0, 0.008, 0.008, 0.14, segs=5)
chime_b.add_cylinder(0.0, -0.14, 0.0, 0.085, 0.070, 0.025, segs=10)
for ci, clen in enumerate((0.24, 0.28, 0.32, 0.26, 0.30)):
    ca = ci * 2 * math.pi / 5.0
    chime_b.add_cylinder(math.cos(ca) * 0.055, -0.16 - clen * 0.5, math.sin(ca) * 0.055, 0.011, 0.011, clen, segs=6)
chime_b.add_cylinder(0.0, -0.36, 0.0, 0.006, 0.006, 0.42, segs=4)
chime_b.add_box(0.0, -0.58, 0.0, 0.05, 0.14, 0.008)
chime_obj = chime_b.finalize(col_main, smooth=True)
chime_obj.location = V(-4.05, 2.25, -28.4)

# Teahouse Walk Deck + Hollow Wall (>=0.32m thick!)/Counter/Table/Gate/Boardwalk/Pier Colliders (>=0.30m!)
add_walk_deck(0.8, 0.04, -22.8, 7.2, 6.8, thick=0.28, tag="teahouse_floor", surface="wood")
add_walk_deck(-1.2, 0.02, -25.55, 11.2, 2.90, thick=0.24, tag="pond_boardwalk", surface="wood")
add_walk_deck(-2.8, 0.02, -28.00, 2.8, 2.00, thick=0.24, tag="boat_pier", surface="wood")

add_collider(-1.56, 1.70, -19.93, 2.08, 3.40, 0.32, "teahouse_front_l")
add_collider(3.16, 1.70, -19.93, 2.08, 3.40, 0.32, "teahouse_front_r")
add_collider(0.80, 3.03, -19.93, 2.64, 0.74, 0.32, "teahouse_front_hdr")
add_collider(-1.35, 1.70, -25.27, 2.50, 3.40, 0.32, "teahouse_back_l")
add_collider(2.95, 1.70, -25.27, 2.50, 3.40, 0.32, "teahouse_back_r")
add_collider(0.80, 2.975, -25.27, 1.80, 0.85, 0.32, "teahouse_back_hdr")
add_collider(-2.47, 1.70, -22.60, 0.32, 3.40, 5.10, "teahouse_side_l")
add_collider(4.07, 1.70, -22.60, 0.32, 3.40, 5.10, "teahouse_side_r")
add_collider(3.48, 0.52, -22.55, 0.74, 1.05, 3.60, "teahouse_counter")
add_solid_prop("teahouse_counter", 3.48, 0.52, -22.55)
add_collider(-1.55, 0.26, -21.4, 0.74, 0.52, 0.68, "teahouse_table_1")
add_solid_prop("teahouse_table_1", -1.55, 0.26, -21.4)
add_collider(-1.55, 0.26, -23.7, 0.74, 0.52, 0.68, "teahouse_table_2")
add_solid_prop("teahouse_table_2", -1.55, 0.26, -23.7)
for s_idx, sz_stool in enumerate((-21.96, -20.84, -24.26, -23.14)):
    add_collider(-1.55, 0.20, sz_stool, 0.38, 0.40, 0.34, f"teahouse_stool_{s_idx}")
add_collider(-6.95, 2.2, -23.0, 1.30, 4.4, 0.58, "pond_gate_l")
add_collider(-3.85, 2.2, -23.0, 1.30, 4.4, 0.58, "pond_gate_r")
add_collider(-5.40, 3.68, -23.0, 2.20, 1.44, 0.58, "pond_gate_hdr")
B["plaster_aged"].add_box(-2.90, 1.7, -23.0, 0.72, 3.4, 0.42)
add_collider(-2.90, 1.7, -23.0, 0.72, 3.4, 0.46, "teahouse_gate_link")
add_collider(-5.5, 0.50, -27.00, 2.6, 1.0, 0.30, "boardwalk_rail_n_w")
add_collider(1.5, 0.50, -27.00, 5.8, 1.0, 0.30, "boardwalk_rail_n_e")
add_collider(-6.8, 0.50, -25.55, 0.30, 1.0, 2.90, "boardwalk_rail_w")
add_collider(4.4, 0.50, -25.55, 0.30, 1.0, 2.90, "boardwalk_rail_e")
add_collider(-4.2, 0.50, -28.00, 0.30, 1.0, 2.00, "pier_rail_w")
add_collider(-1.4, 0.50, -28.00, 0.30, 1.0, 2.00, "pier_rail_e")
add_collider(-4.20, 1.25, -28.85, 0.30, 2.55, 0.30, "pier_post_w")
add_collider(-1.40, 1.25, -28.85, 0.30, 2.55, 0.30, "pier_post_e")


# ===========================================================================
# 6. LOTUS POND, WEEPING WILLOW, VOLUMETRIC 乌篷船 & FAR BANK (f_24!)
# ===========================================================================
far_segs = [(-22.0, -14.0, 6.2), (-14.0, -4.0, 4.8), (-4.0, 6.0, 4.2), (6.0, 14.0, 6.8)]
for fx0, fx1, fh in far_segs:
    fw, fxc = fx1 - fx0, (fx0 + fx1) * 0.5
    B["plaster"].add_subdiv_wall(fxc, fh * 0.5, -42.8, fw, fh, 0.65, seg_h=5, seg_w=3)
    B["plaster_aged"].add_box(fxc, 0.6, -42.45, fw, 1.2, 0.08)
    B["roof"].add_box(fxc, fh + 0.14, -42.65, fw + 0.3, 0.24, 1.15)
    add_led_strip(fx0 + 0.1, fh - 0.06, -42.18, fx1 - 0.1, fh - 0.06, -42.18, thickness=0.042, register_reach=2.6)

# Proud carved stone lakeside doorway portal + tiled hood
B["stone_carved"].add_box(-3.2, 1.38, -42.36, 2.40, 2.76, 0.30)
B["stone_carved"].add_box(-3.2, 2.86, -42.26, 2.80, 0.26, 0.44)
B["roof"].add_box(-3.2, 3.06, -42.20, 3.05, 0.18, 0.62)
B["wood_dark"].add_box(-3.2, 1.18, -42.16, 1.48, 2.36, 0.14)

# Background tier lakeside buildings + cantilevered wooden 吊脚楼 (fixed aligned roofs, ZERO floating slabs!)
B["plaster"].add_subdiv_wall(-16.5, 4.2, -45.6, 11.0, 8.4, 5.2, seg_h=5, seg_w=3)
B["wood_dark"].add_box(-13.8, 5.2, -42.6, 3.2, 1.8, 1.2)
B["wood_dark"].add_box(-15.1, 4.25, -42.6, 0.18, 0.5, 1.1)
B["wood_dark"].add_box(-12.5, 4.25, -42.6, 0.18, 0.5, 1.1)
B["window_glow"].add_quad((-14.9, 4.7, -41.98), (-12.7, 4.7, -41.98), (-12.7, 5.7, -41.98), (-14.9, 5.7, -41.98))
B["roof"].add_curved_roof_slope(-22.2, -10.8, -45.6, -42.8, 9.65, 8.15, sag=0.16, eave_curl=0.34, along_z=False)
add_led_strip(-22.0, 8.08, -42.95, -11.0, 8.08, -42.95, thickness=0.042, register_reach=2.6)

# Right far-bank 2F pavilion cleanly seated on wall (fixes v1.0 floating roof!)
B["plaster"].add_subdiv_wall(10.0, 4.1, -45.4, 8.4, 8.2, 4.8, seg_h=5, seg_w=3)
B["roof"].add_curved_roof_slope(5.6, 14.4, -45.4, -42.8, 9.35, 8.05, sag=0.15, eave_curl=0.30, along_z=False)
add_led_strip(5.8, 7.98, -42.95, 14.2, 7.98, -42.95, thickness=0.042, register_reach=2.6)
B["magenta_uplight"].add_box(-7.5, -0.32, -41.95, 8.5, 0.14, 0.18)

# Massive layered round-canopy tree silhouetted against sunset (f_24!)
B["bark"].add_smooth_spline_branch([(-8.8, 0.0, -44.2), (-8.7, 2.8, -44.1), (-8.6, 5.6, -44.0)], [0.54, 0.38, 0.26], segs=8)
for ox, oy, oz, rad in [
    (-8.6, 7.8, -44.0, 3.6), (-11.0, 6.8, -44.2, 2.7), (-6.2, 7.0, -43.8, 2.7),
    (-8.8, 9.9, -44.0, 2.5), (-7.4, 8.8, -44.3, 2.3), (-10.2, 8.8, -43.9, 2.2),
]:
    add_leaf_puff(B["leaf"], ox, oy, oz, radius=rad, count=6, vertical_stretch=0.92)

# Lush Sculpted Multi-Tiered Weeping Willow framing top-left corner (f_24!)
B["bark"].add_smooth_spline_branch([(-19.2, 0.0, -25.4), (-17.8, 3.4, -26.2), (-14.8, 5.8, -27.4), (-12.0, 5.7, -28.0)], [0.44, 0.27, 0.15, 0.06], segs=7)
B["bark"].add_smooth_spline_branch([(-17.8, 3.4, -26.2), (-16.2, 5.6, -24.6)], [0.20, 0.09], segs=6)
for fx, fy, fz, w, h, ang in [
    (-16.8, 4.4, -27.0, 1.65, 4.0, 0.2), (-15.8, 4.5, -27.5, 1.55, 3.8, 0.7),
    (-14.8, 4.7, -27.9, 1.45, 3.6, 0.1), (-13.8, 4.8, -28.1, 1.35, 3.3, -0.35),
    (-12.9, 5.0, -28.3, 1.25, 3.0, 0.45), (-16.0, 4.2, -25.6, 1.50, 3.7, 1.1),
    (-17.3, 4.3, -26.3, 1.65, 4.1, -0.45), (-14.3, 4.5, -26.7, 1.35, 3.4, 0.9),
    (-17.0, 4.7, -27.7, 1.55, 3.8, 0.55), (-13.3, 4.9, -27.5, 1.25, 3.0, -0.6),
    (-15.2, 4.3, -26.4, 1.40, 3.5, -0.2), (-12.2, 5.1, -27.8, 1.15, 2.8, 0.25),
    (-16.3, 4.9, -28.2, 1.50, 3.6, 0.85), (-14.1, 5.0, -28.6, 1.30, 3.2, -0.5),
]:
    dx, dz = math.cos(ang) * w * 0.5, math.sin(ang) * w * 0.5
    B["willow"].add_quad((fx - dx, fy - h * 0.5, fz - dz), (fx + dx, fy - h * 0.5, fz + dz),
                         (fx + dx, fy + h * 0.5, fz + dz), (fx - dx, fy + h * 0.5, fz - dz), double=True)

# Dense cupped lotus pads + crossed multi-card Foliage_LotusBlooms (lotus_bloom.png, f_24!)
def add_lotus_bloom_card(bx, by, bz, scale=0.32):
    yaw0 = RNG.uniform(0, math.pi)
    for dyaw in (0.0, math.pi * 0.52):
        ang = yaw0 + dyaw
        hw = scale * 0.5
        dx, dz = math.cos(ang) * hw, math.sin(ang) * hw
        B["lotus_bloom"].add_quad((bx - dx, by - 0.04, bz - dz), (bx + dx, by - 0.04, bz + dz),
                                  (bx + dx, by + scale, bz + dz), (bx - dx, by + scale, bz - dz), double=True)

lotus_zones = [
    (-14.6, -26.5, 34), (-10.2, -26.2, 42), (-6.6, -25.8, 28),
    (-16.0, -39.5, 28), (-8.8, -39.8, 28), (2.2, -39.2, 34), (8.2, -38.5, 26),
]
for lx0, lz0, cnt in lotus_zones:
    for _ in range(cnt):
        px = lx0 + RNG.uniform(-3.0, 3.0)
        pz = lz0 + RNG.uniform(-1.5, 1.5)
        rad = RNG.uniform(0.40, 0.86)
        py = WATER_Y + RNG.uniform(0.06, 0.50)
        ang = RNG.uniform(0, 2 * math.pi)
        tilt = RNG.uniform(-0.32, 0.32)
        c, s = math.cos(ang), math.sin(ang)
        B["lotus_leaf"].add_quad((px - c * rad - s * rad, py - tilt * rad, pz - s * rad + c * rad),
                                 (px + c * rad - s * rad, py + tilt * rad, pz + s * rad + c * rad),
                                 (px + c * rad + s * rad, py + tilt * rad, pz + s * rad - c * rad),
                                 (px - c * rad + s * rad, py - tilt * rad, pz - s * rad - c * rad), double=True)
        B["bark"].add_cylinder(px, (WATER_Y + py) * 0.5, pz, 0.014, 0.012, max(0.08, py - WATER_Y), segs=3, cap_ends=False)
        if RNG.random() < 0.24:
            by = py + 0.14
            B["bark"].add_cylinder(px, (WATER_Y + by) * 0.5, pz, 0.015, 0.012, max(0.1, by - WATER_Y), segs=3, cap_ends=False)
            add_lotus_bloom_card(px, by, pz, scale=RNG.uniform(0.28, 0.42))

# Foreground bottom-right crimson/rose flower spray & lush lotus pads for Preset 6 (f_24 bottom-right!)
for fx, fy, fz in [(-10.2, 0.18, -24.7), (-9.3, 0.28, -24.9), (-8.5, 0.14, -24.6), (-11.1, 0.10, -25.1)]:
    add_leaf_puff(B["flower_red"], fx, fy, fz, radius=0.46, count=3, vertical_stretch=0.88)
    add_lotus_bloom_card(fx + 0.22, fy - 0.12, fz - 0.25, scale=0.36)

# Solid Watertight Volumetric Black-Awning Boat (乌篷船) — consistent outward normals under cull_back!
bx0, by0, bz0 = -2.8, WATER_Y, -31.2
hull_stations = [(-2.15, 0.16, 0.44), (-1.65, 0.52, 0.22), (-1.0, 0.72, 0.10), (0.0, 0.76, 0.08),
                 (1.0, 0.72, 0.10), (1.65, 0.52, 0.22), (2.15, 0.16, 0.44)]
hull_t = 0.06
hull_rings = []
for z_st, w_st, y_st in hull_stations:
    # 8-point closed U-section cross-section ring (outer bottom-left, outer bottom-right, outer gunwale-right,
    # inner gunwale-right, inner floor-right, inner floor-left, inner gunwale-left, outer gunwale-left)
    pts_sec = [
        (-w_st * 0.72, y_st - 0.14, z_st),
        (w_st * 0.72, y_st - 0.14, z_st),
        (w_st, y_st + 0.28, z_st),
        (w_st - hull_t, y_st + 0.28, z_st),
        (w_st * 0.66 - hull_t * 0.5, y_st - 0.07, z_st),
        (-w_st * 0.66 + hull_t * 0.5, y_st - 0.07, z_st),
        (-w_st + hull_t, y_st + 0.28, z_st),
        (-w_st, y_st + 0.28, z_st),
    ]
    hull_rings.append([B["boat_hull"].bm.verts.new(V(*p)) for p in pts_sec])

for i in range(len(hull_rings) - 1):
    r0, r1 = hull_rings[i], hull_rings[i + 1]
    for s in range(8):
        sn = (s + 1) % 8
        try:
            f = B["boat_hull"].bm.faces.new([r0[s], r0[sn], r1[sn], r1[s]])
            B["boat_hull"]._apply_box_uv(f, 0.5)
        except ValueError:
            pass
# Cap stern & bow solid transoms cleanly
for end_ring, rev in ((hull_rings[0], True), (hull_rings[-1], False)):
    # Connect outer/inner pairs into solid end cap quads
    for a, b, c, d in [(0, 1, 4, 5), (1, 2, 3, 4), (5, 6, 7, 0)]:
        vs = [end_ring[i] for i in ([d, c, b, a] if rev else [a, b, c, d])]
        try:
            f = B["boat_hull"].bm.faces.new(vs)
            B["boat_hull"]._apply_box_uv(f, 0.5)
        except ValueError:
            pass

# Ribbed smooth bamboo-mat arched awning cabin (shared-vertex closed manifold!)
aw_segs, aw_r_x, aw_r_y, aw_y0, aw_z0, aw_z1, aw_t = 12, 0.71, 0.96, 0.34, -1.32, 1.32, 0.065
aw_rings_z0 = []
aw_rings_z1 = []
for i in range(aw_segs + 1):
    t = (i / aw_segs) * math.pi
    xo, yo = math.cos(t) * (aw_r_x + aw_t), aw_y0 + math.sin(t) * (aw_r_y + aw_t)
    xi, yi = math.cos(t) * aw_r_x, aw_y0 + math.sin(t) * aw_r_y
    aw_rings_z0.append((B["boat_awning"].bm.verts.new(V(xo, yo, aw_z0)), B["boat_awning"].bm.verts.new(V(xi, yi, aw_z0))))
    aw_rings_z1.append((B["boat_awning"].bm.verts.new(V(xo, yo, aw_z1)), B["boat_awning"].bm.verts.new(V(xi, yi, aw_z1))))
for i in range(aw_segs):
    o00, i00 = aw_rings_z0[i]
    o10, i10 = aw_rings_z0[i + 1]
    o01, i01 = aw_rings_z1[i]
    o11, i11 = aw_rings_z1[i + 1]
    for vs in [(o00, o01, o11, o10), (i10, i11, i01, i00), (o01, i01, i11, o11), (o10, i10, i00, o00)]:
        try:
            f = B["boat_awning"].bm.faces.new(vs)
            B["boat_awning"]._apply_box_uv(f, 0.5)
        except ValueError:
            pass
for end_ring, rev in ((aw_rings_z0[0], aw_rings_z1[0]), (aw_rings_z0[-1], aw_rings_z1[-1])):
    try:
        f = B["boat_awning"].bm.faces.new([end_ring[0], end_ring[1], rev[1], rev[0]])
        B["boat_awning"]._apply_box_uv(f, 0.5)
    except ValueError:
        pass
for rz_h in (-1.28, -0.42, 0.42, 1.28):
    rib_pts = [(math.cos(i / 10.0 * math.pi) * 0.79, aw_y0 + math.sin(i / 10.0 * math.pi) * 1.04, rz_h) for i in range(11)]
    B["boat_hull"].add_smooth_spline_branch(rib_pts, [0.024] * 11, segs=5)
B["boat_hull"].add_tube_segment((0.45, 0.56, -1.4), (0.95, -0.08, -2.45), 0.032, 0.048, segs=6)
B["boat_lantern"].add_uv_sphere(0.0, 0.80, 1.56, 0.12, 0.15, 0.12, u_seg=10, v_seg=6)
# Boat lantern is light #7 of 7 (within GLES3 8-light/mesh limit alongside player_lantern_light!)
META["lights_warm"].append({"p": [bx0, WATER_Y + 1.05, bz0 + 1.75], "c": [1.0, 0.58, 0.18], "e": 1.35, "r": 5.8, "night_boost": 1.5})


# ===========================================================================
# 7. BACKGROUND TOWN SKYLINE WINGS + CYPRESS SPIRE + MISTY HILLS (f_20, f_24, f_26!)
# ===========================================================================
# Merged into Town_Plaster / Town_Roof / Town_WoodDark / Town_WindowGlow / Town_LED_Amber for 0 extra draw calls!

def add_skyline_wing(cx, cz, sx, sy, sz, step_heights, along_z=True, face_dir=1, has_veranda=False, led=True):
    """Low-poly Huizhou skyline building wing routed into Env_Sky_* batches (zero shadow, culled from refl!)."""
    B["sky_plaster"].add_subdiv_wall(cx, sy * 0.5, cz, sx, sy, sz, seg_h=3, seg_w=2)
    if along_z:
        add_matouqiang_wall(cx + face_dir * (sx * 0.5 + 0.1), cz, sz + 0.6, sy, step_heights, face_dir=face_dir,
                            thick=0.45, led=led, medallion=False, frieze=False, lean_skyline=True)
        B["sky_roof"].add_curved_roof_slope(cx - sx * 0.55, cx + sx * 0.55, cz - sz * 0.5, cz + sz * 0.5,
                                             sy + 1.05, sy + 0.05, sag=0.10, eave_curl=0.14, along_z=True, seg_u=4, seg_v=2)
    else:
        # Matouqiang along X-axis
        n = len(step_heights)
        seg_x = sx / n
        x_start = cx - sx * 0.5
        for i, h in enumerate(step_heights):
            xc = x_start + (i + 0.5) * seg_x
            B["sky_plaster"].add_subdiv_wall(xc, h * 0.5, cz + face_dir * (sz * 0.5 + 0.1), seg_x + 0.04, h, 0.45, seg_h=3, seg_w=2)
            B["sky_roof"].add_box(xc, h + 0.13, cz + face_dir * (sz * 0.5 + 0.1), seg_x + 0.30, 0.18, 0.90)
            if led:
                lz = cz + face_dir * (sz * 0.5 + 0.36)
                add_led_strip(xc - seg_x * 0.48, h - 0.04, lz, xc + seg_x * 0.48, h - 0.04, lz, thickness=0.036, register_reach=2.6)
        B["sky_roof"].add_curved_roof_slope(cx - sx * 0.5, cx + sx * 0.5, cz - sz * 0.55, cz + sz * 0.55,
                                             sy + 1.05, sy + 0.05, sag=0.10, eave_curl=0.14, along_z=False, seg_u=4, seg_v=2)
    if has_veranda:
        vx = cx + face_dir * (sx * 0.5 + 0.45) if along_z else cx
        vz = cz if along_z else cz + face_dir * (sz * 0.5 + 0.45)
        vsx = 0.85 if along_z else sx * 0.65
        vsz = sz * 0.65 if along_z else 0.85
        B["sky_wood_dark"].add_box(vx, sy * 0.62, vz, vsx, 1.5, vsz)
        if along_z:
            wx = vx + face_dir * 0.44
            B["sky_window_glow"].add_quad((wx, sy * 0.62 - 0.5, vz - vsz * 0.38), (wx, sy * 0.62 - 0.5, vz + vsz * 0.38),
                                          (wx, sy * 0.62 + 0.5, vz + vsz * 0.38), (wx, sy * 0.62 + 0.5, vz - vsz * 0.38))
        else:
            wz = vz + face_dir * 0.44
            B["sky_window_glow"].add_quad((vx - vsx * 0.38, sy * 0.62 - 0.5, wz), (vx + vsx * 0.38, sy * 0.62 - 0.5, wz),
                                          (vx + vsx * 0.38, sy * 0.62 + 0.5, wz), (vx - vsx * 0.38, sy * 0.62 + 0.5, wz))


# 1) West Skyline behind courtyard (x < -18)
add_skyline_wing(-23.5, 11.5, 6.0, 6.8, 12.0, [7.2, 8.6, 9.6, 8.0], along_z=True, face_dir=1, has_veranda=True)
add_skyline_wing(-23.5, -5.0, 6.5, 6.4, 14.0, [7.0, 8.4, 7.4], along_z=True, face_dir=1, has_veranda=False)
add_skyline_wing(-22.0, -18.0, 6.0, 6.6, 9.0, [7.0, 8.2, 7.2], along_z=True, face_dir=1, has_veranda=True)

# 2) East Skyline behind widened street shops (x > 10.6)
add_skyline_wing(16.0, 10.5, 6.5, 7.0, 13.0, [7.6, 9.0, 8.0], along_z=True, face_dir=-1, has_veranda=True)
add_skyline_wing(16.0, -5.5, 6.5, 7.2, 14.0, [7.8, 9.4, 10.2, 8.2], along_z=True, face_dir=-1, has_veranda=True)
add_skyline_wing(14.8, -19.5, 6.2, 6.6, 9.5, [7.2, 8.6, 7.4], along_z=True, face_dir=-1, has_veranda=True)

# 3) Teahouse Flanking Wings (kept well clear of pond & Preset 6 camera at [-13.6, 2.30, -23.4]!)
add_skyline_wing(14.6, -23.5, 5.2, 5.8, 5.2, [6.4, 7.8, 6.8], along_z=False, face_dir=1, has_veranda=True)
add_skyline_wing(-25.5, -21.5, 5.5, 5.6, 7.0, [6.4, 7.6, 6.6], along_z=True, face_dir=1, has_veranda=False)

# 4) Far Pond Bank Skyline (z < -45, multi-layered Huizhou rooftops & 2-3 story wooden verandas, f_20 & f_24!)
add_skyline_wing(-6.0, -49.5, 11.0, 8.2, 5.5, [8.8, 10.4, 11.4, 9.4], along_z=False, face_dir=1, has_veranda=True)
add_skyline_wing(6.5, -50.5, 10.5, 8.8, 5.5, [9.2, 10.8, 11.8, 9.8], along_z=False, face_dir=1, has_veranda=True)
add_skyline_wing(-19.0, -50.0, 10.0, 7.8, 5.2, [8.4, 9.8, 8.8], along_z=False, face_dir=1, has_veranda=False)
add_skyline_wing(17.5, -48.5, 8.5, 7.6, 5.2, [8.2, 9.6, 8.4], along_z=False, face_dir=1, has_veranda=False)

# Tall slender cypress/pagoda-tree spire + layered background canopy silhouettes (f_20 & f_24!)
B["bark"].add_smooth_spline_branch([(2.6, 0.0, -51.5), (2.6, 6.5, -51.5), (2.6, 13.5, -51.5)], [0.38, 0.22, 0.06], segs=6)
for cy_s, cr_s in [(6.8, 1.8), (8.6, 1.65), (10.4, 1.45), (12.0, 1.20), (13.4, 0.90), (14.5, 0.65)]:
    add_leaf_puff(B["leaf"], 2.6, cy_s, -51.5, radius=cr_s, count=3, vertical_stretch=1.35)
for cx_b, cy_b, cz_b, rad_b in [(-18.5, 7.2, -47.0, 3.0), (-2.0, 6.8, -46.8, 2.8), (13.8, 7.4, -46.8, 3.0), (16.2, 6.2, -26.5, 2.6)]:
    add_leaf_puff(B["leaf"], cx_b, cy_b, cz_b, radius=rad_b, count=4, vertical_stretch=0.90)

# Three-layer misty distant mountain rings
for ring_r, h_base, h_amp, segs, phase in [(74.0, 9.5, 4.0, 64, 0.2), (94.0, 16.5, 6.4, 64, 1.9), (118.0, 23.0, 8.5, 64, 3.6)]:
    for i in range(segs):
        a0, a1 = i * 2 * math.pi / segs, (i + 1) * 2 * math.pi / segs
        h0 = h_base + h_amp * (0.55 * math.sin(a0 * 2.0 + phase) + 0.30 * math.cos(a0 * 5.0 - phase) + 0.15 * math.sin(a0 * 9.0))
        h1 = h_base + h_amp * (0.55 * math.sin(a1 * 2.0 + phase) + 0.30 * math.cos(a1 * 5.0 - phase) + 0.15 * math.sin(a1 * 9.0))
        x0, z0 = math.cos(a0) * ring_r, -12.0 + math.sin(a0) * ring_r
        x1, z1 = math.cos(a1) * ring_r, -12.0 + math.sin(a1) * ring_r
        B["hills"].add_quad((x0, -2.5, z0), (x1, -2.5, z1), (x1, h1, z1), (x0, h0, z0), double=True)
B["soil"].add_box(-2.0, -1.65, -10.0, 240.0, 0.20, 240.0)


# ===========================================================================
# 8. CALIBRATED 6 CAMERA PRESETS MATCHING aim.mp4
# ===========================================================================
META["presets"] = [
    {"id": "window_courtyard", "name": "1. Cửa sổ sân hồng", "pos": [-6.4, 4.55, 16.0], "target": [-11.8, 3.85, 6.2], "fov": 58.0, "night": 0.06,
     "desc": "Qua khung cửa gỗ & dây hoa đỏ ngắm sân hồng, đèn cá chép & mặt trời lặn (0:00–0:06)"},
    {"id": "matouqiang_promenade", "name": "2. Tường đầu ngựa", "pos": [5.4, 1.95, 18.8], "target": [-4.2, 4.1, 4.5], "fov": 54.0, "night": 0.20,
     "desc": "Phố bờ kênh rộng ngắm dãy Mã Đầu Tường viền LED vàng & tường hoa gạch (0:08–0:09)"},
    {"id": "courtyard_closeup", "name": "3. Góc sân 如意", "pos": [-10.4, 2.15, 15.8], "target": [-10.4, 1.75, 4.4], "fov": 58.0, "night": 0.08,
     "desc": "Sân rộng mở thoáng, cây hồng vươn từ trái, dây leo tường cổ, bảng 如意, chum gốm & lầu gỗ ngắm hoàng hôn (0:06–0:07)"},
    {"id": "canal_night", "name": "4. Kênh phố đêm", "pos": [1.05, 2.55, 11.8], "target": [-0.25, 1.85, -14.0], "fov": 56.0, "night": 0.96,
     "desc": "Kênh hẹp phản chiếu thật, bậc đá xuống nước, cửa vòm 甜颜蜜屿 & đèn 江南夜色 (0:10–0:14)"},
    {"id": "teahouse_chajuejue", "name": "5. Quán trà 茶决决", "pos": [2.2, 2.55, -13.4], "target": [-0.2, 4.55, -22.6], "fov": 66.0, "night": 0.44,
     "desc": "Lầu trà 2 tầng mái cong 歇山顶 dưới hoàng hôn rực cam (0:11)"},
    {"id": "lotus_pond", "name": "6. Ao sen & Thuyền", "pos": [-13.6, 2.30, -23.4], "target": [-3.8, 1.65, -40.8], "fov": 60.0, "night": 0.16,
     "desc": "Liễu rủ, lá sen, hoa sen đỏ, thuyền mui đen 乌篷船 & mặt hồ soi bóng tường vàng (0:12)"},
]

META["interactables"] = [
    {"id": "seat_east_bench", "kind": "seat", "label": "Ngồi nghỉ ghế đá bờ kênh", "pos": [6.00, 0.56, 14.75], "sit_pos": [6.00, 0.56, 14.75], "sit_yaw_deg": 90.0},
    {"id": "seat_courtyard_chair", "kind": "seat", "label": "Ngồi ghế gỗ sân hồng", "pos": [-8.0, 0.45, 5.55], "sit_pos": [-8.0, 0.45, 5.55], "sit_yaw_deg": 180.0},
    {"id": "seat_teahouse_1", "kind": "seat", "label": "Ngồi bàn trà trước", "pos": [-1.55, 0.44, -20.84], "sit_pos": [-1.55, 0.44, -20.84], "sit_yaw_deg": 0.0},
    {"id": "seat_teahouse_2", "kind": "seat", "label": "Ngồi bàn trà sau", "pos": [-1.55, 0.44, -23.14], "sit_pos": [-1.55, 0.44, -23.14], "sit_yaw_deg": 0.0},
    {"id": "lantern_courtyard", "kind": "lantern", "label": "Bật/tắt đèn lồng sân hồng", "pos": [-10.7, 2.08, 6.2], "color": [1.0, 0.45, 0.16], "range": 6.5},
    {"id": "lantern_sweetshop", "kind": "lantern", "label": "Bật/tắt đèn tiệm 甜颜蜜屿", "pos": [-4.06, 2.22, 2.78], "color": [1.0, 0.40, 0.28], "range": 6.0},
    {"id": "lantern_teahouse", "kind": "lantern", "label": "Bật/tắt đèn trần quán trà", "pos": [0.8, 2.55, -22.6], "color": [1.0, 0.68, 0.26], "range": 7.5},
    {"id": "lantern_pier", "kind": "lantern", "label": "Bật/tắt đèn bến thuyền", "pos": [-1.55, 2.12, -28.85], "color": [1.0, 0.60, 0.20], "range": 6.5},
    {"id": "board_courtyard_menu", "kind": "board", "label": "Đọc thực đơn sân 如意", "pos": [-7.85, 0.92, 4.92],
     "title": "Thực đơn Sân Hồng 如意",
     "body": "Trà xanh Hoàng Sơn Mao Phong — 28 tệ\nBánh hoa quế nóng — 18 tệ\nHồng chín ủ mật thu — 22 tệ\nLeo cầu thang gỗ lên Lầu Sân Hồng ngắm hoàng hôn bên đèn cá chép."},
    {"id": "board_east_tea", "kind": "board", "label": "Đọc bảng tiệm trà phố Đông", "pos": [7.15, 1.35, -12.5],
     "title": "Tiệm trà cổ phố Đông",
     "body": "Tường đầu ngựa Mã Đầu Tường (马头墙) đặc trưng kiến trúc Huy Châu vừa chắn lửa vừa dẫn ánh đèn vàng soi bóng dòng kênh."},
    {"id": "board_teahouse_lore", "kind": "board", "label": "Đọc bảng quán trà 茶决决", "pos": [3.40, 1.35, -22.55],
     "title": "Quán trà 茶决决",
     "body": "Lầu trà hai tầng mái cong 歇山顶 dựng sát ao sen. Lối sau mở thông ra sàn gỗ ngắm thuyền mui đen 乌篷船 và hoàng hôn."},
    {"id": "wind_chime_pier", "kind": "chime", "label": "Gõ chuông gió đồng", "pos": [-4.05, 2.05, -28.4], "node": "Prop_WindChime"},
    {"id": "boat_wupeng", "kind": "boat", "label": "Lên thuyền 乌篷船", "pos": [-2.8, 0.25, -28.8]},
]

META["zones"] = [
    {"id": "east_pier", "name": "1. Bến Đông", "short": "Bến Đông", "pos": [4.4, 0.08, 18.0], "yaw_deg": 22.0},
    {"id": "courtyard", "name": "2. Sân Hồng 如意", "short": "Sân Như Ý", "pos": [-10.4, 0.08, 10.6], "yaw_deg": 0.0},
    {"id": "sweet_shop", "name": "3. Cửa 甜颜蜜屿", "short": "甜颜蜜屿", "pos": [-3.55, 0.08, 3.77], "yaw_deg": 90.0},
    {"id": "arch_bridge", "name": "4. Cầu Vòm Đá", "short": "Cầu Vòm", "pos": [4.0, 0.08, -15.8], "yaw_deg": 90.0},
    {"id": "teahouse", "name": "5. Quán Trà 茶决决", "short": "Quán Trà", "pos": [0.8, 0.12, -21.6], "yaw_deg": 0.0},
    {"id": "lotus_dock", "name": "6. Bến Ao Sen", "short": "Bến Sen", "pos": [-2.8, 0.10, -27.4], "yaw_deg": 0.0},
    {"id": "courtyard_balcony", "name": "7. Lầu Sân Hồng", "short": "Lầu Sân", "pos": [-15.0, 3.12, 7.6], "yaw_deg": -90.0},
]

META["map_shapes"] = {
    "water": [
        [-1.82, -18.15, 1.82, 20.0],
        [-22.5, -42.0, 16.0, -24.1],
    ],
    "walkways": [
        [-4.7, -24.1, -1.96, 20.0],
        [1.96, 3.77, 9.4, 20.0],
        [1.96, -24.1, 9.4, 0.23],
        [3.64, 0.23, 9.4, 3.77],
        [-4.7, 20.0, 9.25, 22.6],
        [-18.4, -24.1, 9.25, -18.15],
        [-22.0, -44.0, 16.0, -41.6],
    ],
    "courtyards": [
        [-17.4, 4.4, -4.7, 17.8],
    ],
    "piers": [
        [-6.8, -27.0, 4.4, -24.1],
        [-4.2, -29.0, -1.4, -27.0],
    ],
    "bridges": [
        [-2.2, -5.7, 2.2, -3.3],
        [-2.3, -16.9, 2.3, -14.7],
    ],
    "buildings": [
        [-5.9, -20.6, -4.7, 19.8],
        [9.4, -19.0, 12.2, 15.0],
        [-17.4, 4.5, -13.4, 11.6],
        [-16.7, 11.8, -16.1, 18.0],
        [-15.5, 0.5, -9.7, 3.5],
        [-22.0, -44.5, 14.0, -42.5],
    ],
    "interiors": [
        [-2.6, -25.4, 4.2, -19.8],
        [-6.8, 2.40, -4.4, 5.20],
    ],
}

# Finalize meshes + boat transform
total_tris = 0
mesh_count = 0
batch_tris = {}
for key, batch in B.items():
    if key in ("boat_hull", "boat_awning", "boat_lantern"):
        continue
    smooth = key in ("persimmon", "lantern_red", "lantern_amber", "ceramic_dark", "brass", "stone_carved", "props_detail")
    split_deg = 42.0 if key in ("stone_carved", "props_detail") else None
    obj = batch.finalize(col_main, smooth=smooth, split_sharp_deg=split_deg)
    if obj:
        mesh_count += 1
        t = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
        batch_tris[obj.name] = t
        total_tris += t

boat_parent = bpy.data.objects.new("Boat_Awning_Root", None)
boat_parent.location = V(bx0, by0, bz0)
col_main.objects.link(boat_parent)
for bkey in ("boat_hull", "boat_awning", "boat_lantern"):
    obj = B[bkey].finalize(col_main, smooth=(bkey == "boat_lantern"))
    if obj:
        obj.parent = boat_parent
        mesh_count += 1
        t = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
        batch_tris[obj.name] = t
        total_tris += t

bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=str(OUT_GLB),
    export_format="GLB",
    use_selection=False,
    export_yup=True,
    export_apply=True,
    export_texcoords=True,
    export_normals=True,
    export_materials="EXPORT",
    export_image_format="AUTO",
    export_vertex_color="NAME",
    export_vertex_color_name="Col",
    export_all_vertex_colors=True,
)
# Automated v4.0 invariant checks before writing final metadata
thin_cols = [(c["tag"], c["s"]) for c in META["colliders"] if min(c["s"]) < 0.299]
if thin_cols:
    raise RuntimeError(f"v4.0 FAIL: thin colliders (<0.30m): {thin_cols}")
bad_doors = [d["name"] for d in META["doors"] if d.get("col_thick", 0.0) < 0.22]
if bad_doors:
    raise RuntimeError(f"v4.0 FAIL: doors missing col_thick>=0.22: {bad_doors}")
assert len(META["lights_warm"]) <= 7, f"lights_warm > 7: {len(META['lights_warm'])}"
assert len(META["solid_props"]) >= 25, f"solid_props < 25: {len(META['solid_props'])}"

with open(OUT_META, "w", encoding="utf-8") as f:
    json.dump(META, f, ensure_ascii=False, indent=2)

sky_tris = sum(v for k, v in batch_tris.items() if k.startswith("Env_Sky_"))
print(f"v4.1 SUCCESS: {OUT_GLB} ({OUT_GLB.stat().st_size // 1024} KB)")
print(f"Total triangles: {total_tris}, Mesh batches: {mesh_count}, Objects: {len(col_main.objects)}, Eave glow segments: {len(EAVE_SOURCES)}")
print(f"Props_DetailStone tris: {batch_tris.get('Props_DetailStone', 0)}, Town_Persimmons tris: {batch_tris.get('Town_Persimmons', 0)}, Env_Sky_* tris: {sky_tris}")
print(f"WalkDecks: {len(META['walk_decks'])}, Colliders: {len(META['colliders'])}, SolidProps: {len(META['solid_props'])}, Doors: {len(META['doors'])}, Interactables: {len(META['interactables'])}, Zones: {len(META['zones'])}, Lanterns: {len(META['lantern_points'])}, Lights: {len(META['lights_warm'])}")
