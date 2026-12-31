#!/usr/bin/env python3
"""Generic preprocessor for external car .glb files (Sketchfab, Quaternius, Kenney, Blender).

Flattens scene-graph transforms, strips baked wheels/brakes, interiors, and optional
cop gear/plates, auto-aligns nose (+Z forward, +Y up, Y=0 ground) and wheelbase to
Playhouse's shared CarMeshBuilder envelope, tags UV2.x material IDs (CarMaterials.MAT_*),
applies top-down/side-door livery UVs, and emits a clean, texture-free single-primitive .glb.

Usage:
  python3 scripts/prep-car-glb.py --inspect input.glb
  python3 scripts/prep-car-glb.py --mode racer input.glb tv-godot/assets/models/<id>.glb
  python3 scripts/prep-car-glb.py --mode specialty --patch-rect x0,y0,x1,y1 input.glb out.glb
  python3 scripts/prep-car-glb.py input.glb out.glb --forward -z --mat-map "Wing=ACCENT"
"""

import argparse
import io
import json
import math
import struct
import warnings
from collections import defaultdict, deque
from pathlib import Path

try:
    from PIL import Image, ImageDraw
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
MAT_STROBE_LEFT = 7.0
MAT_STROBE_RIGHT = 8.0

MAT_NAME_TO_ID = {
    "PAINT": MAT_PAINT,
    "ACCENT": MAT_ACCENT,
    "DARK_TRIM": MAT_DARK_TRIM,
    "TRIM": MAT_DARK_TRIM,
    "CHROME": MAT_CHROME,
    "GLASS": MAT_GLASS,
    "HEADLIGHT": MAT_HEADLIGHT,
    "TAILLIGHT": MAT_TAILLIGHT,
    "STROBE_LEFT": MAT_STROBE_LEFT,
    "STROBE_RIGHT": MAT_STROBE_RIGHT,
}

MAT_ID_TO_NAME = {
    MAT_PAINT: "PAINT",
    MAT_ACCENT: "ACCENT",
    MAT_DARK_TRIM: "DARK_TRIM",
    MAT_CHROME: "CHROME",
    MAT_GLASS: "GLASS",
    MAT_HEADLIGHT: "HEADLIGHT",
    MAT_TAILLIGHT: "TAILLIGHT",
    MAT_STROBE_LEFT: "STROBE_LEFT",
    MAT_STROBE_RIGHT: "STROBE_RIGHT",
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


def get_material_image_source(gltf, mat_idx):
    if mat_idx is None:
        return None
    mats = gltf.get("materials", [])
    if mat_idx >= len(mats):
        return None
    pbr = mats[mat_idx].get("pbrMetallicRoughness") or {}
    bct = pbr.get("baseColorTexture")
    if not bct:
        return None
    tex = gltf["textures"][bct["index"]]
    return tex.get("source")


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
            rgba = Image.open(io.BytesIO(raw)).convert("RGBA")
            bg = Image.new("RGBA", rgba.size, (14, 16, 20, 255))
            return Image.alpha_composite(bg, rgba).convert("RGB")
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
            raise ValueError(f"Invalid --mat-map '{raw}' (expected SUBSTR=MAT_NAME|SKIP|STROBE_AUTO)")
        substr, target = raw.split("=", 1)
        target_u = target.strip().upper()
        if target_u not in ("SKIP", "STROBE_AUTO") and target_u not in MAT_NAME_TO_ID:
            raise ValueError(f"Unknown material target '{target_u}' in --mat-map '{raw}'")
        mapped = target_u if target_u in ("SKIP", "STROBE_AUTO") else MAT_NAME_TO_ID[target_u]
        overrides.append((substr.strip().lower(), mapped))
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
    wheel_prims = []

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

                is_named_cop = matches_any(label, COP_GEAR_KEYWORDS)
                pbr = mat_def.get("pbrMetallicRoughness") or {}
                base_factor = list(pbr.get("baseColorFactor") or [1.0, 1.0, 1.0, 1.0])
                prim_dict = {
                    "node_name": nname,
                    "mesh_name": mname,
                    "mat_idx": mat_idx,
                    "img_source": get_material_image_source(gltf, mat_idx),
                    "mat_name": mat_name,
                    "mat_id": mapped_id,
                    "map_reason": map_reason,
                    "has_tex": "baseColorTexture" in pbr,
                    "base_color_factor": base_factor,
                    "is_cop_hardware": is_named_cop,
                    "pos": w_pos,
                    "nrm": w_nrm,
                    "uv": uvs,
                    "tris": tris,
                    "bounds": bounds,
                    "img": get_img(mat_idx),
                }

                # Priority: interior/cop-gear BEFORE wheel-name so Steering_Wheel & Brakelights are handled cleanly.
                if not args.keep_interior and matches_any(label, INTERIOR_KEYWORDS):
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "interior-name"))
                    continue
                if args.strip_cop_gear and is_named_cop:
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "cop-gear"))
                    continue
                if not args.keep_wheels and not is_light and matches_any(label, WHEEL_KEYWORDS):
                    wheel_aabbs.append(bounds)
                    if "caliper" not in label.lower():
                        wheel_prims.append(prim_dict)
                    skipped_log.append((f"{chain}[{mat_name}] ({len(tris)} tris)", "wheel-name"))
                    continue

                prims.append(prim_dict)

        for ch in node.get("children", []):
            walk(ch, world_m, chain)

    for ri in root_indices:
        walk(ri, mat4_identity(), "")
    return prims, wheel_aabbs, wheel_prims, skipped_log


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


def strip_wheels_geometric(prims, car_bounds, existing_wheel_aabbs, existing_wheel_prims=None):
    found_prims = list(existing_wheel_prims or [])
    if len(existing_wheel_aabbs) >= 4:
        return prims, existing_wheel_aabbs, found_prims, 0, 0

    found_aabbs = list(existing_wheel_aabbs)
    dropped_prims = 0
    dropped_tris = 0
    kept_prims = []

    # Pass 2A: strip entire primitives residing inside the 4 corner wheel wells.
    for prim in prims:
        if prim["mat_id"] != MAT_GLASS and is_in_wheel_well(prim["bounds"], car_bounds):
            found_aabbs.append(prim["bounds"])
            lbl = f"{prim['node_name']} {prim['mesh_name']} {prim['mat_name']}".lower()
            if "caliper" not in lbl:
                found_prims.append(prim)
            dropped_prims += 1
            dropped_tris += len(prim["tris"])
        else:
            kept_prims.append(prim)

    if len(found_aabbs) >= 4:
        return kept_prims, found_aabbs, found_prims, dropped_prims, dropped_tris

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
        lbl = f"{prim['node_name']} {prim['mesh_name']} {prim['mat_name']}".lower()
        for itris in islands:
            ib = calc_bounds([verts[vi] for t in itris for vi in t])
            if is_in_wheel_well(ib, car_bounds):
                found_aabbs.append(ib)
                if "caliper" not in lbl:
                    iprim = dict(prim)
                    iprim["tris"] = itris
                    iprim["bounds"] = ib
                    found_prims.append(iprim)
                dropped_islands += 1
                dropped_tris += len(itris)
            else:
                remaining.extend(itris)

        prim["tris"] = remaining
        if remaining:
            prim["bounds"] = calc_bounds([verts[vi] for t in remaining for vi in t])

    kept_prims = [p for p in kept_prims if p["tris"]]
    return kept_prims, found_aabbs, found_prims, dropped_prims + dropped_islands, dropped_tris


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


def _is_roof_lightbar_geom(ib, tri_count: int, prim, rot_body) -> bool:
    if tri_count > 400:
        return False
    if matches_any(f"{prim['node_name']} {prim['mesh_name']}", ("spoiler", "wing")):
        return False
    span_x = max(1e-6, rot_body[1] - rot_body[0])
    span_y = max(1e-6, rot_body[3] - rot_body[2])
    span_z = max(1e-6, rot_body[5] - rot_body[4])
    body_cx = 0.5 * (rot_body[0] + rot_body[1])
    w = ib[1] - ib[0]
    h = ib[3] - ib[2]
    l = ib[5] - ib[4]
    cx = 0.5 * (ib[0] + ib[1])
    cz_rel = (0.5 * (ib[4] + ib[5]) - rot_body[4]) / span_z
    return (
        ib[2] >= rot_body[2] + 0.84 * span_y
        and ib[3] >= rot_body[3] - 0.04 * span_y
        and abs(cx - body_cx) <= 0.08 * span_x
        and 0.25 * span_x <= w <= 0.82 * span_x
        and l <= 0.20 * span_z
        and h <= 0.16 * span_y
        and 0.30 <= cz_rel <= 0.72
    )


def _is_front_pushbar_geom(ib, tri_count: int, rot_body) -> bool:
    if tri_count > 400:
        return False
    span_x = max(1e-6, rot_body[1] - rot_body[0])
    span_y = max(1e-6, rot_body[3] - rot_body[2])
    span_z = max(1e-6, rot_body[5] - rot_body[4])
    body_cx = 0.5 * (rot_body[0] + rot_body[1])
    w = ib[1] - ib[0]
    l = ib[5] - ib[4]
    cx = 0.5 * (ib[0] + ib[1])
    return (
        ib[5] >= rot_body[5] - 0.02 * span_z
        and l <= 0.10 * span_z
        and abs(cx - body_cx) <= 0.08 * span_x
        and w <= 0.65 * span_x
        and ib[3] <= rot_body[2] + 0.60 * span_y
    )


def detect_cop_gear_geometry(prims, body_bounds, yaw: float, strip: bool):
    """Detect geometric roof lightbars & front pushbars in +Z forward, +Y up space.

    When strip=True (racer mode), drops matching primitives/islands.
    When strip=False (specialty mode), keeps them and marks them is_cop_hardware=True.
    """
    def rot_aabb_pts(pts):
        return calc_bounds([rot_y_pos(p, yaw) for p in pts])

    def rot_box(b):
        return calc_bounds([
            rot_y_pos((x, y, z), yaw)
            for x in (b[0], b[1]) for y in (b[2], b[3]) for z in (b[4], b[5])
        ])

    rot_body = rot_box(body_bounds)
    span_x = max(1e-6, rot_body[1] - rot_body[0])
    span_z = max(1e-6, rot_body[5] - rot_body[4])
    tol = max(1e-4, max(span_x, span_z) * 0.0002)
    largest_idx = max(range(len(prims)), key=lambda i: len(prims[i]["tris"]))

    kept_prims = []
    dropped_parts = 0
    dropped_tris = 0
    marked_parts = 0
    marked_tris = 0
    log = []

    for idx, prim in enumerate(prims):
        pb = rot_box(prim["bounds"])
        is_lb = _is_roof_lightbar_geom(pb, len(prim["tris"]), prim, rot_body)
        is_pb = (idx != largest_idx) and _is_front_pushbar_geom(pb, len(prim["tris"]), rot_body)

        if is_lb or is_pb:
            kind = "roof-lightbar" if is_lb else "front-pushbar"
            if strip:
                dropped_parts += 1
                dropped_tris += len(prim["tris"])
                log.append((f"{prim['node_name']}[{prim['mat_name']}] ({len(prim['tris'])} tris)", kind))
                continue
            prim["is_cop_hardware"] = True
            marked_parts += 1
            marked_tris += len(prim["tris"])
            log.append((f"{prim['node_name']}[{prim['mat_name']}] ({len(prim['tris'])} tris)", f"keep-{kind}"))
            kept_prims.append(prim)
            continue

        # Also check islands inside merged body meshes for roof lightbars only.
        if prim["mat_id"] != MAT_GLASS and len(prim["tris"]) > 400 and pb[3] >= rot_body[3] - 0.04 * (rot_body[3] - rot_body[2]):
            verts = prim["pos"]
            islands = _split_prim_islands(prim, tol)
            if len(islands) > 1:
                remaining = []
                cop_tris = []
                for itris in islands:
                    ib = rot_aabb_pts([verts[vi] for t in itris for vi in t])
                    if _is_roof_lightbar_geom(ib, len(itris), prim, rot_body):
                        if strip:
                            dropped_parts += 1
                            dropped_tris += len(itris)
                            log.append((f"{prim['node_name']}:island ({len(itris)} tris)", "roof-lightbar"))
                        else:
                            cop_tris.extend(itris)
                            marked_parts += 1
                            marked_tris += len(itris)
                            log.append((f"{prim['node_name']}:island ({len(itris)} tris)", "keep-roof-lightbar"))
                    else:
                        remaining.extend(itris)

                if cop_tris and not strip:
                    cop_prim = dict(prim)
                    cop_prim["tris"] = cop_tris
                    cop_prim["bounds"] = calc_bounds([verts[vi] for t in cop_tris for vi in t])
                    cop_prim["is_cop_hardware"] = True
                    kept_prims.append(cop_prim)

                prim["tris"] = remaining
                if remaining:
                    prim["bounds"] = calc_bounds([verts[vi] for t in remaining for vi in t])
                    kept_prims.append(prim)
                continue

        kept_prims.append(prim)

    return kept_prims, dropped_parts, dropped_tris, marked_parts, marked_tris, log


# ---------------------------------------------------------------------------
# Specialty texture atlas, IP patching & strobe mask baking
# ---------------------------------------------------------------------------

def parse_patch_rects(specs):
    rects = []
    for raw in specs or []:
        src_idx = None
        spec = raw.strip()
        if spec.lower().startswith("src") and ":" in spec:
            prefix, rest = spec.split(":", 1)
            src_idx = int(prefix[3:])
            spec = rest.strip()
        parts = [p.strip() for p in spec.split(",")]
        if len(parts) not in (4, 5):
            raise ValueError(f"Invalid --patch-rect '{raw}' (expected [src<N>:]x0,y0,x1,y1[,#RRGGBB])")
        coords = tuple(float(parts[i]) for i in range(4))
        fill_rgb = None
        if len(parts) == 5 and parts[4]:
            hx = parts[4].lstrip("#")
            if len(hx) != 6:
                raise ValueError(f"Invalid hex fill '{parts[4]}' in --patch-rect '{raw}'")
            fill_rgb = (int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16))
        rects.append((src_idx, coords, fill_rgb))
    return rects


def _median_rgb(samples):
    if not samples:
        return (240, 240, 240)
    rs = sorted(s[0] for s in samples)
    gs = sorted(s[1] for s in samples)
    bs = sorted(s[2] for s in samples)
    mid = len(samples) // 2
    return (rs[mid], gs[mid], bs[mid])


def apply_patch_rects(img, patch_rects):
    if img is None or not patch_rects:
        return img
    out = img.copy().convert("RGB")
    w, h = out.size
    px = out.load()

    for _src_idx, coords, fill_rgb in patch_rects:
        is_norm = all(0.0 <= c <= 1.0 for c in coords)
        if is_norm:
            x0, y0 = int(round(coords[0] * w)), int(round(coords[1] * h))
            x1, y1 = int(round(coords[2] * w)), int(round(coords[3] * h))
        else:
            x0, y0, x1, y1 = int(round(coords[0])), int(round(coords[1])), int(round(coords[2])), int(round(coords[3]))
        x0, x1 = max(0, min(w - 1, min(x0, x1))), max(0, min(w, max(x0, x1)))
        y0, y1 = max(0, min(h - 1, min(y0, y1))), max(0, min(h, max(y0, y1)))
        if x1 <= x0 or y1 <= y0:
            continue

        if fill_rgb is not None:
            for y in range(y0, y1):
                for x in range(x0, x1):
                    px[x, y] = fill_rgb
            continue

        # Seamless border-interpolated heal: per-row linear blend of left/right 2px border medians.
        perim = []
        for y in range(max(0, y0 - 2), min(h, y1 + 2)):
            for x in range(max(0, x0 - 2), min(w, x1 + 2)):
                if x < x0 or x >= x1 or y < y0 or y >= y1:
                    perim.append(px[x, y])
        fallback = _median_rgb(perim)
        span_x = max(1, (x1 - 1) - x0)

        for y in range(y0, y1):
            left_s = [px[x, y] for x in range(max(0, x0 - 2), x0)]
            right_s = [px[x, y] for x in range(x1, min(w, x1 + 2))]
            lc = _median_rgb(left_s) if left_s else (_median_rgb(right_s) if right_s else fallback)
            rc = _median_rgb(right_s) if right_s else (_median_rgb(left_s) if left_s else fallback)
            for x in range(x0, x1):
                t = (x - x0) / span_x
                px[x, y] = (
                    int(round(lerp(lc[0], rc[0], t))),
                    int(round(lerp(lc[1], rc[1], t))),
                    int(round(lerp(lc[2], rc[2], t))),
                )
    return out


def _resize_cap(img, max_size: int):
    if img is None:
        return None
    w, h = img.size
    if max(w, h) <= max_size:
        return img
    scale = max_size / float(max(w, h))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    return img.resize((nw, nh), Image.LANCZOS)


def _prim_atlas_key(prim):
    if prim["mat_id"] in (MAT_STROBE_LEFT, MAT_STROBE_RIGHT, "STROBE_AUTO"):
        return ("solid", (24, 26, 30))
    if prim.get("map_reason") == "override" and prim["mat_id"] == MAT_DARK_TRIM:
        return ("solid", (24, 26, 30))
    if prim["img"] is not None:
        return ("tex", prim.get("img_source", prim["mat_idx"]))
    if prim["mat_id"] == MAT_GLASS:
        return ("solid", (24, 38, 58))
    bf = prim.get("base_color_factor") or [0.5, 0.5, 0.5, 1.0]
    col = tuple(int(round(clamp(bf[i], 0.0, 1.0) * 255.0)) for i in range(3))
    return ("solid", col)


def build_specialty_albedo_atlas(prims, max_tex_size: int, patch_rects):
    """Build a single shared RGB albedo image + remapped prim UVs (per-prim copy)."""
    if not HAS_PIL:
        return None

    tex_keys = []
    solid_keys = []
    seen_keys = set()
    key_to_img = {}

    for prim in prims:
        key = _prim_atlas_key(prim)
        if key in seen_keys:
            continue
        seen_keys.add(key)
        if key[0] == "tex":
            tex_keys.append(key)
            key_to_img[key] = prim["img"].convert("RGB")
        else:
            solid_keys.append(key)
            key_to_img[key] = Image.new("RGB", (16, 16), key[1])

    if not tex_keys and not solid_keys:
        return None

    # Apply source-targeted patches (src<N>:...) at native source resolution before resizing/packing.
    atlas_patches = []
    for patch in (patch_rects or []):
        src_idx, coords, fill_rgb = patch
        if src_idx is not None:
            tkey = ("tex", src_idx)
            if tkey in key_to_img:
                key_to_img[tkey] = apply_patch_rects(key_to_img[tkey], [(None, coords, fill_rgb)])
        else:
            atlas_patches.append(patch)

    # Fast path: single shared baseColorTexture and zero solid swatches (keeps original UVs intact).
    if len(tex_keys) == 1 and not solid_keys:
        albedo = _resize_cap(key_to_img[tex_keys[0]].copy(), max_tex_size)
        return apply_patch_rects(albedo, atlas_patches)

    # Pack all solid-color swatches into ONE shared tile (4x4 mini-grid) whenever textures exist.
    pack_solids_shared = len(tex_keys) >= 1 and len(solid_keys) >= 1
    tile_entries = list(tex_keys)
    if pack_solids_shared:
        tile_entries.append(("solid_tile", None))
    else:
        tile_entries.extend(solid_keys)

    n_slots = len(tile_entries)
    grid = math.ceil(math.sqrt(n_slots))
    atlas_size = max_tex_size
    cell = max(8, atlas_size // grid)
    gutter = 2 if cell >= 16 else 1
    inner = cell - gutter * 2
    atlas = Image.new("RGB", (grid * cell, grid * cell), (16, 16, 16))
    aw, ah = atlas.size

    key_uv_box = {}
    for slot, entry in enumerate(tile_entries):
        gx, gy = slot % grid, slot // grid
        ox, oy = gx * cell + gutter, gy * cell + gutter
        if entry[0] == "solid_tile":
            s_grid = max(1, math.ceil(math.sqrt(len(solid_keys))))
            s_cell = max(4, inner // s_grid)
            s_pad = 2 if s_cell >= 8 else 1
            for si, skey in enumerate(solid_keys):
                sgx, sgy = si % s_grid, si // s_grid
                sx0, sy0 = ox + sgx * s_cell, oy + sgy * s_cell
                col = skey[1]
                ImageDraw.Draw(atlas).rectangle([sx0, sy0, sx0 + s_cell - 1, sy0 + s_cell - 1], fill=col)
                cx_u = (sx0 + s_cell * 0.5) / aw
                cy_v = (sy0 + s_cell * 0.5) / ah
                hw = max(0.5, s_cell * 0.5 - s_pad) / aw
                hh = max(0.5, s_cell * 0.5 - s_pad) / ah
                key_uv_box[skey] = (cx_u - hw, cy_v - hh, cx_u + hw, cy_v + hh)
        else:
            tile = key_to_img[entry].resize((inner, inner), Image.LANCZOS)
            atlas.paste(tile, (ox, oy))
            key_uv_box[entry] = (
                (ox + 0.5) / aw,
                (oy + 0.5) / ah,
                (ox + inner - 0.5) / aw,
                (oy + inner - 0.5) / ah,
            )

    for prim in prims:
        key = _prim_atlas_key(prim)
        u0, v0, u1, v1 = key_uv_box[key]
        if key[0] == "solid":
            cu, cv = 0.5 * (u0 + u1), 0.5 * (v0 + v1)
            prim["uv"] = [(cu, cv)] * len(prim["uv"])
        else:
            new_uvs = []
            for u, v in prim["uv"]:
                cu = u - math.floor(u) if (u < -0.01 or u > 1.01) else clamp(u, 0.0, 1.0)
                cv = v - math.floor(v) if (v < -0.01 or v > 1.01) else clamp(v, 0.0, 1.0)
                new_uvs.append((lerp(u0, u1, cu), lerp(v0, v1, cv)))
            prim["uv"] = new_uvs

    return apply_patch_rects(atlas, atlas_patches)


def _raster_uv_tri(draw, uv0, uv1, uv2, w: int, h: int, fill):
    pts = [
        (clamp(uv0[0], 0.0, 1.0) * (w - 1), clamp(uv0[1], 0.0, 1.0) * (h - 1)),
        (clamp(uv1[0], 0.0, 1.0) * (w - 1), clamp(uv1[1], 0.0, 1.0) * (h - 1)),
        (clamp(uv2[0], 0.0, 1.0) * (w - 1), clamp(uv2[1], 0.0, 1.0) * (h - 1)),
    ]
    draw.polygon(pts, fill=fill)


def bake_strobe_mask(prims, albedo_img, align_pos, strobe_mode: str):
    """Bake a pixel-exact RGB strobe mask from the model's real emergency light surfaces.

    Channel layout:
      R = left strobe lens intensity (0 or 255)
      G = right strobe lens intensity (0 or 255)
      B = unused (0)
    """
    if not HAS_PIL or albedo_img is None or strobe_mode == "off":
        return None, 0, 0

    w, h = albedo_img.size
    priority_mask = Image.new("L", (w, h), 0)
    priority_left_x = Image.new("L", (w, h), 0)
    taillight_mask = Image.new("L", (w, h), 0)
    body_mask = Image.new("L", (w, h), 0)
    d_prio = ImageDraw.Draw(priority_mask)
    d_prio_x = ImageDraw.Draw(priority_left_x)
    d_tail = ImageDraw.Draw(taillight_mask)
    d_body = ImageDraw.Draw(body_mask)

    for prim in prims:
        verts, uvs = prim["pos"], prim["uv"]
        is_cop = bool(prim.get("is_cop_hardware")) or matches_any(
            f"{prim['node_name']} {prim['mesh_name']} {prim['mat_name']}", COP_GEAR_KEYWORDS
        )
        for i0, i1, i2 in prim["tris"]:
            p0, p1, p2 = align_pos(verts[i0]), align_pos(verts[i1]), align_pos(verts[i2])
            cx = (p0[0] + p1[0] + p2[0]) / 3.0
            cy = (p0[1] + p1[1] + p2[1]) / 3.0
            cz = (p0[2] + p1[2] + p2[2]) / 3.0
            uv0, uv1, uv2 = uvs[i0], uvs[i1], uvs[i2]
            if is_cop:
                _raster_uv_tri(d_prio, uv0, uv1, uv2, w, h, 255)
                if cx >= 0.0:
                    _raster_uv_tri(d_prio_x, uv0, uv1, uv2, w, h, 255)
            elif prim["mat_id"] == MAT_TAILLIGHT or (cz < -0.45 and cy < 0.34):
                _raster_uv_tri(d_tail, uv0, uv1, uv2, w, h, 255)
            else:
                _raster_uv_tri(d_body, uv0, uv1, uv2, w, h, 255)

    albedo_px = albedo_img.load()
    prio_px = priority_mask.load()
    prio_x_px = priority_left_x.load()
    tail_px = taillight_mask.load()
    body_px = body_mask.load()

    out_mask = Image.new("RGB", (w, h), (0, 0, 0))
    out_px = out_mask.load()
    body_candidates = bytearray(w * h)  # 1 = red, 2 = blue, 3 = amber

    def classify_color(r, g, b):
        if strobe_mode == "amber":
            if r > 130 and g > 75 and b < 70 and (r - b) > 75:
                return 3
            return 0
        if b > 60 and (b - max(r, g)) > 36:
            return 2
        if strobe_mode == "police" and r > 60 and (r - max(g, b)) > 36:
            return 1
        return 0

    left_cnt = 0
    right_cnt = 0
    for y in range(h):
        row = y * w
        for x in range(w):
            in_prio = prio_px[x, y] > 127
            if not in_prio and (tail_px[x, y] > 127 or body_px[x, y] <= 127):
                continue
            r, g, b = albedo_px[x, y]
            ck = classify_color(r, g, b)
            if ck == 0:
                continue
            if in_prio:
                if ck == 3:
                    out_px[x, y] = (255, 255, 0)
                    left_cnt += 1
                    right_cnt += 1
                elif strobe_mode == "eu-blue":
                    if prio_x_px[x, y] > 127:
                        out_px[x, y] = (255, 0, 0)
                        left_cnt += 1
                    else:
                        out_px[x, y] = (0, 255, 0)
                        right_cnt += 1
                elif ck == 1:
                    out_px[x, y] = (255, 0, 0)
                    left_cnt += 1
                else:
                    out_px[x, y] = (0, 255, 0)
                    right_cnt += 1
            else:
                body_candidates[row + x] = ck

    # Accept only compact LED components from non-priority body pixels (never painted car bodies).
    max_led_area = max(16, int(0.008 * w * h))
    visited = bytearray(w * h)
    for idx in range(w * h):
        ck = body_candidates[idx]
        if ck == 0 or visited[idx]:
            continue
        q = deque([idx])
        visited[idx] = 1
        comp = [idx]
        while q:
            cur = q.popleft()
            cx, cy = cur % w, cur // w
            for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                if 0 <= nx < w and 0 <= ny < h:
                    nidx = ny * w + nx
                    if not visited[nidx] and body_candidates[nidx] == ck:
                        visited[nidx] = 1
                        q.append(nidx)
                        comp.append(nidx)
        if 1 <= len(comp) <= max_led_area:
            if ck == 3:
                for p in comp:
                    out_px[p % w, p // w] = (255, 255, 0)
                left_cnt += len(comp)
                right_cnt += len(comp)
            elif strobe_mode == "eu-blue":
                for p in comp:
                    px_x, px_y = p % w, p // w
                    if prio_x_px[px_x, px_y] > 127 or px_x < w // 2:
                        out_px[px_x, px_y] = (255, 0, 0)
                        left_cnt += 1
                    else:
                        out_px[px_x, px_y] = (0, 255, 0)
                        right_cnt += 1
            elif ck == 1:
                for p in comp:
                    out_px[p % w, p // w] = (255, 0, 0)
                left_cnt += len(comp)
            else:
                for p in comp:
                    out_px[p % w, p // w] = (0, 255, 0)
                right_cnt += len(comp)

    if left_cnt == 0 and right_cnt == 0:
        return None, 0, 0
    return out_mask, left_cnt, right_cnt


def build_extracted_wheel(wheel_prims, align_pos, yaw: float, wheel_tex_size: int):
    """Extract, center, and normalize the Front-Left (+X,+Z) wheel into a standalone mesh dict."""
    if not wheel_prims or not HAS_PIL:
        return None

    corners = defaultdict(list)
    corner_tris = defaultdict(int)
    for prim in wheel_prims:
        pts = [align_pos(prim["pos"][vi]) for t in prim["tris"] for vi in t]
        if not pts:
            continue
        b = calc_bounds(pts)
        cx = 0.5 * (b[0] + b[1])
        cz = 0.5 * (b[4] + b[5])
        key = (cx >= 0.0, cz >= 0.0)
        corners[key].append(dict(prim))
        corner_tris[key] += len(prim["tris"])

    if not corners:
        return None

    if (True, True) in corners:
        chosen_key = (True, True)
    else:
        chosen_key = max(corner_tris.keys(), key=lambda k: corner_tris[k])
    fl_prims = corners[chosen_key]
    mirror_x = not chosen_key[0]

    all_pts = []
    for prim in fl_prims:
        for t in prim["tris"]:
            for vi in t:
                p = align_pos(prim["pos"][vi])
                all_pts.append((-p[0], p[1], p[2]) if mirror_x else p)
    wx0, wx1, wy0, wy1, wz0, wz1 = calc_bounds(all_pts)
    w_cx = 0.5 * (wx0 + wx1)
    w_cy = 0.5 * (wy0 + wy1)
    w_cz = 0.5 * (wz0 + wz1)
    w_rad = 0.5 * max(wy1 - wy0, wz1 - wz0)
    norm_s = BASE_WHEEL_RADIUS_M / max(1e-6, w_rad)
    width_m = (wx1 - wx0) * norm_s

    wheel_albedo = build_specialty_albedo_atlas(fl_prims, wheel_tex_size, [])
    if wheel_albedo is None:
        return None

    out_pos, out_nrm, out_uv0, out_uv1, out_col, out_idx = [], [], [], [], [], []
    for prim in fl_prims:
        verts, norms, uvs, tris = prim["pos"], prim["nrm"], prim["uv"], prim["tris"]
        bf = prim.get("base_color_factor") or [0.5, 0.5, 0.5, 1.0]
        is_dark_solid = (not prim["has_tex"]) and max(bf[:3]) < 0.08
        for i0, i1, i2 in tris:
            if mirror_x:
                i1, i2 = i2, i1
            pts_t = []
            nrms_t = []
            uvs_t = (uvs[i0], uvs[i1], uvs[i2])
            for vi in (i0, i1, i2):
                p = align_pos(verts[vi])
                px = (-p[0] if mirror_x else p[0])
                pts_t.append(((px - w_cx) * norm_s, (p[1] - w_cy) * norm_s, (p[2] - w_cz) * norm_s))
                n = rot_y_norm(norms[vi], yaw)
                nrms_t.append((-n[0], n[1], n[2]) if mirror_x else n)
            tri_cy = (pts_t[0][1] + pts_t[1][1] + pts_t[2][1]) / 3.0
            tri_cz = (pts_t[0][2] + pts_t[1][2] + pts_t[2][2]) / 3.0
            rad_frac = math.hypot(tri_cy, tri_cz) / BASE_WHEEL_RADIUS_M
            uv_avg = ((uvs_t[0][0] + uvs_t[1][0] + uvs_t[2][0]) / 3.0, (uvs_t[0][1] + uvs_t[1][1] + uvs_t[2][1]) / 3.0)
            r, g, b = sample_rgb(wheel_albedo, uv_avg)
            lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            is_tire = rad_frac > 0.78 or (rad_frac > 0.66 and lum < 0.14) or is_dark_solid
            mid = 0.0 if is_tire else 1.0

            base = len(out_pos)
            for p, n, uv in zip(pts_t, nrms_t, uvs_t):
                out_pos.append(p)
                out_nrm.append(n)
                out_uv0.append((clamp(uv[0], 0.0, 1.0), clamp(uv[1], 0.0, 1.0)))
                out_uv1.append((mid, 0.0))
                out_col.append((1.0, 1.0, 1.0, 1.0))
            out_idx.extend([base, base + 1, base + 2])

    return {
        "pos": out_pos,
        "nrm": out_nrm,
        "uv0": out_uv0,
        "uv1": out_uv1,
        "col": out_col,
        "idx": out_idx,
        "albedo_png": img_to_png_bytes(wheel_albedo),
        "tri_count": len(out_idx) // 3,
        "width_m": width_m,
    }


def img_to_png_bytes(img) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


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


def classify_body_tri(p0, p1, p2, uv_avg, img, is_cop_hardware: bool = False, check_glass: bool = False):
    cx = (p0[0] + p1[0] + p2[0]) / 3.0
    cy = (p0[1] + p1[1] + p2[1]) / 3.0
    cz = (p0[2] + p1[2] + p2[2]) / 3.0

    ax, ay, az = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    bx, by, bz = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
    fnx, fny, fnz = normalize3((ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx))

    r, g, b = sample_rgb(img, uv_avg)
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    if is_cop_hardware:
        return MAT_DARK_TRIM
    if cz > 0.48 and fnz > 0.20 and abs(cx) > 0.14 and 0.14 <= cy <= 0.32 and lum > 0.52:
        return MAT_HEADLIGHT
    if cz < -0.52 and fnz < -0.15 and 0.18 <= cy <= 0.34 and abs(cx) > 0.16 and r > 0.22 and r > g * 1.18:
        return MAT_TAILLIGHT
    if check_glass and cy > 0.28 and (abs(fnz) > 0.35 or abs(fnx) > 0.65):
        if 0.12 <= lum <= 0.42 and b >= r + 0.03 and (b - r) <= 0.16:
            return MAT_GLASS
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


def write_glb(out_path: Path, positions, normals, uv0s, uv1s, colors, indices, albedo_png=None, strobe_png=None, wheel_geo=None):
    def pack_floats(lst, width):
        buf = bytearray()
        fmt = f"<{width}f"
        for item in lst:
            buf += struct.pack(fmt, *item)
        return bytes(buf)

    bin_buf = bytearray()
    buffer_views = []
    accessors = []

    def add_bv(raw_bytes: bytes, target=None):
        while len(bin_buf) % 4 != 0:
            bin_buf.append(0)
        off = len(bin_buf)
        bin_buf.extend(raw_bytes)
        idx = len(buffer_views)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        return idx

    def add_mesh_accessors(pos, nrm, uv0, uv1, col, idxs):
        bv_pos = add_bv(pack_floats(pos, 3), 34962)
        bv_nrm = add_bv(pack_floats(nrm, 3), 34962)
        bv_uv0 = add_bv(pack_floats(uv0, 2), 34962)
        bv_uv1 = add_bv(pack_floats(uv1, 2), 34962)
        bv_col = add_bv(pack_floats(col, 4), 34962)
        bv_idx = add_bv(struct.pack(f"<{len(idxs)}I", *idxs), 34963)
        mn = [min(p[i] for p in pos) for i in range(3)]
        mx = [max(p[i] for p in pos) for i in range(3)]
        vc = len(pos)
        base_acc = len(accessors)
        accessors.extend([
            {"bufferView": bv_pos, "componentType": 5126, "count": vc, "type": "VEC3", "min": mn, "max": mx},
            {"bufferView": bv_nrm, "componentType": 5126, "count": vc, "type": "VEC3"},
            {"bufferView": bv_uv0, "componentType": 5126, "count": vc, "type": "VEC2"},
            {"bufferView": bv_uv1, "componentType": 5126, "count": vc, "type": "VEC2"},
            {"bufferView": bv_col, "componentType": 5126, "count": vc, "type": "VEC4"},
            {"bufferView": bv_idx, "componentType": 5125, "count": len(idxs), "type": "SCALAR"},
        ])
        return {
            "attributes": {
                "POSITION": base_acc + 0,
                "NORMAL": base_acc + 1,
                "TEXCOORD_0": base_acc + 2,
                "TEXCOORD_1": base_acc + 3,
                "COLOR_0": base_acc + 4,
            },
            "indices": base_acc + 5,
            "mode": 4,
        }

    prim_def = add_mesh_accessors(positions, normals, uv0s, uv1s, colors, indices)
    images = []
    textures = []
    materials = []
    samplers = []

    if albedo_png is not None:
        # Image bufferViews MUST omit "target" per glTF 2.0 spec.
        bv_alb = add_bv(albedo_png, None)
        img_idx = len(images)
        images.append({"bufferView": bv_alb, "mimeType": "image/png"})
        tex_idx = len(textures)
        textures.append({"sampler": 0, "source": img_idx})
        mat_def = {
            "name": "BakedChassis",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": tex_idx},
                "metallicFactor": 0.15,
                "roughnessFactor": 0.35,
            },
        }
        if strobe_png is not None:
            bv_str = add_bv(strobe_png, None)
            s_img_idx = len(images)
            images.append({"bufferView": bv_str, "mimeType": "image/png"})
            s_tex_idx = len(textures)
            textures.append({"sampler": 0, "source": s_img_idx})
            mat_def["emissiveTexture"] = {"index": s_tex_idx}
            mat_def["emissiveFactor"] = [1.0, 1.0, 1.0]
        if not samplers:
            samplers.append({"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071})
        prim_def["material"] = len(materials)
        materials.append(mat_def)

    meshes_list = [{"name": out_path.stem, "primitives": [prim_def]}]
    nodes_list = [{"name": out_path.stem, "mesh": 0}]
    scene_nodes = [0]

    if wheel_geo is not None:
        w_prim_def = add_mesh_accessors(
            wheel_geo["pos"], wheel_geo["nrm"], wheel_geo["uv0"],
            wheel_geo["uv1"], wheel_geo["col"], wheel_geo["idx"],
        )
        bv_w_alb = add_bv(wheel_geo["albedo_png"], None)
        w_img_idx = len(images)
        images.append({"bufferView": bv_w_alb, "mimeType": "image/png"})
        w_tex_idx = len(textures)
        textures.append({"sampler": 0, "source": w_img_idx})
        if not samplers:
            samplers.append({"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071})
        w_mat_def = {
            "name": "BakedWheel",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": w_tex_idx},
                "metallicFactor": 0.45,
                "roughnessFactor": 0.45,
            },
        }
        w_prim_def["material"] = len(materials)
        materials.append(w_mat_def)
        meshes_list.append({"name": "Wheel", "primitives": [w_prim_def]})
        nodes_list.append({"name": "Wheel", "mesh": 1})
        scene_nodes.append(1)

    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "Playhouse prep-car-glb.py"},
        "scene": 0,
        "scenes": [{"nodes": scene_nodes}],
        "nodes": nodes_list,
        "meshes": meshes_list,
        "buffers": [{"byteLength": len(bin_buf)}],
        "bufferViews": buffer_views,
        "accessors": accessors,
    }
    if samplers:
        gltf["samplers"] = samplers
        gltf["images"] = images
        gltf["textures"] = textures
        gltf["materials"] = materials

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
    ap.add_argument("--mode", choices=["racer", "specialty"], default="racer", help="Workflow: racer (strip & recolor) or specialty (keep livery & animate strobes)")
    ap.add_argument("--inspect", action="store_true", help="Print diagnostics only; write no file")
    ap.add_argument("--forward", choices=["auto", "+z", "-z", "+x", "-x"], default="auto")
    ap.add_argument("--target-length", type=float, default=1.38, help="Fallback length (m) if no wheels found")
    ap.add_argument("--y-lift", type=float, default=0.032, help="Body lift above y=0 (m)")
    ap.add_argument("--keep-wheels", action="store_true", help="Do not strip wheel/brake geometry")
    ap.add_argument("--keep-interior", action="store_true", help="Do not strip interior/inner geometry")
    ap.add_argument("--keep-cop-gear", action="store_true", help="Keep lightbars, bullbars, plates & badges")
    ap.add_argument("--strip-cop-gear", action="store_true", help="Strip cop gear even in specialty mode")
    ap.add_argument("--keep-antennas", action="store_true", help="Do not strip thin roof whip antennas")
    ap.add_argument("--extract-wheel", action="store_true", help="Extract & embed Front-Left wheel as a separate 'Wheel' node")
    ap.add_argument("--wheel-tex-size", type=int, default=512, help="Max texture size for extracted wheel albedo")
    ap.add_argument("--patch-rect", action="append", default=[], help="Erase texture rect: [src<N>:]x0,y0,x1,y1[,#RRGGBB] (pixels or 0..1 UVs)")
    ap.add_argument("--strobe-mode", choices=["police", "eu-blue", "amber", "off"], default="police", help="Auto strobe mask preset for specialty mode")
    ap.add_argument("--max-tex-size", type=int, default=1024, help="Max embedded texture dimension in specialty mode")
    ap.add_argument("--dump-texture", type=Path, default=None, help="Dump cleaned albedo PNG (and _strobe.png) for inspection")
    ap.add_argument("--mat-map", action="append", default=[], help="Material override: SUBSTR=MAT_NAME|SKIP")
    ap.add_argument("--skip-node", action="append", default=[], help="Skip nodes matching substring")
    args = ap.parse_args()

    if not args.inspect and args.output is None:
        ap.error("output path is required unless --inspect is specified")

    is_specialty = args.mode == "specialty"
    args.strip_cop_gear = args.strip_cop_gear or (not is_specialty and not args.keep_cop_gear)
    mat_overrides = parse_mat_overrides(args.mat_map)
    patch_rects = parse_patch_rects(args.patch_rect)
    gltf, bin_data = read_glb(args.input)
    prims, wheel_aabbs, wheel_prims, skipped_log = collect_scene_primitives(gltf, bin_data, args, mat_overrides)
    if not prims:
        raise RuntimeError("No car geometry remained after filtering.")

    combined_bounds = prims[0]["bounds"]
    for p in prims[1:]:
        combined_bounds = merge_bounds(combined_bounds, p["bounds"])

    dropped_geom = 0
    dropped_geom_tris = 0
    if not args.keep_wheels:
        prims, wheel_aabbs, wheel_prims, dropped_geom, dropped_geom_tris = strip_wheels_geometric(
            prims, combined_bounds, wheel_aabbs, wheel_prims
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

    # Geometric roof-lightbar & front-pushbar detection (strip in racer, keep & mark in specialty).
    prims, cop_dropped, cop_dropped_tris, cop_kept, cop_kept_tris, cop_log = detect_cop_gear_geometry(
        prims, body_bounds, yaw, strip=args.strip_cop_gear
    )
    if not prims:
        raise RuntimeError("No car geometry remained after cop-gear filtering.")
    skipped_log.extend(cop_log)
    body_bounds = prims[0]["bounds"]
    for p in prims[1:]:
        body_bounds = merge_bounds(body_bounds, p["bounds"])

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

    # When wheels are merged into a single mesh spanning both axles/sides (e.g. one Tire prim),
    # split into connected islands to recover accurate per-wheel bounds for wheelbase alignment.
    if wheel_prims and (len(wheel_aabbs) < 4 or not (front_w and rear_w)):
        b_span_x = max(1e-6, rot_body[1] - rot_body[0])
        b_span_z = max(1e-6, rot_body[5] - rot_body[4])
        tol = max(1e-4, max(b_span_x, b_span_z) * 0.0002)
        split_rot_wheels = []
        for wp in wheel_prims:
            verts = wp["pos"]
            for itris in _split_prim_islands(wp, tol):
                if len(itris) < 12:
                    continue
                ib_rot = rot_aabb(calc_bounds([verts[vi] for t in itris for vi in t]))
                if (ib_rot[1] - ib_rot[0]) < 0.45 * b_span_x and (ib_rot[5] - ib_rot[4]) < 0.45 * b_span_z:
                    split_rot_wheels.append(ib_rot)
        s_front = [wb for wb in split_rot_wheels if 0.5 * (wb[4] + wb[5]) > mid_z]
        s_rear = [wb for wb in split_rot_wheels if 0.5 * (wb[4] + wb[5]) <= mid_z]
        if s_front and s_rear:
            rot_wheels = split_rot_wheels
            front_w = s_front
            rear_w = s_rear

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

    # Specialty mode: build cleaned albedo atlas BEFORE strobe detection so erased badges never strobe.
    albedo_img = None
    strobe_img = None
    strobe_l = 0
    strobe_r = 0
    if is_specialty:
        albedo_img = build_specialty_albedo_atlas(prims, args.max_tex_size, patch_rects)

    out_pos, out_nrm, out_uv0, out_uv1, out_col, out_idx = [], [], [], [], [], []
    mat_counts = defaultdict(int)
    single_atlas = is_specialty and len({p.get("img_source", p["mat_idx"]) for p in prims if p["img"] is not None}) == 1

    for prim in prims:
        verts, norms, src_uvs, tris = prim["pos"], prim["nrm"], prim["uv"], prim["tris"]
        fixed_mid = prim["mat_id"]
        is_cop_hw = bool(prim.get("is_cop_hardware"))
        sample_img = albedo_img if (is_specialty and albedo_img is not None) else prim["img"]

        for i0, i1, i2 in tris:
            p0, p1, p2 = align_pos(verts[i0]), align_pos(verts[i1]), align_pos(verts[i2])
            n0, n1, n2 = rot_y_norm(norms[i0], yaw), rot_y_norm(norms[i1], yaw), rot_y_norm(norms[i2], yaw)
            uv0, uv1, uv2 = src_uvs[i0], src_uvs[i1], src_uvs[i2]
            if fixed_mid == "STROBE_AUTO":
                cx_t = (p0[0] + p1[0] + p2[0]) / 3.0
                mid = MAT_STROBE_LEFT if cx_t >= 0.0 else MAT_STROBE_RIGHT
            elif fixed_mid is not None:
                mid = fixed_mid
            elif is_specialty and is_cop_hw and not prim["has_tex"]:
                bf = prim.get("base_color_factor") or [0.5, 0.5, 0.5, 1.0]
                if bf[0] - max(bf[1], bf[2]) > 0.20:
                    mid = MAT_STROBE_LEFT
                elif bf[2] - max(bf[0], bf[1]) > 0.20:
                    mid = MAT_STROBE_RIGHT
                else:
                    mid = MAT_DARK_TRIM
            elif prim["has_tex"] or (is_specialty and sample_img is not None):
                uv_avg = ((uv0[0] + uv1[0] + uv2[0]) / 3.0, (uv0[1] + uv1[1] + uv2[1]) / 3.0)
                mid = classify_body_tri(
                    p0, p1, p2, uv_avg, sample_img,
                    is_cop_hardware=is_cop_hw,
                    check_glass=single_atlas,
                )
            else:
                mid = MAT_DARK_TRIM

            base = len(out_pos)
            for p, n, uv in ((p0, n0, uv0), (p1, n1, uv1), (p2, n2, uv2)):
                out_pos.append(p)
                out_nrm.append(n)
                out_uv0.append((clamp(uv[0], 0.0, 1.0), clamp(uv[1], 0.0, 1.0)) if is_specialty else compute_car_uv(p, n))
                out_uv1.append((mid, 0.0))
                out_col.append((1.0, 1.0, 1.0, 1.0))
            out_idx.extend([base, base + 1, base + 2])
            mat_counts[mid] += 1

    if is_specialty and albedo_img is not None:
        strobe_img, strobe_l, strobe_r = bake_strobe_mask(prims, albedo_img, align_pos, args.strobe_mode)

    if args.dump_texture is not None and albedo_img is not None:
        args.dump_texture.parent.mkdir(parents=True, exist_ok=True)
        albedo_img.save(args.dump_texture)
        print(f"Dumped albedo texture: {args.dump_texture}")
        if strobe_img is not None:
            strobe_path = args.dump_texture.with_name(f"{args.dump_texture.stem}_strobe.png")
            strobe_img.save(strobe_path)
            print(f"Dumped strobe mask:    {strobe_path}")

    out_bounds = calc_bounds(out_pos)
    print(f"Input: {args.input} (mode={args.mode}, yaw={math.degrees(yaw):.0f} deg, scale={scale:.5f})")
    print(
        f"Auto-stripped: {len(skipped_log)} event(s), {dropped_geom} wheel/brake prim/island(s) ({dropped_geom_tris} tris), "
        f"{dropped_antennas} antenna island(s) ({dropped_antenna_tris} tris), "
        f"{cop_dropped} cop-gear part(s) stripped ({cop_dropped_tris} tris), "
        f"{cop_kept} cop-gear part(s) kept ({cop_kept_tris} tris)"
    )
    for label, reason in skipped_log:
        print(f"  - [{reason}]: {label}")
    if is_specialty:
        if strobe_img is not None:
            print(f"Strobe mask: L={strobe_l} px, R={strobe_r} px (mode={args.strobe_mode})")
        else:
            print(f"Strobe mask: none (mode={args.strobe_mode})")
    print(f"Primitives kept: {len(prims)}  Output: {len(out_idx)//3} tris, {len(out_pos)} verts")
    print(f"Bounds X: {out_bounds[0]:.3f}..{out_bounds[1]:.3f}  Y: {out_bounds[2]:.3f}..{out_bounds[3]:.3f}  Z: {out_bounds[4]:.3f}..{out_bounds[5]:.3f}")
    print("Triangles by MAT_* ID:")
    for mid in sorted(mat_counts.keys()):
        print(f"  {MAT_ID_TO_NAME.get(mid, str(mid)):12s} (UV2.x={int(mid)}): {mat_counts[mid]}")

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

    wheel_geo = None
    if args.extract_wheel:
        wheel_geo = build_extracted_wheel(wheel_prims, align_pos, yaw, args.wheel_tex_size)
        if wheel_geo is not None:
            print(f"Extracted wheel: {wheel_geo['tri_count']} tris, norm width={wheel_geo['width_m']:.3f} m")
        else:
            print("Extracted wheel: NONE (no wheel geometry captured)")

    if not args.inspect:
        alb_bytes = img_to_png_bytes(albedo_img) if (is_specialty and albedo_img is not None) else None
        str_bytes = img_to_png_bytes(strobe_img) if (is_specialty and strobe_img is not None) else None
        total_len = write_glb(
            args.output, out_pos, out_nrm, out_uv0, out_uv1, out_col, out_idx,
            alb_bytes, str_bytes, wheel_geo=wheel_geo,
        )
        print(f"\nWrote {args.output} ({total_len / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
