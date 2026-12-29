#!/usr/bin/env python3
"""Bake RA2-style Cameo Icon Atlas (512x512 RGBA, 4x4 grid of 128x128 icons)
from RED_ALERT_REBORN/assets/source/*.jpg using ImageMagick `convert`.

Outputs:
  - assets/sprites/icons_atlas.png
  - assets/sprites/icons_meta.json
And updates assets/assets_manifest.json with exact SHA-256 hashes.
"""

from __future__ import annotations

import hashlib
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "assets" / "source"
OUT_DIR = ROOT / "assets" / "sprites"
MANIFEST_PATH = ROOT / "assets" / "assets_manifest.json"

CELL = 128
GRID = 4
ATLAS_SIZE = CELL * GRID

# (unit_or_building_id, source_jpg, faction_border_hex)
ICONS: list[tuple[str, str, str]] = [
    ("aegis_command_hub", "aegis_command_hub.jpg", "#38BDF8"),
    ("aegis_power_core", "aegis_power_core.jpg", "#38BDF8"),
    ("aegis_barracks", "aegis_barracks.jpg", "#38BDF8"),
    ("aegis_refinery", "aegis_refinery.jpg", "#F59E0B"),
    ("aegis_war_factory", "aegis_war_factory.jpg", "#38BDF8"),
    ("aegis_defense_turret", "aegis_defense_turret.jpg", "#22D3EE"),
    ("aegis_radar_dome", "aegis_radar_dome.jpg", "#60A5FA"),
    ("aegis_arc_spire", "aegis_arc_spire.jpg", "#67E8F9"),
    ("aegis_vanguard", "vanguard_hero.jpg", "#38BDF8"),
    ("aegis_striker", "striker_hero.jpg", "#38BDF8"),
    ("aegis_harvester", "harvester_hero.jpg", "#FBBF24"),
    ("iron_outpost_hq", "iron_outpost_hq.jpg", "#EF4444"),
    ("iron_depot", "iron_depot.jpg", "#EF4444"),
    ("iron_bunker_turret", "iron_bunker_turret.jpg", "#F97316"),
    ("iron_brawler", "ironclad_hero.jpg", "#EF4444"),
    ("iron_conscript", "conscript_hero.jpg", "#EF4444"),
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def bake() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    atlas_path = OUT_DIR / "icons_atlas.png"
    meta_path = OUT_DIR / "icons_meta.json"
    meta: dict = {
        "atlas": "icons_atlas.png",
        "cell_size": CELL,
        "grid": GRID,
        "size": [ATLAS_SIZE, ATLAS_SIZE],
        "icons": {},
    }

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        tile_paths: list[Path] = []
        for idx, (item_id, src_name, border_hex) in enumerate(ICONS):
            src_path = SRC_DIR / src_name
            if not src_path.is_file():
                raise FileNotFoundError(f"Missing source art: {src_path}")
            tile_out = tmp_dir / f"tile_{idx:02d}.png"
            # Crop center square, boost crispness slightly, add dark steel bezel + faction trim
            cmd = [
                "convert",
                str(src_path),
                "-resize", f"{CELL - 8}x{CELL - 8}^",
                "-gravity", "center",
                "-extent", f"{CELL - 8}x{CELL - 8}",
                "-modulate", "105,112,100",
                "-bordercolor", "#0F172A",
                "-border", "2",
                "-bordercolor", border_hex,
                "-border", "2",
                "PNG32:" + str(tile_out),
            ]
            subprocess.run(cmd, check=True)
            tile_paths.append(tile_out)

            col = idx % GRID
            row = idx // GRID
            meta["icons"][item_id] = [col * CELL, row * CELL, CELL, CELL]

        # Composite 4x4 grid into one 512x512 RGBA PNG
        compose_cmd = ["convert", "-size", f"{ATLAS_SIZE}x{ATLAS_SIZE}", "xc:none"]
        for idx, tile_path in enumerate(tile_paths):
            col = idx % GRID
            row = idx // GRID
            compose_cmd.extend([
                str(tile_path),
                "-geometry", f"+{col * CELL}+{row * CELL}",
                "-composite",
            ])
        compose_cmd.append("PNG32:" + str(atlas_path))
        subprocess.run(compose_cmd, check=True)

    meta_path.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    # Update assets_manifest.json with exact SHA-256 hashes
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    assets = manifest.get("assets", [])

    def upsert(entry: dict) -> None:
        for i, existing in enumerate(assets):
            if existing.get("id") == entry["id"]:
                assets[i] = entry
                return
        assets.append(entry)

    upsert({
        "id": "ui_cameo_icons_atlas",
        "category": "ui_atlas",
        "filename": "assets/sprites/icons_atlas.png",
        "dimensions": [ATLAS_SIZE, ATLAS_SIZE],
        "source": "RED ALERT REBORN offline cameo baking pipeline (tools/bake_icons_atlas.py)",
        "creator": "Red Alert Reborn Original Asset Pipeline",
        "license": "Original Project Work \u2014 CC-BY-4.0 / Project Owner Owned",
        "commercial_use": True,
        "modification_allowed": True,
        "redistribution_allowed": True,
        "attribution": "Original art created exclusively for RED ALERT REBORN.",
        "sha256": sha256_file(atlas_path),
        "origin_status": "original_ai_assisted",
        "source_model_ref": "assets/source/vanguard_hero.jpg",
        "baked_texture_ref": "assets/sprites/icons_atlas.png",
        "created_date": "2026-12-29",
    })
    upsert({
        "id": "ui_cameo_icons_metadata",
        "category": "metadata",
        "filename": "assets/sprites/icons_meta.json",
        "source": "Generated by tools/bake_icons_atlas.py",
        "creator": "Red Alert Reborn Original Asset Pipeline",
        "license": "Original Project Work \u2014 CC-BY-4.0 / Project Owner Owned",
        "commercial_use": True,
        "modification_allowed": True,
        "redistribution_allowed": True,
        "attribution": "Original art created exclusively for RED ALERT REBORN.",
        "sha256": sha256_file(meta_path),
        "origin_status": "original",
        "baked_texture_ref": "assets/sprites/icons_atlas.png",
        "created_date": "2026-12-29",
    })
    manifest["assets"] = assets
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Baked {len(ICONS)} cameos -> {atlas_path} ({atlas_path.stat().st_size} bytes)")


if __name__ == "__main__":
    bake()
