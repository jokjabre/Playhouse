#!/usr/bin/env python3
"""Pre-flight license, provenance, IP/trademark, and geometry auditor for external car .glb files.

Usage:
  python3 .agents/skills/import-car-glb/scripts/audit-glb.py [path ...] [--json]

If no paths are given, scans `.temp/models` for `*.glb`.
Uses Python 3 stdlib only.
"""

import argparse
import json
import re
import struct
import sys
from pathlib import Path
from typing import Any

# Known Sketchfab/marketplace uploaders associated with commercial game rips.
KNOWN_RIP_AUTHORS = (
    "amogusstrikesback2",
)

# Node/mesh/material regex fingerprints typical of ripped commercial game assets.
GAME_RIP_PATTERNS = (
    ("gameloft_asphalt", re.compile(r"bone_wheel_.*_steer", re.I)),
    ("gameloft_asphalt", re.compile(r"detach_.*_pivot", re.I)),
    ("gameloft_asphalt", re.compile(r"lights_.*_glows", re.I)),
    ("game_rip_rig", re.compile(r"(?<![a-zA-Z0-9])driver_dummy(?![a-zA-Z0-9])", re.I)),
    ("game_rip_rig", re.compile(r"(?<![a-zA-Z0-9])car_shadow(?![a-zA-Z0-9])", re.I)),
    ("aaa_game_lod", re.compile(r"(?<![a-zA-Z0-9])lod00(?![a-zA-Z0-9])", re.I)),
    ("aaa_game_lod", re.compile(r"lod_a_body", re.I)),
    ("aaa_game_lod", re.compile(r"(?<![a-zA-Z0-9])bonnetcam(?![a-zA-Z0-9])", re.I)),
    ("aaa_game_damage", re.compile(r"_damage(?![a-zA-Z0-9])|(?<![a-zA-Z0-9])damage_", re.I)),
    ("aaa_game_damage", re.compile(r"shattered", re.I)),
    ("aaa_game_mat", re.compile(r"mm_windows|mm_ext|vehshare|chassis_hi", re.I)),
)

# Explicit commercial game source mentions in metadata.
GAME_TITLE_RE = re.compile(
    r"\b(asphalt|forza|need\s*for\s*speed|nfs|gta\s*[345v]?|grand\s*theft\s*auto|csr\s*2?|gran\s*turismo)\b",
    re.I,
)

# Real-world automaker and iconic model trademarks.
TRADEMARK_KEYWORDS = (
    "ford", "ferrari", "porsche", "lamborghini", "bmw", "mercedes", "audi",
    "chevrolet", "dodge", "mustang", "shelby", "corvette", "koenigsegg",
    "gumpert", "bugatti", "mclaren", "nissan", "toyota", "honda", "subaru",
    "mazda", "volkswagen", "jeep", "cadillac", "pontiac",
)

# Real-world or commercial-game law-enforcement / agency markings.
AGENCY_KEYWORDS = (
    "nypd", "lapd", "chp", "fbi", "sheriff", "seacrest",
    "hot pursuit", "state trooper", "dmv",
)

# Badge, emblem, logo, decal, and plate geometry/material markers.
BADGE_PLATE_KEYWORDS = (
    "badge", "logo", "emblem", "numberplate", "license_plate", "plate", "decal",
)

# Police / emergency indicators for dual-workflow recommendation.
EMERGENCY_KEYWORDS = (
    "police", "interceptor", "patrol", "lightbar", "siren",
    "bullbar", "pushbar", "cop", "ambulance", "firetruck",
)

TRADEMARK_RE = re.compile(r"(?<![a-zA-Z0-9])(" + "|".join(re.escape(k) for k in TRADEMARK_KEYWORDS) + r")(?![a-zA-Z0-9])", re.I)
AGENCY_RE = re.compile(r"(?<![a-zA-Z0-9])(" + "|".join(re.escape(k) for k in AGENCY_KEYWORDS) + r")(?![a-zA-Z0-9])", re.I)
BADGE_PLATE_RE = re.compile(r"(" + "|".join(re.escape(k) for k in BADGE_PLATE_KEYWORDS) + r")", re.I)
EMERGENCY_RE = re.compile(r"(" + "|".join(re.escape(k) for k in EMERGENCY_KEYWORDS) + r")", re.I)

WARN_HIGH_POLY_TRIS = 80_000
REJECT_UNDECIMATED_TRIS = 180_000


def read_glb_json(path: Path) -> dict[str, Any]:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f"File too small to be a valid GLB ({len(data)} bytes)")
    magic, version, total_len = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError(f"Invalid GLB magic {magic!r} (expected b'glTF')")
    if version != 2:
        raise ValueError(f"Unsupported glTF version {version} (expected 2)")
    if total_len > len(data):
        raise ValueError(f"Truncated GLB (header length {total_len} > file size {len(data)})")

    chunk_len, chunk_type = struct.unpack_from("<I4s", data, 12)
    if chunk_type != b"JSON":
        raise ValueError(f"First GLB chunk is {chunk_type!r} (expected b'JSON')")
    json_end = 20 + chunk_len
    if json_end > len(data):
        raise ValueError("Truncated GLB JSON chunk")
    return json.loads(data[20:json_end].decode("utf-8"))


def classify_license(license_text: str) -> tuple[str, str]:
    text = (license_text or "").strip()
    if not text:
        return ("MISSING_LICENSE", "No license metadata in GLB; require verified CC0/CC-BY source URL before importing.")

    low = text.lower()
    # Restricted / editorial / proprietary terms take precedence.
    if any(tok in low for tok in ("editorial", "standard", "proprietary", "all rights reserved")):
        return ("REJECT_RESTRICTED", f"Restricted/proprietary license: {text}")

    has_nc = bool(re.search(r"\bnc\b|non[- ]?commercial", low))
    has_nd = bool(re.search(r"\bnd\b|no[- ]?derivatives?", low))
    has_sa = bool(re.search(r"\bsa\b|share[- ]?alike", low))

    if has_nc:
        return ("REJECT_NC", f"Non-commercial license not permitted: {text}")
    if has_nd:
        return ("REJECT_ND", f"No-derivatives license forbids preprocessing: {text}")
    if has_sa:
        return ("REVIEW_CC_BY_SA", f"ShareAlike copyleft requires manual legal review: {text}")

    if re.search(r"\bcc0\b|public\s*domain", low):
        return ("PASS_CC0", f"Commercial-safe public domain license: {text}")
    if re.search(r"\bcc[- ]?by\b|cc\s+attribution", low):
        return ("PASS_CC_BY", f"Commercial-safe attribution license (log in docs/asset-credits.md): {text}")

    return ("REVIEW_UNKNOWN_LICENSE", f"Unrecognized license string requires manual check: {text}")


def compute_scene_triangles(gltf: dict[str, Any]) -> int:
    accessors = gltf.get("accessors") or []
    meshes = gltf.get("meshes") or []
    nodes = gltf.get("nodes") or []
    scenes = gltf.get("scenes") or []

    # Collect mesh indices referenced by the default scene (or all scenes if unset).
    mesh_counts: dict[int, int] = {}
    if scenes:
        scene_idx = gltf.get("scene", 0)
        root_nodes = scenes[scene_idx].get("nodes") or [] if 0 <= scene_idx < len(scenes) else []
        stack = list(root_nodes)
        visited: set[int] = set()
        while stack:
            ni = stack.pop()
            if ni in visited or not (0 <= ni < len(nodes)):
                continue
            visited.add(ni)
            node = nodes[ni]
            mi = node.get("mesh")
            if isinstance(mi, int) and 0 <= mi < len(meshes):
                mesh_counts[mi] = mesh_counts.get(mi, 0) + 1
            for child in node.get("children") or []:
                stack.append(child)
    else:
        for mi in range(len(meshes)):
            mesh_counts[mi] = 1

    total_tris = 0
    for mi, instances in mesh_counts.items():
        mesh = meshes[mi]
        mesh_tris = 0
        for prim in mesh.get("primitives") or []:
            mode = prim.get("mode", 4)
            if mode != 4:
                continue  # Not TRIANGLES
            idx_acc_i = prim.get("indices")
            if isinstance(idx_acc_i, int) and 0 <= idx_acc_i < len(accessors):
                mesh_tris += int(accessors[idx_acc_i].get("count", 0)) // 3
            else:
                pos_acc_i = (prim.get("attributes") or {}).get("POSITION")
                if isinstance(pos_acc_i, int) and 0 <= pos_acc_i < len(accessors):
                    mesh_tris += int(accessors[pos_acc_i].get("count", 0)) // 3
        total_tris += mesh_tris * instances
    return total_tris


def _extract_meta_strings(gltf: dict[str, Any]) -> dict[str, str]:
    asset = gltf.get("asset") or {}
    extras = asset.get("extras") or {}
    return {
        "title": str(extras.get("title") or "").strip(),
        "author": str(extras.get("author") or "").strip(),
        "source": str(extras.get("source") or "").strip(),
        "license": str(extras.get("license") or "").strip(),
        "copyright": str(asset.get("copyright") or "").strip(),
    }


def _collect_named_items(gltf: dict[str, Any]) -> list[tuple[str, str]]:
    items: list[tuple[str, str]] = []
    for kind, key in (("node", "nodes"), ("mesh", "meshes"), ("material", "materials")):
        for idx, obj in enumerate(gltf.get(key) or []):
            name = str(obj.get("name") or "").strip()
            if name:
                items.append((f"{kind}[{idx}]", name))
    return items


def audit_glb(path: Path) -> dict[str, Any]:
    size_bytes = path.stat().st_size
    size_mb = round(size_bytes / (1024 * 1024), 2)
    try:
        gltf = read_glb_json(path)
    except Exception as exc:
        return {
            "path": str(path),
            "size_mb": size_mb,
            "verdict": "REJECT",
            "license_status": "ERROR",
            "error": str(exc),
        }

    meta = _extract_meta_strings(gltf)
    combined_license = meta["license"] or meta["copyright"]
    lic_status, lic_reason = classify_license(combined_license)

    named_items = _collect_named_items(gltf)
    meta_blob = " | ".join(filter(None, [path.stem, meta["title"], meta["author"], meta["source"]]))

    # 1. Provenance / Game-Rip Gate
    rip_flags: list[str] = []
    author_low = meta["author"].lower()
    for bad_author in KNOWN_RIP_AUTHORS:
        if bad_author in author_low:
            rip_flags.append(f"known_rip_author:{meta['author']}")
    game_title_hits = sorted({m.group(0) for m in GAME_TITLE_RE.finditer(meta_blob)})
    if game_title_hits:
        rip_flags.append(f"game_title_mention:{', '.join(game_title_hits)}")

    seen_rip_hits: set[str] = set()
    for ref, name in named_items:
        for tag, pattern in GAME_RIP_PATTERNS:
            if pattern.search(name):
                entry = f"{tag}:{ref}={name}"
                if entry not in seen_rip_hits:
                    seen_rip_hits.add(entry)
                    rip_flags.append(entry)

    # 2. IP / Trademark / Agency / Badge Scanner
    trademark_hits: list[str] = []
    agency_hits: list[str] = []
    badge_hits: list[str] = []

    for m in TRADEMARK_RE.finditer(meta_blob):
        trademark_hits.append(f"meta:{m.group(0)}")
    for m in AGENCY_RE.finditer(meta_blob):
        agency_hits.append(f"meta:{m.group(0)}")

    for ref, name in named_items:
        tm = sorted({m.group(0) for m in TRADEMARK_RE.finditer(name)})
        if tm:
            trademark_hits.append(f"{ref}={name} ({', '.join(tm)})")
        ag = sorted({m.group(0) for m in AGENCY_RE.finditer(name)})
        if ag:
            agency_hits.append(f"{ref}={name} ({', '.join(ag)})")
        if BADGE_PLATE_RE.search(name):
            badge_hits.append(f"{ref}={name}")

    # 3. Geometry & Shader Hygiene
    raw_tris = compute_scene_triangles(gltf)
    poly_status = "OK"
    if raw_tris > REJECT_UNDECIMATED_TRIS:
        poly_status = "REJECT_UNDECIMATED"
    elif raw_tris > WARN_HIGH_POLY_TRIS:
        poly_status = "WARN_HIGH_POLY"

    blend_materials = [
        str(mat.get("name") or f"material[{i}]")
        for i, mat in enumerate(gltf.get("materials") or [])
        if str(mat.get("alphaMode") or "").upper() == "BLEND"
    ]
    image_count = len(gltf.get("images") or [])

    # 4. Emergency / Police Workflow Recommendation
    emergency_hits: list[str] = []
    if EMERGENCY_RE.search(meta_blob):
        emergency_hits.append(f"meta:{EMERGENCY_RE.search(meta_blob).group(0)}")
    for ref, name in named_items:
        if EMERGENCY_RE.search(name):
            emergency_hits.append(f"{ref}={name}")
    workflow = "dual (racer + specialty)" if emergency_hits else "racer-only"

    # 5. Overall Verdict
    reject_reasons: list[str] = []
    review_reasons: list[str] = []

    if lic_status.startswith("REJECT_"):
        reject_reasons.append(lic_status)
    elif lic_status in ("MISSING_LICENSE", "REVIEW_CC_BY_SA", "REVIEW_UNKNOWN_LICENSE"):
        review_reasons.append(lic_status)

    if rip_flags:
        reject_reasons.append("SUSPECT_GAME_RIP")

    if poly_status == "REJECT_UNDECIMATED":
        reject_reasons.append(poly_status)
    elif poly_status == "WARN_HIGH_POLY":
        review_reasons.append(poly_status)

    if reject_reasons:
        verdict = "REJECT"
    elif review_reasons:
        verdict = "REVIEW"
    else:
        verdict = "ALLOW"

    return {
        "path": str(path),
        "size_mb": size_mb,
        "meta": meta,
        "verdict": verdict,
        "reject_reasons": reject_reasons,
        "review_reasons": review_reasons,
        "license_status": lic_status,
        "license_reason": lic_reason,
        "raw_tris": raw_tris,
        "poly_status": poly_status,
        "image_count": image_count,
        "blend_materials": blend_materials,
        "rip_flags": rip_flags[:20],
        "rip_flag_count": len(rip_flags),
        "trademark_hits": trademark_hits[:20],
        "agency_hits": agency_hits[:20],
        "badge_plate_hits": badge_hits[:20],
        "emergency_hit_count": len(emergency_hits),
        "recommended_workflow": workflow,
    }


def collect_targets(raw_paths: list[str]) -> list[Path]:
    inputs = [Path(p) for p in raw_paths] if raw_paths else [Path(".temp/models")]
    targets: list[Path] = []
    for p in inputs:
        if p.is_dir():
            targets.extend(sorted(f for f in p.iterdir() if f.is_file() and f.suffix.lower() == ".glb"))
        elif p.exists():
            targets.append(p)
        else:
            print(f"WARNING: path not found: {p}", file=sys.stderr)
    return targets


def print_report(results: list[dict[str, Any]]) -> None:
    for r in results:
        print("=" * 72)
        print(f"FILE: {r['path']} ({r['size_mb']:.2f} MB)")
        if "error" in r:
            print(f"  VERDICT:  REJECT (ERROR: {r['error']})")
            continue
        meta = r["meta"]
        print(f"  TITLE:    {meta['title'] or '(none)'}")
        print(f"  AUTHOR:   {meta['author'] or '(none)'}")
        print(f"  SOURCE:   {meta['source'] or '(none)'}")
        print(f"  LICENSE:  {r['license_status']} — {r['license_reason']}")
        print(f"  GEOMETRY: {r['raw_tris']:,} raw tris [{r['poly_status']}], {r['image_count']} embedded image(s)")
        print(f"  WORKFLOW: {r['recommended_workflow']} ({r['emergency_hit_count']} emergency marker(s))")
        if r["rip_flags"]:
            extra = f" (+{r['rip_flag_count'] - len(r['rip_flags'])} more)" if r["rip_flag_count"] > len(r["rip_flags"]) else ""
            print(f"  GAME-RIP: SUSPECT_GAME_RIP ({r['rip_flag_count']} flag(s)){extra}")
            for f in r["rip_flags"][:8]:
                print(f"    - {f}")
        if r["blend_materials"]:
            print(f"  BLEND:    {len(r['blend_materials'])} alphaMode=BLEND material(s) (check opaque headlight/decal occlusion):")
            for m in r["blend_materials"][:10]:
                print(f"    - {m}")
        if r["trademark_hits"]:
            print(f"  IP/BRAND: {len(r['trademark_hits'])} hit(s) — fictionalize ID/name & strip 3D logos:")
            for h in r["trademark_hits"][:8]:
                print(f"    - {h}")
        if r["agency_hits"]:
            print(f"  AGENCY:   {len(r['agency_hits'])} hit(s) — sanitize text/seals via --patch-rect or SKIP:")
            for h in r["agency_hits"][:8]:
                print(f"    - {h}")
        if r["badge_plate_hits"]:
            print(f"  BADGES:   {len(r['badge_plate_hits'])} hit(s) — inspect & strip/patch:")
            for h in r["badge_plate_hits"][:8]:
                print(f"    - {h}")
        flags = r["reject_reasons"] + r["review_reasons"]
        flag_str = f" ({', '.join(flags)})" if flags else ""
        print(f"  VERDICT:  {r['verdict']}{flag_str}")

    print("\n" + "=" * 72)
    print("TRIAGE SUMMARY")
    print(f"{'Verdict':<8} {'Tris':>10} {'MB':>6} {'Workflow':<24} {'License':<20} File")
    print("-" * 72)
    for r in results:
        name = Path(r["path"]).name
        if "error" in r:
            print(f"{'REJECT':<8} {'-':>10} {r['size_mb']:>6.2f} {'-':<24} {'ERROR':<20} {name}")
            continue
        print(
            f"{r['verdict']:<8} {r['raw_tris']:>10,} {r['size_mb']:>6.2f} "
            f"{r['recommended_workflow']:<24} {r['license_status']:<20} {name}"
        )


def main() -> int:
    ap = argparse.ArgumentParser(description="Audit external car .glb files for license, provenance, IP, and geometry.")
    ap.add_argument("paths", nargs="*", help=".glb files or directories (default: .temp/models)")
    ap.add_argument("--json", action="store_true", help="Emit JSON output instead of human-readable report")
    args = ap.parse_args()

    targets = collect_targets(args.paths)
    if not targets:
        print("No .glb files found to audit.", file=sys.stderr)
        return 1

    results = [audit_glb(t) for t in targets]
    if args.json:
        print(json.dumps(results, indent=2))
    else:
        print_report(results)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
