# RED ALERT REBORN — AI Studio Resume & Handoff Guide

**Last Updated:** `2026-12-29`  
**Current Version:** `0.23.0-stage23`  
**GitHub Repository:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Current Gate:** **Stage 23 IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable + gdlint + validate_assets)** — remote GitHub Actions CI pending push. **DO NOT start Stage 24** until Project Owner approves.  
**Primary User Language:** Respond to the Project Owner in clear, concise, friendly **Arabic** (keep GDScript, JSON keys, and code identifiers in **English**).

> **Note:** Use **this file (`docs/AI_HANDOFF.md`)**, `docs/MASTER_DEVELOPMENT_ROADMAP.md`, `docs/PROJECT_STATUS.md`, `docs/AUDIO_REPORT_STAGE18.md`, `docs/STAGE19_REPORT.md`, `docs/STAGE20_REPORT.md`, `docs/STAGE21_REPORT.md`, `docs/STAGE22_REPORT.md`, and `docs/STAGE23_REPORT.md` as the current source of truth.

---

## 1. Quick Orientation

- **Game:** **RED ALERT REBORN** — Android-first, offline single-player, 2D isometric/dimetric RTS inspired by *Command & Conquer: Red Alert 2 / Yuri's Revenge* with **100% clean-room original IP**: **Aegis Alliance** vs **Iron Pact** (plus Arab-inspired fictional subfactions and 8 team colors).
- **Engine & Renderer:** **Godot Engine 4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0), typed **GDScript**, landscape `1280×720` (`canvas_items`, `expand`).
- **Target Platform:** Android 9+ (API 28+), `arm64-v8a`, 3 GB RAM min / 4 GB preferred, `permissions/internet=false`.
- **Workspace Layout:**
  - `RED_ALERT_REBORN/` — Godot 4.8 game project (`project.godot`, `export_presets.cfg`, `default_bus_layout.tres`, `scenes/`, `scripts/`, `shaders/`, `data/`, `assets/`, `tests/`, `tools/`).
  - `docs/` — Roadmap, status, reports (incl. `AUDIO_REPORT_STAGE18.md` .. `STAGE23_REPORT.md`), previews, and handoff docs.
  - `.github/workflows/` — `godot-android-ci.yml` and `android-release-sign.yml`.

---

## 2. Current Status (`0.23.0-stage23`)

### Implemented & Verified
- **Stages 1–18 (`0.18.0-stage18`):** Full RTS baseline, HPA*/Flow-field, Split Hull/Turret, 5 Biomes & Weather, and 27-asset Audio System (`13` SFX + `3` Music + `11` EVA) — **verified in real GitHub Actions CI (`Run 52595335589`, `fcefa73c8f`, `conclusion=success`)**.
- **Stage 19 (`0.19.0-stage19`):** Full symmetric ground rosters (`28` units), `26` weapons, `12` warheads, `512` pools, chain/heal beams (`run_stage19_tests.gd`: `51/51`, `docs/STAGE19_REPORT.md`).
- **Stage 20 (`0.20.0-stage20`):** MCV deploy/pack, walls/gates/crush, Repair Depot, Neutral Techs, Engineer actions, garrisoning & clear, building survivors (`32` buildings, `run_stage20_tests.gd`: `42/42`, `docs/STAGE20_REPORT.md`).
- **Stage 21 (`0.21.0-stage21`):** Destructible bridges, Shipyards/Dockyards (`36` buildings), `12` naval/sub/amphibious units (`40` total), stealth subs + sonar, `iron_strait_192`, `76/76` direct cameos (`run_stage21_tests.gd`: `50/50`, `docs/STAGE21_REPORT.md`).
- **Stage 22 (`0.22.0-stage22`):** `AirLayer` altitude rendering + ground shadow projection, `aegis_airbase` & `iron_helipad` (`38` buildings, `4` landing pads each), `"air"` production tab, `8` aircraft/helicopters (`48` total), `6` air weapons (`41` total), pure `["air"]` SAM/Flak isolation, cliff-bypass aircraft vision, light-vehicle airlift, spiraling `air_crash` VFX, and `86/86` direct cameos (`run_stage22_tests.gd`: `42/42`, `docs/STAGE22_REPORT.md`).
- **Stage 23 (`0.23.0-stage23`):** Non-regrowing `2.0x` Gem fields across 5 tactical maps with crystal sparkles, Ore Silos (`aegis_silo`, `iron_silo`, `+2500` capacity) & storage-full unloading pause + `SILO!` HUD alerts, Ore Purifier (`aegis_ore_purifier`, `+25%` ore yield), Industrial Plant (`iron_industrial_plant`, `-25%` vehicle/naval cost with live green cameo prices), unclaimed ore spreading & FIFO multi-refinery docking queues, shielded Phase Harvester (`200` regen shield + fast unload) vs armored Siege Harvester (`820` HP, `600` cargo, autocannon), `CommandBus`/`SelectionManager` `harvest_patch` & `force_dump` + HUD `Dump` button, and `90/90` direct cameos (`run_stage23_tests.gd`: `45/45`, `docs/STAGE23_REPORT.md`).

### Verification Boundaries (Critical — Never Overclaim)
1. **Verified in Real GitHub Actions CI:** **Stages 1–18** (`Run 52595335589`, `fcefa73c8f`).
2. **Locally Verified in Container (`0.23.0-stage23`):**
   - `python3 RED_ALERT_REBORN/tools/validate_assets.py` → `[PASS]` (`39` registered assets, `6.66 MB` disk, `24.25 MB` raw RGBA VRAM, **`3.03 MB` est. ETC2/ASTC 4bpp**).
   - `gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests` (root `/gdlintrc`, `disable: []`) → **`Success: no problems found`**.
   - **Godot `4.8.stable.official.6b1d9928d` headless:** `--editor --quit` import **PASS**, **21/21 suites PASS (`662 passed, 0 failed`)**, and `res://scenes/main/main.tscn --quit-after 5` smoke boot **PASS** (`0` script/parse errors).
3. **Pending External Verification:** Pushing `0.23.0-stage23` (with Stages 19–23) to `red-alert-reborn-5` for remote GitHub Actions CI + Android APK export & physical Android device profiling.

---

## 3. Architecture Highlights (`RED_ALERT_REBORN/`)

- **Autoloads (`project.godot`):** `DataRegistry`, `GameManager` — always access via `Services.data_registry(self)` / `Services.game_manager(self)`.
- **Remaining Roadmap:** **Stages 24–35** (Superweapons & doctrines, layered AI, UI/save/triggers, dual campaigns, RMG, balance, profiling, replay, release). Do **not** start Stage 24 without Project Owner approval.

---

## 4. Immediate Next Tasks for Resuming AI Account

1. **Confirm Remote CI on `red-alert-reborn-5` for `0.23.0-stage23`:** Push Stage 19–23 changes and verify `.github/workflows/godot-android-ci.yml` passes all 21 suites (Stages 1–9, 11–13, 15–23) + ARM64 Debug APK export.
2. **Start Stage 24 Only After Owner Approval:** Do **not** begin Stage 24 (Superweapons, Faction Doctrines & Special Abilities) until the Project Owner approves.
3. **Asset Safety:** Never add PNGs/OGGs without registering SHA-256 metadata in `RED_ALERT_REBORN/assets/assets_manifest.json`. Keep `gdlintrc` intact (`disable: []`).
