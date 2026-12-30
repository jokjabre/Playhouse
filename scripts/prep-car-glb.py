#!/usr/bin/env python3
"""Generic preprocessor for external car .glb files (Sketchfab, Quaternius, Kenney, Blender).

Flattens scene-graph transforms, strips baked wheels/brakes, interiors, and optional
cop gear/plates, auto-aligns nose (+Z forward, +Y up, Y=0 ground) and wheelbase to
Playhouse's shared CarMeshBuilder envelope, tags UV2.x material IDs (CarMaterials.MAT_*),
applies top-down/side-door livery UVs, and emits a clean, texture-free single-primitive .glb.

Usage:
  python3 scripts/prep-car-glb.py --inspect input.glb
  python3 scripts/prep-car-glb.py input.glb tv-godot/assets/models/<id>.glb
  python3 scripts/prep-car-glb.py input.glb out.glb --forward -z --mat-map "Wing=ACCENT"
"""

import argparse
import io
import json
import math
import struct
import warnings
from collections import defaultdict
from pathlib import Path

try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

MAT_PAINT = 0.0
MAT_ACCENT = 1.0
MAT_DARK_TRIM = 2.0
MAT_CHROME = 3.0
MAT_GLASS = 4.0
MAT_HEADLIGHT = 5.0
MAT_TAILLIGHT = 6.0

MAT_NAME_TO_ID = {
    "PAINT": MAT_PAINT,
    "ACCENT": MAT_ACCENT,
    "DARK_TRIM": MAT_DARK_TRIM,
    "TRIM": MAT_DARK_TRIM,
    "CHROME": MAT_CHROME,
    "GLASS": MAT_GLASS,
    "HEADLIGHT": MAT_HEADLIGHT,
    "TAILLIGHT": MAT_TAILLIGHT,
}

MAT_ID_TO_NAME = {
    MAT_PAINT: "PAINT",
    MAT_ACCENT: "ACCENT",
    MAT_DARK_TRIM: "DARK_TRIM",
    MAT_CHROME: "CHROME",
    MAT_GLASS: "GLASS",
    MAT_HEADLIGHT: "HEADLIGHT",
    MAT_TAILLIGHT: "TAILLIGHT",
}

# Playhouse CarMeshBuilder shared axle anchors (meters, +Z forward, +Y up).
WHEEL_FRONT_Z = 0.41
WHEEL_REAR_Z = -0.40
WHEELBASE_M = WHEEL_FRONT_Z - WHEEL_REAR_Z
BASE_WHEEL_RADIUS_M = 0.165

# Keywords checked in priority order so "Steering_Wheel" and "Brakelights" are never treated as wheels.
WHEEL_KEYWORDS = (
    "wheel", "tire", "tyre", "rim", "hubcap", "caliper", "brake_disc", "brakedisc", "rotor", "disc", "disk",
)
INTERIOR_KEYWORDS = (
    "interior", "seat", "steering", "dashboard", "dash_", "cockpit", "engine", "cabin_in", "pedal",
    "suspension", "_inner",
)
COP_GEAR_KEYWORDS = (
    "lightbar", "copstuff", "bullbar", "numberplate", "badges", "badge_", "pushbar", "siren",
    "coplight", "antenna",
)
GLASS_KEYWORDS = ("glass", "window", "windshield", "windscreen", "canopy", "visor", "glaze")
HEADLIGHT_KEYWORDS = ("headlight", "head_light", "headlamp", "frontlight", "front_light", "drl")
TAILLIGHT_KEYWORDS = (
    "taillight", "tail_light", "taillamp", "brakelight", "brake_light", "rearlight", "rear_light", "reverse",
)
CHROME_KEYWORDS = ("chrome", "mirror_glass", "exhaust", "polished", "metal_bright")
ACCENT_KEYWORDS = ("accent", "stripe", "livery", "decal")
TRIM_KEYWORDS = (
    "trim", "carbon", "grille", "grill", "plastic", "rubber", "underbody", "diffuser", "bottom",
    "wiper", "frame", "splitter", "bumper_low", "vent", "chassis_low", "black_matte", "dark", "spoiler",
)
PAINT_KEYWORDS = (
    "paint", "body", "exterior", "carpaint", "car_paint", "shell", "hood", "door", "fender",
    "trunkdoor", "bumper_front", "bumper_rear",
)


def clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def normalize3(v):
    ln = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if ln < 1e-8:
        return (0.0, 1.0, 0.0)
    return (v[0] / ln, v[1] / ln, v[2] / ln)


# ---------------------------------------------------------------------------
# Minimal 4x4 matrix math (row-major internally)
# ---------------------------------------------------------------------------

def mat4_identity():
    return [
        [1.0, 0.0, 0.0, 0.0],
        [0.0, 1.0, 0.0, 0.0],
        [0.0, 0.0, 1.0, 0.0],
        [0.0, 0.0, 0.0, 1.0],
    ]


def mat4_mul(a, b):
    return [
        [sum(a[r][k] * b[k][c] for k in range(4)) for c in range(4)]
        for r in range(4)
    ]


def mat4_from_col_major(arr):
    return [
        [arr[0], arr[4], arr[8], arr[12]],
        [arr[1], arr[5], arr[9], arr[13]],
        [arr[2], arr[6], arr[10], arr[14]],
        [arr[3], arr[7], arr[11], arr[15]],
    ]


def mat4_from_trs(t, q, s):
    qx, qy, qz, qw = q
    xx, yy, zz = qx * qx, qy * qy, qz * qz
    xy, xz, yz = qx * qy, qx * qz, qy * qz
    wx, wy, wz = qw * qx, qw * qy, qw * qz
    sx, sy, sz = s
    return [
        [(1.0 - 2.0 * (yy + zz)) * sx, (2.0 * (xy - wz)) * sy, (2.0 * (xz + wy)) * sz, t[0]],
        [(2.0 * (xy + wz)) * sx, (1.0 - 2.0 * (xx + zz)) * sy, (2.0 * (yz - wx)) * sz, t[1]],
        [(2.0 * (xz - wy)) * sx, (2.0 * (yz + wx)) * sy, (1.0 - 2.0 * (xx + yy)) * sz, t[2]],
        [0.0, 0.0, 0.0, 1.0],
    ]


def mat4_node_local(node):
    if "matrix" in node:
        return mat4_from_col_major(node["matrix"])
    return mat4_from_trs(
        node.get("translation", [0.0, 0.0, 0.0]),
        node.get("rotation", [0.0, 0.0, 0.0, 1.0]),
        node.get("scale", [1.0, 1.0, 1.0]),
    )


def mat3_det(m):
    return (
        m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
        - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
        + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
    )


def mat3_inv_transpose(m):
    det = mat3_det(m)
    if abs(det) < 1e-12:
        return [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
    inv_det = 1.0 / det
    return [
        [
            (m[1][1] * m[2][2] - m[1][2] * m[2][1]) * inv_det,
            -(m[1][0] * m[2][2] - m[1][2] * m[2][0]) * inv_det,
            (m[1][0] * m[2][1] - m[1][1] * m[2][0]) * inv_det,
        ],
        [
            -(m[0][1] * m[2][2] - m[0][2] * m[2][1]) * inv_det,
            (m[0][0] * m[2][2] - m[0][2] * m[2][0]) * inv_det,
            -(m[0][0] * m[2][1] - m[0][1] * m[2][0]) * inv_det,
        ],
        [
            (m[0][1] * m[1][2] - m[0][2] * m[1][1]) * inv_det,
            -(m[0][0] * m[1][2] - m[0][2] * m[1][0]) * inv_det,
            (m[0][0] * m[1][1] - m[0][1] * m[1][0]) * inv_det,
        ],
    ]


def xform_pos(m, p):
    return (
        m[0][0] * p[0] + m[0][1] * p[1] + m[0][2] * p[2] + m[0][3],
        m[1][0] * p[0] + m[1][1] * p[1] + m[1][2] * p[2] + m[1][3],
        m[2][0] * p[0] + m[2][1] * p[1] + m[2][2] * p[2] + m[2][3],
    )


def xform_norm(nrm_m, n):
    return normalize3((
        nrm_m[0][0] * n[0] + nrm_m[0][1] * n[1] + nrm_m[0][2] * n[2],
        nrm_m[1][0] * n[0] + nrm_m[1][1] * n[1] + nrm_m[1][2] * n[2],
        nrm_m[2][0] * n[0] + nrm_m[2][1] * n[1] + nrm_m[2][2] * n[2],
    ))


def rot_y_pos(p, yaw_rad):
    c, s = math.cos(yaw_rad), math.sin(yaw_rad)
    return (c * p[0] + s * p[2], p[1], -s * p[0] + c * p[2])


def rot_y_norm(n, yaw_rad):
    c, s = math.cos(yaw_rad), math.sin(yaw_rad)
    return normalize3((c * n[0] + s * n[2], n[1], -s * n[0] + c * n[2]))


# ---------------------------------------------------------------------------
# glTF / GLB reading
# ---------------------------------------------------------------------------

def read_glb(path: Path):
    with path.open("rb") as f:
        magic, ver, _length = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF" or ver != 2:
            raise ValueError(f"Expected glTF 2.0 binary at {path}")
        c0_len, c0_type = struct.unpack("<I4s", f.read(8))
        if c0_type != b"JSON":
            raise ValueError("Missing JSON chunk")
        gltf = json.loads(f.read(c0_len).decode("utf-8"))
        bin_data = b""
        hdr = f.read(8)
        if len(hdr) == 8:
            c1_len, c1_type = struct.unpack("<I4s", hdr)
            if c1_type == b"BIN\x00":
                bin_data = f.read(c1_len)
    return gltf, bin_data


def read_accessor(gltf, bin_data, idx: int):
    acc = gltf["accessors"][idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    ctype = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}[acc["componentType"]]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    stride = bv.get("byteStride") or (struct.calcsize("<" + ctype) * ncomp)
    out = []
    for i in range(acc["count"]):
        val = struct.unpack_from("<" + ctype * ncomp, bin_data, off + i * stride)
        out.append(val[0] if ncomp == 1 else val)
    return out


def load_material_image(gltf, bin_data, mat_idx):
    if not HAS_PIL or mat_idx is None:
        return None
    mats = gltf.get("materials", [])
    if mat_idx >= len(mats):
        return None
    pbr = mats[mat_idx].get("pbrMetallicRoughness") or {}
    bct = pbr.get("baseColorTexture")
    if not bct:
        return None
    tex = gltf["textures"][bct["index"]]
    img_info = gltf["images"][tex["source"]]
    if "bufferView" not in img_info:
        return None
    bv = gltf["bufferViews"][img_info["bufferView"]]
    off = bv.get("byteOffset", 0)
    raw = bin_data[off : off + bv["byteLength"]]
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            return Image.open(io.BytesIO(raw)).convert("RGBA").convert("RGB")
    except Exception:
        return None


def sample_rgb(img, uv):
    if img is None:
        return (0.5, 0.5, 0.5)
    w, h = img.size
    u = uv[0] - math.floor(uv[0])
    v = uv[1] - math.floor(uv[1])
    px = int(clamp(u * (w - 1), 0, w - 1))
    py = int(clamp(v * (h - 1), 0, h - 1))
    r, g, b = img.getpixel((px, py))
    return (r / 255.0, g / 255.0, b / 255.0)


# ---------------------------------------------------------------------------
# Classification helpers
# ---------------------------------------------------------------------------

def matches_any(text: str, keywords) -> bool:
    low = (text or "").lower()
    return any(k in low for k in keywords)


def calc_bounds(points):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    zs = [p[2] for p in points]
    return (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))


def merge_bounds(b1, b2):
    return (
        min(b1[0], b2[0]), max(b1[1], b2[1]),
        min(b1[2], b2[2]), max(b1[3], b2[3]),
        min(b1[4], b2[4]), max(b1[5], b2[5]),
    )


def parse_mat_overrides(specs):
    overrides = []
    for raw in specs or []:
        if "=" not in raw:
            raise ValueError(f"Invalid --mat-map '{raw}' (expected SUBSTR=MAT_NAME|SKIP)")
        substr, target = raw.split("=", 1)
        target_u = target.strip().upper()
        if target_u != "SKIP" and target_u not in MAT_NAME_TO_ID:
            raise ValueError(f"Unknown material target '{target_u}' in --mat-map '{raw}'")
        overrides.append((substr.strip().lower(), "SKIP" if target_u == "SKIP" else MAT_NAME_TO_ID[target_u]))
    return overrides


def classify_semantic_and_material(node_name: str, mat_name: str, mat_def: dict, overrides):
    combined = f"{node_name} {mat_name}".lower()
    mat_low = (mat_name or "").lower()
    node_low = (node_name or "").lower()

    # 1. Explicit user overrides always win.
    for substr, mapped in overrides:
        if substr in combined:
            return mapped, "override"

    # 2. Material alpha / explicit emissive checks.
    if mat_def.get("alphaMode") == "BLEND":
        # Check if transparent glass covers a taillight/headlight vs cabin window.
        if matches_any(node_low, TAILLIGHT_KEYWORDS):
            return MAT_TAILLIGHT, "alpha+taillight"
        if matches_any(node_low, HEADLIGHT_KEYWORDS):
            return MAT_HEADLIGHT, "alpha+headlight"
        return MAT_GLASS, "alpha"

    em = mat_def.get("emissiveFactor") or [0.0, 0.0, 0.0]
    if max(em) > 0.35:
        if em[0] > em[1] * 1.3 and em[0] > em[2] * 1.3:
            return MAT_TAILLIGHT, "emissive"
        return MAT_HEADLIGHT, "emissive"

    # 3. Node/mesh semantic names take priority over generic shared material names.
    if matches_any(node_low, TAILLIGHT_KEYWORDS):
        return MAT_TAILLIGHT, "node-name"
    if matches_any(node_low, HEADLIGHT_KEYWORDS):
        return MAT_HEADLIGHT, "node-name"
    if matches_any(node_low, GLASS_KEYWORDS):
        return MAT_GLASS, "node-name"
    if matches_any(node_low, CHROME_KEYWORDS):
        return MAT_CHROME, "node-name"
    if matches_any(node_low, TRIM_KEYWORDS) or matches_any(mat_low, TRIM_KEYWORDS):
        return MAT_DARK_TRIM, "name"
    if matches_any(node_low, ACCENT_KEYWORDS) or matches_any(mat_low, ACCENT_KEYWORDS):
        return MAT_ACCENT, "name"
    if matches_any(mat_low, GLASS_KEYWORDS):
        return MAT_GLASS, "mat-name"
    if matches_any(mat_low, CHROME_KEYWORDS):
        return MAT_CHROME, "mat-name"
    if matches_any(node_low, PAINT_KEYWORDS) or matches_any(mat_low, PAINT_KEYWORDS):
        return MAT_PAINT, "name"

    # 4. Solid untagged PBR materials (no baseColorTexture).
    pbr = mat_def.get("pbrMetallicRoughness") or {}
    if "baseColorTexture" not in pbr:
        base_f = pbr.get("baseColorFactor") or [0.5, 0.5, 0.5, 1.0]
        if max(base_f[:3]) < 0.12:
            return MAT_DARK_TRIM, "solid-dark"
        if min(base_f[:3]) > 0.55:
            return MAT_CHROME, "solid-bright"

    return None, "auto"


def is_in_wheel_well(ib, car_bounds) -> bool:
    car_cx = 0.5 * (car_bounds[0] + car_bounds[1])
    car_cz = 0.5 * (car_bounds[4] + car_bounds[5])
    span_x = max(1e-6, car_bounds[1] - car_bounds[0])
    span_y = max(1e-6, car_bounds[3] - car_bounds[2])
    span_z = max(1e-6, car_bounds[5] - car_bounds[4])
    long_axis = "x" if span_x > span_z else "z"
    long_len = span_x if long_axis == "x" else span_z
    half_w = 0.5 * (span_z if long_axis == "x" else span_x)

    min_y_rel = (ib[2] - car_bounds[2]) / span_y
    max_y_rel = (ib[3] - car_bounds[2]) / span_y
    if long_axis == "z":
        lat_lo, lat_hi = ib[0] - car_cx, ib[1] - car_cx
        lng_lo, lng_hi = ib[4] - car_cz, ib[5] - car_cz
    else:
        lat_lo, lat_hi = ib[4] - car_cz, ib[5] - car_cz
        lng_lo, lng_hi = ib[0] - car_cx, ib[1] - car_cx

    lng_center_rel = abs(0.5 * (lng_lo + lng_hi)) / long_len
    lng_span_rel = (lng_hi - lng_lo) / long_len
    one_side = (lat_lo * lat_hi) > 0.0
    outer_side = max(abs(lat_lo), abs(lat_hi)) >= 0.52 * half_w
    in_wheel_band = 0.16 <= lng_center_rel <= 0.44 and lng_span_rel <= 0.25
    near_ground = min_y_rel <= 0.14 and max_y_rel <= 0.62
    return one_side and outer_side and in_wheel_band and near_ground


# ---------------------------------------------------------------------------
# Scene-graph collection & 2-pass wheel stripping
# ---------------------------------------------------------------------------

def collect_scene_primitives(gltf, bin_data, args, mat_overrides):
    mats = gltf.get("materials", [])
    meshes = gltf.get("meshes", [])
    nodes = gltf.get("nodes", [])
    scenes = gltf.get("scenes", [])
    root_indices = scenes[gltf.get("scene", 0)].get("nodes", []) if scenes else list(range(len(nodes)))

    img_cache = {}
    prims = []
    skipped_log = []
    wheel_aabbs = []

    def get_img(mat_idx):
        if mat_idx not in img_cache:
            img_cache[mat_idx] = load_material_image(gltf, bin_data, mat_idx)
        return img_cache[mat_idx]

    def walk(node_idx, parent_m, ancestors):
        node = nodes[node_idx]
        nname = node.get("name", f"node_{node_idx}")
        world_m = mat4_mul(parent_m, mat4_node_local(node))
        chain = f"{ancestors}/{nname}" if ancestors else nname

        if any(s.lower() in nname.lower() for s in (args.skip_node or [])):
            skipped_log.append((chain, "skip-node"))
            return

        if "mesh" in node:
            mesh = meshes[node["mesh"]]
            mname = mesh.get("name", f"mesh_{node['mesh']}")
            det = mat3_det(world_m)
            nrm_m = mat3_inv_transpose(world_m)
            flip_winding = det < 0.0

            for prim in mesh.get("primitives", []):
                if prim.get("mode", 4) != 4:
                    continue
                attrs = prim["attributes"]
                if "POSITION" not in attrs:
                    continue
                mat_idx = prim.get("material")
                mat_def = mats[mat_idx] if (mat_idx is not None and mat_idx < len(mats)) else {}
                mat_name = mat_def.get("name", f"mat_{mat_idx}")

                mapped_id, map_reason = classify_semantic_and_material(
                    f"{nname} {mname}", mat_name, mat_def, mat_overrides
                )
                if mapped_id == "SKIP":
                    skipped_log.append((f"{chain}:{mname}[{mat_name}]", "mat-map=SKIP"))
                    continue

                raw_pos = read_accessor(gltf, bin_data, attrs["POSITION"])
                raw_nrm = read_accessor(gltf, bin_data, attrs["NORMAL"]) if "NORMAL" in attrs else None
                raw_uv = read_accessor(gltf, bin_data, attrs["TEXCOORD_0"]) if "TEXCOORD_0" in attrs else None
                raw_idx = read_accessor(gltf, bin_data, prim["indices"]) if "indices" in prim else list(range(len(raw_pos)))

                w_pos = [xform_pos(world_m, p) for p in raw_pos]
                w_nrm = [xform_norm(nrm_m, n) for n in raw_nrm] if raw_nrm else None
                tris = []
                for k in range(0, len(raw_idx) - 2, 3):
                    a, b, c = raw_idx[k], raw_idx[k + 1], raw_idx[k + 2]
                    tris.append((a, c, b) if flip_winding else (a, b, c))
                if not tris:
                    continue

                if w_nrm is None:
                    w_nrm = [(0.0, 1.0, 0.0)] * len(w_pos)
                    for a, b, c in tris:
                        p0, p1, p2 = w_pos[a], w_pos[b], w_pos[c]
                        fn = normalize3((
                            (p1[1] - p0[1]) * (p2[2] - p0[2]) - (p1[2] - p0[2]) * (p2[1] - p0[1]),
                            (p1[2] - p0[2]) * (p2[0] - p0[0]) - (p1[0] - p0[0]) * (p2[2] - p0[2]),
                            (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]),
                        ))
                        w_nrm[a] = w_nrm[b] = w_nrm[c] = fn

                uvs = raw_uv if raw_uv else [(0.5, 0.5)] * len(w_pos)
                bounds = calc_bounds(w_pos)
                label = f"{nname} {mname} {mat_name}"
                is_light = matches_any(f"{nname} {mname}", TAILLIGHT_KEYWORDS) or matches_any(
                    f"{nname} {mname}", HEADLIGHT_KEYWORDS
                )

                # Priority: interior/cop-gear BEFORE wheel-name so Steering_Wheel & Brakelights are handled cleanly.
                if not args.keep_interior and matches_any(label, INTERIOR_KEYWORDS):
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "interior-name"))
                    continue
                if not args.keep_cop_gear and matches_any(label, COP_GEAR_KEYWORDS):
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "cop-gear"))
                    continue
                if not args.keep_wheels and not is_light and matches_any(label, WHEEL_KEYWORDS):
                    wheel_aabbs.append(bounds)
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "wheel-name"))
                    continue

                pbr = mat_def.get("pbrMetallicRoughness") or {}
                prims.append({
                    "node_name": nname,
                    "mesh_name": mname,
                    "mat_idx": mat_idx,
                    "mat_name": mat_name,
                    "mat_id": mapped_id,
                    "map_reason": map_reason,
                    "has_tex": "baseColorTexture" in pbr,
                    "pos": w_pos,
                    "nrm": w_nrm,
                    "uv": uvs,
                    "tris": tris,
                    "bounds": bounds,
                    "img": get_img(mat_idx),
                })

        for ch in node.get("children", []):
            walk(ch, world_m, chain)

    for ri in root_indices:
        walk(ri, mat4_identity(), "")
    return prims, wheel_aabbs, skipped_log


def _split_prim_islands(prim, tol: float):
    verts = prim["pos"]
    tris = prim["tris"]
    pos_to_id = {}
    vmap = []
    for v in verts:
        key = (round(v[0] / tol), round(v[1] / tol), round(v[2] / tol))
        vid = pos_to_id.get(key)
        if vid is None:
            vid = len(pos_to_id)
            pos_to_id[key] = vid
        vmap.append(vid)

    parent = list(range(len(pos_to_id)))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb

    for a, b, c in tris:
        union(vmap[a], vmap[b])
        union(vmap[b], vmap[c])

    islands = defaultdict(list)
    for t in tris:
        islands[find(vmap[t[0]])].append(t)
    return list(islands.values())


def strip_wheels_geometric(prims, car_bounds, existing_wheel_aabbs):
    if len(existing_wheel_aabbs) >= 4:
        return prims, existing_wheel_aabbs, 0, 0

    found_aabbs = list(existing_wheel_aabbs)
    dropped_prims = 0
    dropped_tris = 0
    kept_prims = []

    # Pass 2A: strip entire primitives residing inside the 4 corner wheel wells.
    for prim in prims:
        if prim["mat_id"] != MAT_GLASS and is_in_wheel_well(prim["bounds"], car_bounds):
            found_aabbs.append(prim["bounds"])
            dropped_prims += 1
            dropped_tris += len(prim["tris"])
        else:
            kept_prims.append(prim)

    if len(found_aabbs) >= 4:
        return kept_prims, found_aabbs, dropped_prims, dropped_tris

    # Pass 2B: split merged multi-island body primitives (e.g. Sketchfab materialmerger).
    span_x = max(1e-6, car_bounds[1] - car_bounds[0])
    span_z = max(1e-6, car_bounds[5] - car_bounds[4])
    tol = max(1e-4, max(span_x, span_z) * 0.0001)
    dropped_islands = 0

    for prim in kept_prims:
        if prim["mat_id"] == MAT_GLASS or len(prim["tris"]) < 200:
            continue
        verts = prim["pos"]
        islands = _split_prim_islands(prim, tol)
        if len(islands) < 4:
            continue

        remaining = []
        for itris in islands:
            ib = calc_bounds([verts[vi] for t in itris for vi in t])
            if is_in_wheel_well(ib, car_bounds):
                found_aabbs.append(ib)
                dropped_islands += 1
                dropped_tris += len(itris)
            else:
                remaining.extend(itris)

        prim["tris"] = remaining
        if remaining:
            prim["bounds"] = calc_bounds([verts[vi] for t in remaining for vi in t])

    kept_prims = [p for p in kept_prims if p["tris"]]
    return kept_prims, found_aabbs, dropped_prims + dropped_islands, dropped_tris


def strip_roof_antennas(prims, body_bounds):
    span_x = max(1e-6, body_bounds[1] - body_bounds[0])
    span_y = max(1e-6, body_bounds[3] - body_bounds[2])
    span_z = max(1e-6, body_bounds[5] - body_bounds[4])
    long_axis = "x" if span_x > span_z else "z"
    car_w = min(span_x, span_z)
    car_len = max(span_x, span_z)
    tol = max(1e-4, max(span_x, span_z) * 0.0002)
    min_top_y = body_bounds[2] + 0.72 * span_y
    min_base_y = body_bounds[2] + 0.55 * span_y

    dropped_islands = 0
    dropped_tris = 0
    kept_prims = []

    for prim in prims:
        if prim["bounds"][3] <= min_top_y or matches_any(f"{prim['node_name']} {prim['mesh_name']}", ("spoiler", "wing")):
            kept_prims.append(prim)
            continue
        verts = prim["pos"]
        islands = _split_prim_islands(prim, tol)
        remaining = []
        for itris in islands:
            ib = calc_bounds([verts[vi] for t in itris for vi in t])
            lat_w = (ib[5] - ib[4]) if long_axis == "x" else (ib[1] - ib[0])
            lng_l = (ib[1] - ib[0]) if long_axis == "x" else (ib[5] - ib[4])
            ib_h = ib[3] - ib[2]
            is_antenna = (
                len(itris) <= 300
                and lat_w < 0.08 * car_w
                and lng_l < 0.14 * car_len
                and ib_h > 0.10 * span_y
                and ib_h > 2.2 * lat_w
                and ib_h > 1.2 * max(lat_w, lng_l)
                and ib[2] > min_base_y
            )
            if is_antenna:
                dropped_islands += 1
                dropped_tris += len(itris)
            else:
                remaining.extend(itris)

        prim["tris"] = remaining
        if remaining:
            prim["bounds"] = calc_bounds([verts[vi] for t in remaining for vi in t])
            kept_prims.append(prim)

    return kept_prims, dropped_islands, dropped_tris


# ---------------------------------------------------------------------------
# Alignment, per-triangle classification & output
# ---------------------------------------------------------------------------

def compute_yaw_for_forward(prims, body_bounds, forward_arg: str) -> float:
    if forward_arg == "+z":
        return 0.0
    if forward_arg == "-z":
        return math.pi
    if forward_arg == "+x":
        return -math.pi * 0.5
    if forward_arg == "-x":
        return math.pi * 0.5

    span_x = body_bounds[1] - body_bounds[0]
    span_z = body_bounds[5] - body_bounds[4]
    yaw_base = -math.pi * 0.5 if span_x > span_z else 0.0

    z_vals = []
    for prim in prims:
        for t in prim["tris"]:
            for vi in t:
                z_vals.append(rot_y_pos(prim["pos"][vi], yaw_base)[2])
    z_min, z_max = min(z_vals), max(z_vals)
    z_len = max(1e-6, z_max - z_min)
    pos_ys, neg_ys = [], []

    for prim in prims:
        for t in prim["tris"]:
            for vi in t:
                if rot_y_norm(prim["nrm"][vi], yaw_base)[1] <= 0.35:
                    continue
                p = rot_y_pos(prim["pos"][vi], yaw_base)
                if p[2] > z_max - 0.22 * z_len:
                    pos_ys.append(p[1])
                elif p[2] < z_min + 0.22 * z_len:
                    neg_ys.append(p[1])

    avg_pos = sum(pos_ys) / len(pos_ys) if pos_ys else 0.0
    avg_neg = sum(neg_ys) / len(neg_ys) if neg_ys else 0.0
    return yaw_base + math.pi if avg_pos > avg_neg else yaw_base


def classify_body_tri(p0, p1, p2, uv_avg, img):
    cx = (p0[0] + p1[0] + p2[0]) / 3.0
    cy = (p0[1] + p1[1] + p2[1]) / 3.0
    cz = (p0[2] + p1[2] + p2[2]) / 3.0

    ax, ay, az = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    bx, by, bz = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
    fnx, fny, fnz = normalize3((ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx))

    r, g, b = sample_rgb(img, uv_avg)
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    if cz > 0.48 and fnz > 0.20 and abs(cx) > 0.14 and 0.14 <= cy <= 0.32 and lum > 0.52:
        return MAT_HEADLIGHT
    if cz < -0.52 and fnz < -0.15 and 0.18 <= cy <= 0.34 and abs(cx) > 0.16 and r > 0.22 and r > g * 1.18:
        return MAT_TAILLIGHT
    if fny < -0.55 or cy < 0.09:
        return MAT_DARK_TRIM
    if cz > 0.58 and abs(cx) < 0.17 and cy < 0.22:
        return MAT_DARK_TRIM
    if cz < -0.58 and cy < 0.18:
        return MAT_DARK_TRIM
    if abs(cx) > 0.22 and cy < 0.20:
        for wz in (WHEEL_FRONT_Z, WHEEL_REAR_Z):
            if abs(cz - wz) < 0.17:
                wx = 0.285 if cx > 0.0 else -0.285
                if fnx * (wx - cx) + fny * (0.145 - cy) + fnz * (wz - cz) > 0.0:
                    return MAT_DARK_TRIM
    return MAT_PAINT


def compute_car_uv(pos, norm):
    px, py, pz = pos
    nx = norm[0]
    v_uv = clamp((0.70 - pz) / 1.40, 0.0, 1.0)
    if abs(nx) > 0.72:
        y_frac = clamp((py - 0.13) / 0.50, 0.0, 1.0)
        u_uv = lerp(0.02, 0.16, y_frac) if px < 0.0 else lerp(0.98, 0.84, y_frac)
    else:
        u_uv = clamp((px + 0.36) / 0.72, 0.02, 0.98)
    return (u_uv, v_uv)


def write_glb(out_path: Path, positions, normals, uv0s, uv1s, colors, indices):
    def pack_floats(lst, width):
        buf = bytearray()
        fmt = f"<{width}f"
        for item in lst:
            buf += struct.pack(fmt, *item)
        return bytes(buf)

    bin_buf = bytearray()
    buffer_views = []

    def add_bv(raw_bytes: bytes, target: int):
        while len(bin_buf) % 4 != 0:
            bin_buf.append(0)
        off = len(bin_buf)
        bin_buf.extend(raw_bytes)
        idx = len(buffer_views)
        buffer_views.append({"buffer": 0, "byteOffset": off, "byteLength": len(raw_bytes), "target": target})
        return idx

    bv_pos = add_bv(pack_floats(positions, 3), 34962)
    bv_nrm = add_bv(pack_floats(normals, 3), 34962)
    bv_uv0 = add_bv(pack_floats(uv0s, 2), 34962)
    bv_uv1 = add_bv(pack_floats(uv1s, 2), 34962)
    bv_col = add_bv(pack_floats(colors, 4), 34962)
    bv_idx = add_bv(struct.pack(f"<{len(indices)}I", *indices), 34963)
    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)

    mn = [min(p[i] for p in positions) for i in range(3)]
    mx = [max(p[i] for p in positions) for i in range(3)]
    vc = len(positions)
    gltf = {
        "asset": {"version": "2.0", "generator": "Playhouse prep-car-glb.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": out_path.stem, "mesh": 0}],
        "meshes": [{
            "name": out_path.stem,
            "primitives": [{
                "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "TEXCOORD_1": 3, "COLOR_0": 4},
                "indices": 5,
                "mode": 4,
            }],
        }],
        "buffers": [{"byteLength": len(bin_buf)}],
        "bufferViews": buffer_views,
        "accessors": [
            {"bufferView": bv_pos, "componentType": 5126, "count": vc, "type": "VEC3", "min": mn, "max": mx},
            {"bufferView": bv_nrm, "componentType": 5126, "count": vc, "type": "VEC3"},
            {"bufferView": bv_uv0, "componentType": 5126, "count": vc, "type": "VEC2"},
            {"bufferView": bv_uv1, "componentType": 5126, "count": vc, "type": "VEC2"},
            {"bufferView": bv_col, "componentType": 5126, "count": vc, "type": "VEC4"},
            {"bufferView": bv_idx, "componentType": 5125, "count": len(indices), "type": "SCALAR"},
        ],
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_buf)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total_len))
        f.write(struct.pack("<I4s", len(json_bytes), b"JSON"))
        f.write(json_bytes)
        f.write(struct.pack("<I4s", len(bin_buf), b"BIN\x00"))
        f.write(bin_buf)
    return total_len


def main():
    ap = argparse.ArgumentParser(description="Generic car .glb preprocessor for Playhouse")
    ap.add_argument("input", type=Path, help="Input .glb path")
    ap.add_argument("output", type=Path, nargs="?", help="Output .glb path (omit with --inspect)")
    ap.add_argument("--inspect", action="store_true", help="Print diagnostics only; write no file")
    ap.add_argument("--forward", choices=["auto", "+z", "-z", "+x", "-x"], default="auto")
    ap.add_argument("--target-length", type=float, default=1.38, help="Fallback length (m) if no wheels found")
    ap.add_argument("--y-lift", type=float, default=0.032, help="Body lift above y=0 (m)")
    ap.add_argument("--keep-wheels", action="store_true", help="Do not strip wheel/brake geometry")
    ap.add_argument("--keep-interior", action="store_true", help="Do not strip interior/inner geometry")
    ap.add_argument("--keep-cop-gear", action="store_true", help="Keep lightbars, bullbars, plates & badges")
    ap.add_argument("--keep-antennas", action="store_true", help="Do not strip thin roof whip antennas")
    ap.add_argument("--mat-map", action="append", default=[], help="Material override: SUBSTR=MAT_NAME|SKIP")
    ap.add_argument("--skip-node", action="append", default=[], help="Skip nodes matching substring")
    args = ap.parse_args()

    if not args.inspect and args.output is None:
        ap.error("output path is required unless --inspect is specified")

    mat_overrides = parse_mat_overrides(args.mat_map)
    gltf, bin_data = read_glb(args.input)
    prims, wheel_aabbs, skipped_log = collect_scene_primitives(gltf, bin_data, args, mat_overrides)
    if not prims:
        raise RuntimeError("No car geometry remained after filtering.")

    combined_bounds = prims[0]["bounds"]
    for p in prims[1:]:
        combined_bounds = merge_bounds(combined_bounds, p["bounds"])

    dropped_geom = 0
    dropped_geom_tris = 0
    if not args.keep_wheels:
        prims, wheel_aabbs, dropped_geom, dropped_geom_tris = strip_wheels_geometric(
            prims, combined_bounds, wheel_aabbs
        )

    body_bounds = prims[0]["bounds"]
    for p in prims[1:]:
        body_bounds = merge_bounds(body_bounds, p["bounds"])

    dropped_antennas = 0
    dropped_antenna_tris = 0
    if not args.keep_antennas:
        prims, dropped_antennas, dropped_antenna_tris = strip_roof_antennas(prims, body_bounds)
        if not prims:
            raise RuntimeError("No car geometry remained after antenna filtering.")
        body_bounds = prims[0]["bounds"]
        for p in prims[1:]:
            body_bounds = merge_bounds(body_bounds, p["bounds"])

    yaw = compute_yaw_for_forward(prims, body_bounds, args.forward)

    def rot_aabb(b):
        return calc_bounds([
            rot_y_pos((x, y, z), yaw)
            for x in (b[0], b[1]) for y in (b[2], b[3]) for z in (b[4], b[5])
        ])

    rot_wheels = [rot_aabb(wb) for wb in wheel_aabbs]
    rot_body = rot_aabb(body_bounds)
    mid_z = 0.5 * (rot_body[4] + rot_body[5])
    front_w = [wb for wb in rot_wheels if 0.5 * (wb[4] + wb[5]) > mid_z]
    rear_w = [wb for wb in rot_wheels if 0.5 * (wb[4] + wb[5]) <= mid_z]

    all_for_x = rot_wheels if rot_wheels else [rot_body]
    cx_raw = 0.5 * (min(b[0] for b in all_for_x) + max(b[1] for b in all_for_x))
    ground_raw = min(b[2] for b in all_for_x)

    wheel_stats = None
    if front_w and rear_w:
        zf_raw = sum(0.5 * (b[4] + b[5]) for b in front_w) / len(front_w)
        zr_raw = sum(0.5 * (b[4] + b[5]) for b in rear_w) / len(rear_w)
        scale = WHEELBASE_M / max(1e-6, zf_raw - zr_raw)
        z_shift = WHEEL_FRONT_Z - zf_raw * scale
        f_rad = max(0.5 * (b[3] - b[2]) for b in front_w) * scale
        r_rad = max(0.5 * (b[3] - b[2]) for b in rear_w) * scale
        f_x = max(abs(0.5 * (b[0] + b[1]) - cx_raw) for b in front_w) * scale
        r_x = max(abs(0.5 * (b[0] + b[1]) - cx_raw) for b in rear_w) * scale
        wheel_stats = {
            "f_scale": f_rad / BASE_WHEEL_RADIUS_M,
            "r_scale": r_rad / BASE_WHEEL_RADIUS_M,
            "f_x": f_x,
            "r_x": r_x,
            "f_y": f_rad,
            "r_y": r_rad,
        }
    else:
        scale = args.target_length / max(1e-6, rot_body[5] - rot_body[4])
        z_shift = -0.5 * (rot_body[4] + rot_body[5]) * scale

    def align_pos(p):
        rp = rot_y_pos(p, yaw)
        return ((rp[0] - cx_raw) * scale, (rp[1] - ground_raw) * scale + args.y_lift, rp[2] * scale + z_shift)

    out_pos, out_nrm, out_uv0, out_uv1, out_col, out_idx = [], [], [], [], [], []
    mat_counts = defaultdict(int)

    for prim in prims:
        verts, norms, src_uvs, tris = prim["pos"], prim["nrm"], prim["uv"], prim["tris"]
        fixed_mid = prim["mat_id"]

        for i0, i1, i2 in tris:
            p0, p1, p2 = align_pos(verts[i0]), align_pos(verts[i1]), align_pos(verts[i2])
            n0, n1, n2 = rot_y_norm(norms[i0], yaw), rot_y_norm(norms[i1], yaw), rot_y_norm(norms[i2], yaw)
            if fixed_mid is not None:
                mid = fixed_mid
            elif prim["has_tex"]:
                uv_avg = (
                    (src_uvs[i0][0] + src_uvs[i1][0] + src_uvs[i2][0]) / 3.0,
                    (src_uvs[i0][1] + src_uvs[i1][1] + src_uvs[i2][1]) / 3.0,
                )
                mid = classify_body_tri(p0, p1, p2, uv_avg, prim["img"])
            else:
                mid = MAT_DARK_TRIM

            base = len(out_pos)
            for p, n in ((p0, n0), (p1, n1), (p2, n2)):
                out_pos.append(p)
                out_nrm.append(n)
                out_uv0.append(compute_car_uv(p, n))
                out_uv1.append((mid, 0.0))
                out_col.append((1.0, 1.0, 1.0, 1.0))
            out_idx.extend([base, base + 1, base + 2])
            mat_counts[mid] += 1

    out_bounds = calc_bounds(out_pos)
    print(f"Input: {args.input} (yaw={math.degrees(yaw):.0f} deg, scale={scale:.5f})")
    print(f"Auto-stripped: {len(skipped_log)} named part(s), {dropped_geom} wheel/brake prim/island(s) ({dropped_geom_tris} tris), {dropped_antennas} antenna island(s) ({dropped_antenna_tris} tris)")
    for label, reason in skipped_log:
        print(f"  - skipped [{reason}]: {label}")
    print(f"Primitives kept: {len(prims)}  Output: {len(out_idx)//3} tris, {len(out_pos)} verts")
    print(f"Bounds X: {out_bounds[0]:.3f}..{out_bounds[1]:.3f}  Y: {out_bounds[2]:.3f}..{out_bounds[3]:.3f}  Z: {out_bounds[4]:.3f}..{out_bounds[5]:.3f}")
    print("Triangles by MAT_* ID:")
    for mid in sorted(mat_counts.keys()):
        print(f"  {MAT_ID_TO_NAME.get(mid, str(mid)):10s} (UV2.x={int(mid)}): {mat_counts[mid]}")

    roof_ys = sorted(p[1] for p in out_pos if abs(p[0]) < 0.18 and -0.14 <= p[2] <= 0.02)
    anchor_y = round(roof_ys[int(len(roof_ys) * 0.95)] + 0.004, 3) if roof_ys else round(out_bounds[3] + 0.004, 3)
    chassis_id = args.output.stem if args.output else args.input.stem.lower().replace("_", "-")
    print("\nSuggested Godot config snippet:")
    print(f'  CHASSIS_LIGHTBAR_ANCHORS["{chassis_id}"] = Vector3(0.0, {anchor_y}, -0.06)')
    if wheel_stats:
        print(f'  if chassis_id == "{chassis_id}" and ws == "stock":')
        print(f'      return {{ "f_scale": {wheel_stats["f_scale"]:.2f}, "r_scale": {wheel_stats["r_scale"]:.2f}, '
              f'"f_x": {wheel_stats["f_x"]:.3f}, "r_x": {wheel_stats["r_x"]:.3f}, '
              f'"f_y": {wheel_stats["f_y"]:.3f}, "r_y": {wheel_stats["r_y"]:.3f}, '
              f'"body_y": 0.0, "body_pitch": 0.0 }}')

    if not args.inspect:
        total_len = write_glb(args.output, out_pos, out_nrm, out_uv0, out_uv1, out_col, out_idx)
        print(f"\nWrote {args.output} ({total_len / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
